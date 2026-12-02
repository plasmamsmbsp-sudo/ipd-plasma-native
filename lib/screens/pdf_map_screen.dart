import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ipd_models.dart';

class PdfMapView extends StatefulWidget {
  final List<InspeksiItem> daftarTemuan;
  final List<KriteriaIpd> daftarKriteria;
  final Function(String screenshotPath)? onScreenshotCaptured;

  const PdfMapView({
    super.key,
    required this.daftarTemuan,
    required this.daftarKriteria,
    this.onScreenshotCaptured,
  });

  @override
  State<PdfMapView> createState() => _PdfMapViewState();
}

class _PdfMapViewState extends State<PdfMapView> {
  final GlobalKey _mapCaptureKey = GlobalKey();
  final TransformationController _transformController = TransformationController();
  final MapController _satMapController = MapController();

  bool _isSatelliteMode = false;
  Uint8List? _pdfImageBytes;
  double _pdfOriginalWidth = 1000;
  double _pdfOriginalHeight = 700;
  String? _pdfFileName;
  bool _loadingPdf = false;
  bool _showKalibrasiPanel = false;

  int _pickPointStep = 0;
  Offset? _calNormPt1;
  double? _calLat1;
  double? _calLng1;
  Offset? _calNormPt2;
  double? _calLat2;
  double? _calLng2;

  bool _isTracking = false;
  StreamSubscription<Position>? _liveGpsSub;
  Position? _currentPos;
  final List<Position> _trackPoints = [];

  double _topLat = 0.583760;
  double _bottomLat = 0.523165;
  double _leftLng = 121.682450;
  double _rightLng = 121.768680;

  final _topCtrl = TextEditingController();
  final _botCtrl = TextEditingController();
  final _leftCtrl = TextEditingController();
  final _rightCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _muatPetaTersimpanOtomatis();
    _startLiveGps();
  }

  @override
  void dispose() {
    _liveGpsSub?.cancel();
    _transformController.dispose();
    _topCtrl.dispose();
    _botCtrl.dispose();
    _leftCtrl.dispose();
    _rightCtrl.dispose();
    super.dispose();
  }

  String get _calPrefix =>
      'cal_${(_pdfFileName ?? 'default').replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';

  Future<void> _muatPetaTersimpanOtomatis() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPath = prefs.getString('saved_pdf_map_path');
    final savedName = prefs.getString('saved_pdf_map_name');

    if (savedPath != null && savedPath.isNotEmpty) {
      final file = File(savedPath);
      if (await file.exists()) {
        await _renderPdfDariFile(file, savedName ?? 'Peta_Tersimpan.pdf', autoZoom: false);
        return;
      }
    }
    await _loadKalibrasi();
  }

  Future<void> _renderPdfDariFile(File file, String fileName, {bool autoZoom = true}) async {
    setState(() => _loadingPdf = true);
    try {
      final doc = await PdfDocument.openFile(file.path);
      final page = await doc.getPage(1);
      final pageImage = await page.render(
        width: page.width * 2.5,
        height: page.height * 2.5,
        format: PdfPageImageFormat.png,
      );
      await page.close();
      await doc.close();

      if (pageImage != null && mounted) {
        setState(() {
          _isSatelliteMode = false;
          _pdfFileName = fileName;
          _pdfImageBytes = pageImage.bytes;
          _pdfOriginalWidth = pageImage.width!.toDouble();
          _pdfOriginalHeight = pageImage.height!.toDouble();
        });
        await _loadKalibrasi();
        if (autoZoom) {
          Future.delayed(const Duration(milliseconds: 250), _lokasiSayaDanZoom);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memuat PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingPdf = false);
    }
  }

  Future<void> _loadKalibrasi() async {
    final prefs = await SharedPreferences.getInstance();
    final p = _calPrefix;
    final lowerName = (_pdfFileName ?? '').toLowerCase();

    double defTop = 0.583760;
    double defBot = 0.523165;
    double defLeft = 121.682450;
    double defRight = 121.768680;

    if (lowerName.contains('mlg')) {
      defTop = 0.654320;
      defBot = 0.630530;
      defLeft = 121.750720;
      defRight = 121.785760;
    }

    setState(() {
      _topLat = prefs.getDouble('${p}_top_lat') ?? defTop;
      _bottomLat = prefs.getDouble('${p}_bot_lat') ?? defBot;
      _leftLng = prefs.getDouble('${p}_left_lng') ?? defLeft;
      _rightLng = prefs.getDouble('${p}_right_lng') ?? defRight;
      _syncControllers();
    });
  }

  void _syncControllers() {
    _topCtrl.text = _topLat.toStringAsFixed(6);
    _botCtrl.text = _bottomLat.toStringAsFixed(6);
    _leftCtrl.text = _leftLng.toStringAsFixed(6);
    _rightCtrl.text = _rightLng.toStringAsFixed(6);
  }

  Future<void> _saveKalibrasi() async {
    final prefs = await SharedPreferences.getInstance();
    final p = _calPrefix;
    await prefs.setDouble('${p}_top_lat', _topLat);
    await prefs.setDouble('${p}_bot_lat', _bottomLat);
    await prefs.setDouble('${p}_left_lng', _leftLng);
    await prefs.setDouble('${p}_right_lng', _rightLng);
  }

  Future<void> _startLiveGps() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm != LocationPermission.whileInUse &&
          perm != LocationPermission.always) {
        return;
      }

      final initialPos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.bestForNavigation,
      );
      if (mounted) setState(() => _currentPos = initialPos);

      _liveGpsSub?.cancel();
      _liveGpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 1,
        ),
      ).listen((Position pos) {
        if (!mounted) return;
        setState(() {
          _currentPos = pos;
          if (_isTracking) {
            _trackPoints.add(pos);
          }
        });
      });
    } catch (_) {}
  }

  Future<void> _importPdfMap() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result != null && result.files.single.path != null) {
      final pickedFile = File(result.files.single.path!);
      final pickedName = result.files.single.name;

      // Salin file PDF ke penyimpanan permanen aplikasi agar tidak perlu impor ulang
      final appDir = await getApplicationDocumentsDirectory();
      final permanentFile = File('${appDir.path}/peta_blok_aktif.pdf');
      await pickedFile.copy(permanentFile.path);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_pdf_map_path', permanentFile.path);
      await prefs.setString('saved_pdf_map_name', pickedName);

      await _renderPdfDariFile(permanentFile, pickedName, autoZoom: true);
    }
  }
    void _prosesSentuhTitikKalibrasi(
      Offset localPos, double canvasW, double canvasH) {
    final normX = (localPos.dx / canvasW).clamp(0.0, 1.0);
    final normY = (localPos.dy / canvasH).clamp(0.0, 1.0);
    final stepSekarang = _pickPointStep;

    final latCtrl = TextEditingController(
      text: _currentPos != null ? _currentPos!.latitude.toStringAsFixed(6) : '',
    );
    final lngCtrl = TextEditingController(
      text:
          _currentPos != null ? _currentPos!.longitude.toStringAsFixed(6) : '',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          stepSekarang == 1
              ? 'Koordinat Titik Referensi 1 (A)'
              : 'Koordinat Titik Referensi 2 (B)',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Posisi di Peta: ${(normX * 100).toStringAsFixed(1)}%, ${(normY * 100).toStringAsFixed(1)}%',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            if (_currentPos != null)
              OutlinedButton.icon(
                onPressed: () {
                  latCtrl.text = _currentPos!.latitude.toStringAsFixed(6);
                  lngCtrl.text = _currentPos!.longitude.toStringAsFixed(6);
                },
                icon: const Icon(Icons.my_location, size: 16),
                label: Text(
                  'Isi GPS Saya (±${_currentPos!.accuracy.toStringAsFixed(1)}m)',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: latCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration: const InputDecoration(
                labelText: 'Latitude (Contoh: 0.541234)',
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: lngCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration: const InputDecoration(
                labelText: 'Longitude (Contoh: 121.712345)',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _pickPointStep = 0);
              Navigator.pop(ctx);
            },
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final latVal = double.tryParse(latCtrl.text.replaceAll(',', '.'));
              final lngVal = double.tryParse(lngCtrl.text.replaceAll(',', '.'));
              if (latVal == null || lngVal == null) return;

              if (stepSekarang == 1) {
                setState(() {
                  _calNormPt1 = Offset(normX, normY);
                  _calLat1 = latVal;
                  _calLng1 = lngVal;
                  _pickPointStep = 2;
                });
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                        'Titik 1 tersimpan! Sekarang ketuk Titik 2 di sisi lain peta.'),
                    backgroundColor: Color(0xFF0E4D1B),
                  ),
                );
              } else {
                setState(() {
                  _calNormPt2 = Offset(normX, normY);
                  _calLat2 = latVal;
                  _calLng2 = lngVal;
                  _pickPointStep = 0;
                });
                Navigator.pop(ctx);
                await _hitungKalibrasiDuaTitik();
              }
            },
            child:
                Text(stepSekarang == 1 ? 'Lanjut Titik 2' : 'Hitung Kalibrasi'),
          ),
        ],
      ),
    );
  }

  Future<void> _hitungKalibrasiDuaTitik() async {
    if (_calNormPt1 == null ||
        _calNormPt2 == null ||
        _calLat1 == null ||
        _calLat2 == null ||
        _calLng1 == null ||
        _calLng2 == null) {
      return;
    }

    final dx = _calNormPt2!.dx - _calNormPt1!.dx;
    final dy = _calNormPt2!.dy - _calNormPt1!.dy;

    if (dx.abs() < 0.03 || dy.abs() < 0.03) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Jarak Titik 1 & Titik 2 terlalu berdekatan! Pilih 2 titik menyilang (diagonal).'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final lngSpan = (_calLng2! - _calLng1!) / dx;
    final latSpan = (_calLat1! - _calLat2!) / dy;

    final newLeftLng = _calLng1! - (_calNormPt1!.dx * lngSpan);
    final newRightLng = newLeftLng + lngSpan;
    final newTopLat = _calLat1! + (_calNormPt1!.dy * latSpan);
    final newBottomLat = newTopLat - latSpan;

    setState(() {
      _leftLng = newLeftLng;
      _rightLng = newRightLng;
      _topLat = newTopLat;
      _bottomLat = newBottomLat;
      _syncControllers();
    });

    await _saveKalibrasi();
    _lokasiSayaDanZoom();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kalibrasi 2 Titik Berhasil & Tersimpan Otomatis!'),
          backgroundColor: Color(0xFF0E4D1B),
        ),
      );
    }
  }

  void _terapkanPresetPeta(String jenis) async {
    setState(() {
      if (jenis == 'MSM_BSP') {
        _topLat = 0.583760;
        _bottomLat = 0.523165;
        _leftLng = 121.682450;
        _rightLng = 121.768680;
      } else if (jenis == 'BSP_MLG') {
        _topLat = 0.654320;
        _bottomLat = 0.630530;
        _leftLng = 121.750720;
        _rightLng = 121.785760;
      }
      _syncControllers();
    });
    await _saveKalibrasi();
    _lokasiSayaDanZoom();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Kalibrasi Akurat Peta $jenis Diterapkan!'),
          backgroundColor: const Color(0xFF0E4D1B),
        ),
      );
    }
  }

  Color _getWarnaPinTemuan(InspeksiItem item) {
    if ((item.temuan['buah_mentah'] ?? 0) > 0 ||
        (item.temuan['buah_peram'] ?? 0) > 0) {
      return const Color(0xFFD32F2F);
    }
    if ((item.temuan['buah_tinggal_pokok'] ?? 0) > 0 ||
        (item.temuan['buah_tinggal_piringan'] ?? 0) > 0) {
      return const Color(0xFFF57C00);
    }
    if ((item.temuan['brondolan'] ?? 0) > 0) {
      return const Color(0xFFFBC02D);
    }
    if ((item.temuan['pelepah_tidak_susun'] ?? 0) > 0) {
      return const Color(0xFF7B1FA2);
    }
    if ((item.temuan['pelepah_sengkleh'] ?? 0) > 0) {
      return const Color(0xFF1976D2);
    }
    if ((item.temuan['over_pruning'] ?? 0) > 0) {
      return const Color(0xFF5D4037);
    }
    for (final k in widget.daftarKriteria) {
      if ((item.temuan[k.kode] ?? 0) > 0) {
        return k.color;
      }
    }
    return const Color(0xFF2E7D32);
  }

  String _getLabelTemuanDominan(InspeksiItem item) {
    final List<String> daftar = [];
    for (final k in widget.daftarKriteria) {
      final qty = item.temuan[k.kode] ?? 0;
      if (qty > 0) {
        daftar.add('${k.nama}: $qty ${k.satuan}');
      }
    }
    return daftar.isEmpty ? 'Ancak Bersih (0 Temuan)' : daftar.join('\n');
  }

  Offset _latLngToPixel(double lat, double lng, double canvasW, double canvasH) {
    final normX = ((lng - _leftLng) / (_rightLng - _leftLng)).clamp(0.0, 1.0);
    final normY = ((_topLat - lat) / (_topLat - _bottomLat)).clamp(0.0, 1.0);
    return Offset(normX * canvasW, normY * canvasH);
  }

  void _toggleTracking() {
    if (_isTracking) {
      setState(() => _isTracking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Rekam Trek BERHENTI (${_trackPoints.length} titik)'),
          backgroundColor: Colors.orange.shade800,
        ),
      );
    } else {
      setState(() {
        _isTracking = true;
        if (_currentPos != null) _trackPoints.add(_currentPos!);
      });
    }
  }

  void _zoomIn() {
    if (_isSatelliteMode) {
      final zoom = _satMapController.camera.zoom + 1.0;
      _satMapController.move(
          _satMapController.camera.center, zoom.clamp(3.0, 19.0));
      return;
    }
    final current = _transformController.value.clone();
    if (current.getMaxScaleOnAxis() < 16.0) {
      _transformController.value = current..scale(1.35);
    }
  }

  void _zoomOut() {
    if (_isSatelliteMode) {
      final zoom = _satMapController.camera.zoom - 1.0;
      _satMapController.move(
          _satMapController.camera.center, zoom.clamp(3.0, 19.0));
      return;
    }
    final current = _transformController.value.clone();
    if (current.getMaxScaleOnAxis() > 0.5) {
      _transformController.value = current..scale(0.75);
    }
  }

  Future<void> _lokasiSayaDanZoom() async {
    await _startLiveGps();
    if (!mounted || _currentPos == null) return;

    if (_isSatelliteMode) {
      _satMapController.move(
        LatLng(_currentPos!.latitude, _currentPos!.longitude),
        17.2,
      );
      return;
    }

    final viewSize = MediaQuery.of(context).size;
    final aspect = _pdfOriginalHeight / _pdfOriginalWidth;
    final canvasW = viewSize.width;
    final canvasH = viewSize.width * aspect;

    final targetPt = _latLngToPixel(
      _currentPos!.latitude,
      _currentPos!.longitude,
      canvasW,
      canvasH,
    );

    const double zoomScale = 3.5;
    final tx = (viewSize.width / 2) - (targetPt.dx * zoomScale);
    final ty = (viewSize.height / 2.6) - (targetPt.dy * zoomScale);

    setState(() {
      _transformController.value = Matrix4.identity()
        ..translate(tx, ty)
        ..scale(zoomScale);
    });
  }

  Future<void> _captureScreenshotMap() async {
    try {
      final boundary = _mapCaptureKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData != null) {
        final dir = await getTemporaryDirectory();
        final file = File(
          '${dir.path}/SS_Map_IPD_${DateTime.now().millisecondsSinceEpoch}.png',
        );
        await file.writeAsBytes(byteData.buffer.asUint8List());
        widget.onScreenshotCaptured?.call(file.path);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Screenshot Peta tersimpan untuk Sheet 3 Excel!'),
              backgroundColor: Color(0xFF0E4D1B),
            ),
          );
        }
      }
    } catch (_) {}
  }

  void _tampilkanDetailPin(InspeksiItem item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.location_on, color: _getWarnaPinTemuan(item)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${item.pemanen} • Blok ${item.blok}',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tanggal: ${item.tanggal}',
                style: const TextStyle(fontSize: 12)),
            Text(
              'GPS: ${(item.lat ?? 0).toStringAsFixed(6)}, ${(item.lng ?? 0).toStringAsFixed(6)}',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const Divider(),
            Text(
              _getLabelTemuanDominan(item),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Total Denda: Rp ${item.hitungTotalDenda(widget.daftarKriteria)}',
              style: const TextStyle(
                  fontWeight: FontWeight.bold, color: Color(0xFFB71C1C)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final aspect = _pdfOriginalHeight / _pdfOriginalWidth;
    final canvasW = screenW;
    final canvasH = screenW * aspect;

    final validTemuan = widget.daftarTemuan
        .where(
            (e) => e.lat != null && e.lng != null && (e.lat != 0 || e.lng != 0))
        .toList();

    return Stack(
      children: [
        RepaintBoundary(
          key: _mapCaptureKey,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            color: const Color(0xFFE5ECE5),
            child: _isSatelliteMode
                ? FlutterMap(
                    mapController: _satMapController,
                    options: MapOptions(
                      initialCenter: _currentPos != null
                          ? LatLng(
                              _currentPos!.latitude, _currentPos!.longitude)
                          : const LatLng(0.553500, 121.725500),
                      initialZoom: 16.0,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://mt1.google.com/vt/lyrs=y&x={x}&y={y}&z={z}',
                        userAgentPackageName: 'com.kencana.ipd_plasma',
                      ),
                      if (_trackPoints.length > 1)
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: _trackPoints
                                  .map((p) => LatLng(p.latitude, p.longitude))
                                  .toList(),
                              color: Colors.cyanAccent,
                              strokeWidth: 1.5,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          ...validTemuan.map((item) {
                            final pinColor = _getWarnaPinTemuan(item);
                            return Marker(
                              point: LatLng(item.lat!, item.lng!),
                              width: 14,
                              height: 14,
                              child: GestureDetector(
                                onTap: () => _tampilkanDetailPin(item),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: pinColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: Colors.white, width: 1.0),
                                  ),
                                ),
                              ),
                            );
                          }),
                          if (_currentPos != null)
                            Marker(
                              point: LatLng(_currentPos!.latitude,
                                  _currentPos!.longitude),
                              width: 10,
                              height: 10,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.blueAccent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: Colors.white, width: 1.0),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  )
                : _loadingPdf
                    ? const Center(child: CircularProgressIndicator())
                    : _pdfImageBytes == null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(22),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.08),
                                          blurRadius: 14,
                                        ),
                                      ],
                                    ),
                                    child: const Icon(Icons.map_rounded,
                                        size: 64, color: Color(0xFF0E4D1B)),
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'KANVAS PETA BLOK (PDF & SATELIT)',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Impor Peta Ancak MSM BSP atau Peta Ancak BSP MLG. Peta tersimpan otomatis di HP.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: Colors.black54, fontSize: 12),
                                  ),
                                  const SizedBox(height: 18),
                                  ElevatedButton.icon(
                                    onPressed: _importPdfMap,
                                    icon: const Icon(Icons.upload_file),
                                    label: const Text('IMPOR FILE PETA.PDF'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : InteractiveViewer(
                            transformationController: _transformController,
                            minScale: 0.5,
                            maxScale: 16.0,
                            boundaryMargin: const EdgeInsets.all(260),
                            child: Center(
                              child: GestureDetector(
                                onTapUp: _pickPointStep > 0
                                    ? (details) => _prosesSentuhTitikKalibrasi(
                                        details.localPosition, canvasW, canvasH)
                                    : null,
                                child: SizedBox(
                                  width: canvasW,
                                  height: canvasH,
                                  child: Stack(
                                    children: [
          Image.memory(
                                        _pdfImageBytes!,
                                        width: canvasW,
                                        height: canvasH,
                                        fit: BoxFit.fill,
                                      ),
                                      CustomPaint(
                                        size: Size(canvasW, canvasH),
                                        painter: _PdfTrackPainter(
                                          trackPoints: _trackPoints,
                                          currentPos: _currentPos,
                                          latLngToPixel: (lat, lng) =>
                                              _latLngToPixel(
                                                  lat, lng, canvasW, canvasH),
                                        ),
                                      ),
                                      ...validTemuan.map((item) {
                                        final pt = _latLngToPixel(item.lat!,
                                            item.lng!, canvasW, canvasH);
                                        final pinColor =
                                            _getWarnaPinTemuan(item);
                                        return Positioned(
                                          left: pt.dx - 4.5,
                                          top: pt.dy - 4.5,
                                          child: GestureDetector(
                                            onTap: () =>
                                                _tampilkanDetailPin(item),
                                            child: Container(
                                              width: 9,
                                              height: 9,
                                              decoration: BoxDecoration(
                                                color: pinColor,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                    color: Colors.white,
                                                    width: 0.8),
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
          ),
        ),
        Positioned(
          top: 10,
          left: 10,
          right: 10,
          child: Column(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B3D14).withOpacity(0.92),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 6)
                  ],
                ),
                child: Row(
                  children: [
                    Icon(
                      _isTracking
                          ? Icons.fiber_manual_record
                          : Icons.gps_fixed,
                      color:
                          _isTracking ? Colors.redAccent : Colors.greenAccent,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isSatelliteMode
                                ? 'GOOGLE SATELIT HYBRID'
                                : (_pdfFileName ?? 'Kanvas Peta.PDF'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.amberAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                          Text(
                            _currentPos != null
                                ? '${_currentPos!.latitude.toStringAsFixed(6)}, ${_currentPos!.longitude.toStringAsFixed(6)} (±${_currentPos!.accuracy.toStringAsFixed(0)}m)'
                                : 'Mencari GPS...',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        setState(() {
                          _isSatelliteMode = !_isSatelliteMode;
                        });
                        Future.delayed(const Duration(milliseconds: 200),
                            _lokasiSayaDanZoom);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _isSatelliteMode ? 'Ke PDF' : 'Satelit',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.folder_open,
                          color: Colors.white, size: 20),
                      tooltip: 'Impor Peta.PDF',
                      onPressed: _importPdfMap,
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                    ),
                    IconButton(
                      icon: Icon(
                        _showKalibrasiPanel ? Icons.close : Icons.tune,
                        color: Colors.amberAccent,
                        size: 20,
                      ),
                      tooltip: 'Kalibrasi Lokasi',
                      onPressed: () {
                        setState(() {
                          _showKalibrasiPanel = !_showKalibrasiPanel;
                        });
                      },
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                    ),
                  ],
                ),
              ),
              if (_pickPointStep > 0)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade900,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.touch_app,
                          color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _pickPointStep == 1
                              ? 'SENTUH TITIK REFERENSI 1 DI PETA'
                              : 'SENTUH TITIK REFERENSI 2 DI PETA',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 11),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _pickPointStep = 0),
                        child: const Text('Batal',
                            style: TextStyle(
                                color: Colors.amberAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 11)),
                      ),
                    ],
                  ),
                ),
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.92),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _legendDot(const Color(0xFFD32F2F), 'Mentah'),
                      _legendDot(const Color(0xFFF57C00), 'Tinggal'),
                      _legendDot(const Color(0xFFFBC02D), 'Brondolan'),
                      _legendDot(const Color(0xFF7B1FA2), 'Pelepah'),
                      _legendDot(const Color(0xFF1976D2), 'Sengkleh'),
                      _legendDot(const Color(0xFF5D4037), 'OverPrun'),
                      _legendDot(const Color(0xFF2E7D32), 'Bersih'),
                    ],
                  ),
                ),
              ),
              if (_showKalibrasiPanel)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.97),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF0E4D1B)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'PRESET KALIBRASI PETA KENCANA (UTM 51N)',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          color: Color(0xFF0E4D1B),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => _terapkanPresetPeta('MSM_BSP'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0E4D1B),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                              ),
                              child: const Text('Peta MSM BSP (E & F)',
                                  style: TextStyle(fontSize: 11)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => _terapkanPresetPeta('BSP_MLG'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF1E6B2D),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                              ),
                              child: const Text('Peta BSP MLG (Blok D)',
                                  style: TextStyle(fontSize: 11)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            _showKalibrasiPanel = false;
                            _pickPointStep = 1;
                          });
                        },
                        icon: const Icon(Icons.pin_drop, size: 16),
                        label: const Text('Kalibrasi Sentuh 2 Titik Manual',
                            style: TextStyle(fontSize: 11)),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _topCtrl,
                              style: const TextStyle(fontSize: 11),
                              decoration: const InputDecoration(
                                labelText: 'Lat Atas',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: _botCtrl,
                              style: const TextStyle(fontSize: 11),
                              decoration: const InputDecoration(
                                labelText: 'Lat Bawah',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _leftCtrl,
                              style: const TextStyle(fontSize: 11),
                              decoration: const InputDecoration(
                                labelText: 'Lng Kiri',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: _rightCtrl,
                              style: const TextStyle(fontSize: 11),
                              decoration: const InputDecoration(
                                labelText: 'Lng Kanan',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          ElevatedButton(
                            onPressed: () async {
                              setState(() {
                                _topLat =
                                    double.tryParse(_topCtrl.text) ?? _topLat;
                                _bottomLat = double.tryParse(_botCtrl.text) ??
                                    _bottomLat;
                                _leftLng = double.tryParse(_leftCtrl.text) ??
                                    _leftLng;
                                _rightLng = double.tryParse(_rightCtrl.text) ??
                                    _rightLng;
                                _showKalibrasiPanel = false;
                              });
                              await _saveKalibrasi();
                              _lokasiSayaDanZoom();
                            },
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                            ),
                            child: const Text('Terapkan',
                                style: TextStyle(fontSize: 11)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Positioned(
          right: 12,
          bottom: 84,
          child: Column(
            children: [
              FloatingActionButton.small(
                heroTag: 'btn_zoom_in_pro',
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF0E4D1B),
                onPressed: _zoomIn,
                child: const Icon(Icons.add),
              ),
              const SizedBox(height: 6),
              FloatingActionButton.small(
                heroTag: 'btn_zoom_out_pro',
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF0E4D1B),
                onPressed: _zoomOut,
                child: const Icon(Icons.remove),
              ),
              const SizedBox(height: 10),
              FloatingActionButton(
                heroTag: 'btn_my_loc_pro',
                backgroundColor: const Color(0xFF0E4D1B),
                foregroundColor: Colors.white,
                onPressed: _lokasiSayaDanZoom,
                child: const Icon(Icons.my_location),
              ),
            ],
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 14,
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _toggleTracking,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isTracking
                        ? Colors.red.shade700
                        : const Color(0xFF0E4D1B),
                  ),
                  icon:
                      Icon(_isTracking ? Icons.stop_circle : Icons.play_arrow),
                  label: Text(
                    _isTracking ? 'STOP TREK' : 'TREK GPS ON',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: _captureScreenshotMap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber.shade800,
                ),
                icon: const Icon(Icons.screenshot),
                label: const Text('SS MAP'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(label,
              style:
                  const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _PdfTrackPainter extends CustomPainter {
  final List<Position> trackPoints;
  final Position? currentPos;
  final Offset Function(double lat, double lng) latLngToPixel;

  _PdfTrackPainter({
    required this.trackPoints,
    required this.currentPos,
    required this.latLngToPixel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (trackPoints.length > 1) {
      final trackPaint = Paint()
        ..color = Colors.blueAccent
        ..strokeWidth = 0.8
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = ui.Path();
      for (int i = 0; i < trackPoints.length; i++) {
        final pt =
            latLngToPixel(trackPoints[i].latitude, trackPoints[i].longitude);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(path, trackPaint);
    }

    if (currentPos != null) {
      final myOffset =
          latLngToPixel(currentPos!.latitude, currentPos!.longitude);
      // Pointer lokasi diperkecil 5x lipat agar tidak menutupi nomor blok
      canvas.drawCircle(
          myOffset, 3.0, Paint()..color = Colors.blue.withOpacity(0.28));
      canvas.drawCircle(myOffset, 1.1, Paint()..color = Colors.blue.shade700);
      canvas.drawCircle(
        myOffset,
        1.1,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 0.5
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PdfTrackPainter oldDelegate) => true;
}
