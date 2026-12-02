import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ipd_models.dart';

class PdfMapView extends StatefulWidget {
  final List<InspeksiItem> daftarTemuan;
  final List<KriteriaIpd> daftarKriteria;
  final Function(String path)? onScreenshotCaptured;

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
  static const String _prefPdfPath = 'saved_ipd_pdf_path_v2';
  static const String _prefPdfName = 'saved_ipd_pdf_name_v2';
  static const String _prefBounds = 'saved_ipd_pdf_bounds_v2';
  static const String _prefTrack = 'saved_ipd_gps_track_v2';

  final GlobalKey _repaintKey = GlobalKey();
  final TransformationController _transformCtrl = TransformationController();
  final MapController _mapController = MapController();

  bool _isGoogleMode = false;
  bool _isSatelitLayer = true;
  bool _isLoadingPdf = false;
  String? _pdfFilePath;
  String _pdfFileName = 'Belum ada Peta PDF';
  Uint8List? _pdfImageBytes;
  double _pdfWidth = 1400;
  double _pdfHeight = 990;

  // Batas koordinat area Peta Ancak MSM BSP (Wanggarasi)
  double _minLat = 0.520000;
  double _maxLat = 0.575000;
  double _minLng = 121.685000;
  double _maxLng = 121.745000;

  // GPS Live & Jalur Trek
  double? _curLat;
  double? _curLng;
  double _curAcc = 0;
  bool _isTracking = false;
  StreamSubscription<Position>? _posSub;
  final List<LatLng> _trackPoints = [];

  @override
  void initState() {
    super.initState();
    _loadSavedState();
    _initGpsAwal();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _transformCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedState() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPath = prefs.getString(_prefPdfPath);
    final savedName = prefs.getString(_prefPdfName);
    final savedBoundsStr = prefs.getString(_prefBounds);
    final savedTrackStr = prefs.getString(_prefTrack);

    if (savedBoundsStr != null) {
      try {
        final b = jsonDecode(savedBoundsStr);
        _minLat = (b['minLat'] as num).toDouble();
        _maxLat = (b['maxLat'] as num).toDouble();
        _minLng = (b['minLng'] as num).toDouble();
        _maxLng = (b['maxLng'] as num).toDouble();
      } catch (_) {}
    }

    if (savedTrackStr != null) {
      try {
        final list = jsonDecode(savedTrackStr) as List;
        _trackPoints.clear();
        for (final pt in list) {
          _trackPoints.add(
            LatLng(
              (pt['lat'] as num).toDouble(),
              (pt['lng'] as num).toDouble(),
            ),
          );
        }
      } catch (_) {}
    }

    if (savedPath != null && await File(savedPath).exists()) {
      await _renderPdfFile(savedPath, savedName ?? 'Peta_Blok.pdf');
    } else if (mounted) {
      setState(() {});
    }
  }

  Future<void> _renderPdfFile(String filePath, String fileName) async {
    setState(() => _isLoadingPdf = true);
    try {
      final doc = await PdfDocument.openFile(filePath);
      final page = await doc.getPage(1);
      final double aspect = page.width / page.height;
      const double renderW = 2200;
      final double renderH = renderW / aspect;

      final pageImage = await page.render(
        width: renderW,
        height: renderH,
        format: PdfPageImageFormat.png,
        backgroundColor: '#FFFFFF',
      );
      await page.close();
      await doc.close();

      if (pageImage != null && mounted) {
        setState(() {
          _pdfFilePath = filePath;
          _pdfFileName = fileName;
          _pdfImageBytes = pageImage.bytes;
          _pdfWidth = renderW;
          _pdfHeight = renderH;
          _isGoogleMode = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Gagal memuat PDF: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingPdf = false);
    }
  }

  Future<void> _imporAtauGantiPdf() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (res == null || res.files.single.path == null) return;

      final srcFile = File(res.files.single.path!);
      final origName = res.files.single.name;

      final appDir = await getApplicationDocumentsDirectory();
      final permFile = File('${appDir.path}/peta_blok_permanen.pdf');
      await srcFile.copy(permFile.path);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefPdfPath, permFile.path);
      await prefs.setString(_prefPdfName, origName);

      await _renderPdfFile(permFile.path, origName);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Peta "$origName" tersimpan permanen!'),
            backgroundColor: const Color(0xFF0E4D1B),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memilih PDF: $e')),
        );
      }
    }
  }

  Future<void> _hapusPdfPermanen() async {
    if (_pdfFilePath == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Peta PDF?'),
        content: Text(
            'Peta "$_pdfFileName" akan dihapus dari penyimpanan aplikasi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus Peta'),
          ),
        ],
      ),
    );

    if (ok == true) {
      try {
        final f = File(_pdfFilePath!);
        if (await f.exists()) await f.delete();
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefPdfPath);
      await prefs.remove(_prefPdfName);

      if (mounted) {
        setState(() {
          _pdfFilePath = null;
          _pdfFileName = 'Belum ada Peta PDF';
          _pdfImageBytes = null;
        });
      }
    }
  }

  Future<void> _initGpsAwal() async {
    try {
      bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.bestForNavigation,
        );
        if (mounted) {
          setState(() {
            _curLat = pos.latitude;
            _curLng = pos.longitude;
            _curAcc = pos.accuracy;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleTrekGps() async {
    if (_isTracking) {
      await _posSub?.cancel();
      _posSub = null;
      setState(() => _isTracking = false);
      await _simpanTrackKeStorage();
      return;
    }

    bool enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aktifkan GPS HP terlebih dahulu!')),
        );
      }
      return;
    }

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return;
    }

    setState(() => _isTracking = true);

    _posSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
      ),
    ).listen((Position pos) {
      if (!mounted) return;
      final titikBaru = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _curLat = pos.latitude;
        _curLng = pos.longitude;
        _curAcc = pos.accuracy;
        _trackPoints.add(titikBaru);
      });
      _simpanTrackKeStorage();

      if (_isGoogleMode) {
        try {
          _mapController.move(titikBaru, 17.5);
        } catch (_) {}
      }
    });
  }

  Future<void> _simpanTrackKeStorage() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = _trackPoints
        .map((p) => {'lat': p.latitude, 'lng': p.longitude})
        .toList();
    await prefs.setString(_prefTrack, jsonEncode(encoded));
  }

  Future<void> _hapusJalurTrek() async {
    setState(() => _trackPoints.clear());
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefTrack);
  }
    double _hitungJarakTrackMeter() {
    if (_trackPoints.length < 2) return 0;
    double total = 0;
    for (int i = 1; i < _trackPoints.length; i++) {
      total += Geolocator.distanceBetween(
        _trackPoints[i - 1].latitude,
        _trackPoints[i - 1].longitude,
        _trackPoints[i].latitude,
        _trackPoints[i].longitude,
      );
    }
    return total;
  }

  Offset _latLngToCanvasOffset(double lat, double lng, double w, double h) {
    final double xRatio =
        ((lng - _minLng) / (_maxLng - _minLng)).clamp(0.0, 1.0);
    final double yRatio =
        ((_maxLat - lat) / (_maxLat - _minLat)).clamp(0.0, 1.0);
    return Offset(xRatio * w, yRatio * h);
  }

  void _zoomKanvas(double factor) {
    if (_isGoogleMode) {
      final currentZoom = _mapController.camera.zoom;
      final newZoom = factor > 1.0 ? currentZoom + 1.0 : currentZoom - 1.0;
      _mapController.move(
          _mapController.camera.center, newZoom.clamp(4.0, 20.0));
      return;
    }
    final current = _transformCtrl.value.clone();
    current.scale(factor);
    setState(() => _transformCtrl.value = current);
  }

  void _fokusKeLokasiSaya() {
    if (_curLat == null || _curLng == null) {
      _initGpsAwal();
      return;
    }

    if (_isGoogleMode) {
      _mapController.move(LatLng(_curLat!, _curLng!), 17.5);
      return;
    }

    final pt = _latLngToCanvasOffset(_curLat!, _curLng!, _pdfWidth, _pdfHeight);
    final screenW = MediaQuery.of(context).size.width;
    const double scale = 2.5;
    final double tx = (screenW / 2) - (pt.dx * scale);
    final double ty = 220 - (pt.dy * scale);

    final m = Matrix4.identity()
      ..translate(tx, ty)
      ..scale(scale);
    setState(() => _transformCtrl.value = m);
  }

  Future<void> _bukaDialogKalibrasi() async {
    final minLatCtrl = TextEditingController(text: _minLat.toStringAsFixed(6));
    final maxLatCtrl = TextEditingController(text: _maxLat.toStringAsFixed(6));
    final minLngCtrl = TextEditingController(text: _minLng.toStringAsFixed(6));
    final maxLngCtrl = TextEditingController(text: _maxLng.toStringAsFixed(6));

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kalibrasi Batas Peta PDF',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Sesuaikan batas koordinat sudut Peta PDF agar posisi GPS & jalur trek menempel tepat di blok:',
                style: TextStyle(fontSize: 11, color: Colors.black54),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: maxLatCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Batas Atas (North / Max Lat)',
                    isDense: true,
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: minLatCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Batas Bawah (South / Min Lat)',
                    isDense: true,
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: minLngCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Batas Kiri (West / Min Lng)',
                    isDense: true,
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: maxLngCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Batas Kanan (East / Max Lng)',
                    isDense: true,
                    border: OutlineInputBorder()),
              ),
              if (_curLat != null && _curLng != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    minLatCtrl.text = (_curLat! - 0.025).toStringAsFixed(6);
                    maxLatCtrl.text = (_curLat! + 0.025).toStringAsFixed(6);
                    minLngCtrl.text = (_curLng! - 0.030).toStringAsFixed(6);
                    maxLngCtrl.text = (_curLng! + 0.030).toStringAsFixed(6);
                  },
                  icon: const Icon(Icons.my_location, size: 16),
                  label: const Text('Pusatkan ke Posisi GPS Saat Ini',
                      style: TextStyle(fontSize: 11)),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0E4D1B),
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Simpan Kalibrasi'),
          ),
        ],
      ),
    );

    if (saved == true) {
      setState(() {
        _minLat = double.tryParse(minLatCtrl.text) ?? _minLat;
        _maxLat = double.tryParse(maxLatCtrl.text) ?? _maxLat;
        _minLng = double.tryParse(minLngCtrl.text) ?? _minLng;
        _maxLng = double.tryParse(maxLngCtrl.text) ?? _maxLng;
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefBounds,
        jsonEncode({
          'minLat': _minLat,
          'maxLat': _maxLat,
          'minLng': _minLng,
          'maxLng': _maxLng,
        }),
      );
    }
  }

  Future<void> _ambilScreenshotPeta() async {
    try {
      final boundary = _repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final dir = await getApplicationDocumentsDirectory();
      final file = File(
          '${dir.path}/MAP_IPD_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(byteData.buffer.asUint8List());

      widget.onScreenshotCaptured?.call(file.path);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Screenshot Peta Berhasil Disimpan untuk Excel!'),
            backgroundColor: Color(0xFF0E4D1B),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal screenshot peta: $e')),
        );
      }
    }
  }

  Color _warnaMarkerTemuan(InspeksiItem item) {
    final denda = item.hitungTotalDenda(widget.daftarKriteria);
    if (denda == 0) return const Color(0xFF2E7D32);
    for (final k in widget.daftarKriteria) {
      if ((item.temuan[k.kode] ?? 0) > 0) {
        return k.color;
      }
    }
    return Colors.red;
  }

  List<Marker> _buildFlutterMapMarkers() {
    final List<Marker> markers = [];

    for (final item in widget.daftarTemuan) {
      if (item.lat == null || item.lng == null) continue;
      markers.add(
        Marker(
          point: LatLng(item.lat!, item.lng!),
          width: 22,
          height: 22,
          child: Tooltip(
            message: '${item.pemanen} (${item.blok})',
            child: Container(
              decoration: BoxDecoration(
                color: _warnaMarkerTemuan(item),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        ),
      );
    }

    if (_curLat != null && _curLng != null) {
      markers.add(
        Marker(
          point: LatLng(_curLat!, _curLng!),
          width: 24,
          height: 24,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.blue,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
          ),
        ),
      );
    }

    return markers;
  }
    @override
  Widget build(BuildContext context) {
    final double jarakMeter = _hitungJarakTrackMeter();

    return Column(
      children: [
        // HEADER KONTROL PETA (Mode Google/PDF, Satelit/Jalan, Impor/Ganti, Hapus, Kalibrasi)
        Container(
          margin: const EdgeInsets.fromLTRB(10, 8, 10, 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF14451E),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.my_location,
                      color: Colors.greenAccent, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isGoogleMode
                              ? (_isSatelitLayer
                                  ? 'Peta Satelit (Google/Esri)'
                                  : 'Peta Jalan (OSM)')
                              : _pdfFileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.amberAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 12),
                        ),
                        Text(
                          _curLat != null
                              ? '${_curLat!.toStringAsFixed(6)}, ${_curLng!.toStringAsFixed(6)} (±${_curAcc.toStringAsFixed(0)}m) • Trek: ${jarakMeter.toStringAsFixed(0)}m'
                              : 'Mencari sinyal GPS...',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                  if (_isGoogleMode) ...[
                    InkWell(
                      onTap: () =>
                          setState(() => _isSatelitLayer = !_isSatelitLayer),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade800,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _isSatelitLayer ? 'Jalan' : 'Satelit',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                  InkWell(
                    onTap: () =>
                        setState(() => _isGoogleMode = !_isGoogleMode),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white30),
                      ),
                      child: Text(
                        _isGoogleMode ? 'Peta PDF' : 'Google Map',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _imporAtauGantiPdf,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        minimumSize: const Size(0, 32),
                      ),
                      icon: const Icon(Icons.folder_open, size: 15),
                      label: Text(
                        _pdfFilePath == null ? 'Impor PDF' : 'Ganti PDF',
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  if (_pdfFilePath != null) ...[
                    const SizedBox(width: 6),
                    ElevatedButton.icon(
                      onPressed: _hapusPdfPermanen,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            vertical: 6, horizontal: 10),
                        minimumSize: const Size(0, 32),
                      ),
                      icon: const Icon(Icons.delete_forever, size: 15),
                      label: const Text('Hapus',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ],
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    onPressed: _bukaDialogKalibrasi,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          vertical: 6, horizontal: 10),
                      minimumSize: const Size(0, 32),
                    ),
                    icon: const Icon(Icons.tune, size: 15),
                    label: const Text('Kalibrasi',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),

        // LEGENDA KATEGORI TEMUAN (TIDAK DIUBAH SAMA SEKALI)
        Container(
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black12),
          ),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: widget.daftarKriteria.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (ctx, idx) {
              final k = widget.daftarKriteria[idx];
              return Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: k.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    k.nama,
                    style: const TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w600),
                  ),
                ],
              );
            },
          ),
        ),

        // KANVAS PETA UTAMA (UKURAN & RASIO PENUH SESUAI PETA PDF)
        Expanded(
          child: Stack(
            children: [
              RepaintBoundary(
                key: _repaintKey,
                child: _isGoogleMode
                    ? FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: LatLng(
                            _curLat ?? 0.545076,
                            _curLng ?? 121.709986,
                          ),
                          initialZoom: 16.0,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: _isSatelitLayer
                                ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                                : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.kencana.ipd_plasma',
                          ),
                          if (_trackPoints.length >= 2)
                            PolylineLayer(
                              polylines: [
                                Polyline(
                                  points: _trackPoints,
                                  color: const Color(0xFF0066FF),
                                  strokeWidth: 4.5,
                                  borderColor: Colors.white,
                                  borderStrokeWidth: 1.5,
                                ),
                              ],
                            ),
                          MarkerLayer(markers: _buildFlutterMapMarkers()),
                        ],
                      )
                    : _isLoadingPdf
                        ? const Center(child: CircularProgressIndicator())
                        : _pdfImageBytes == null
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.picture_as_pdf,
                                        size: 56, color: Colors.black38),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Belum ada Peta PDF Blok yang diimpor.',
                                      style: TextStyle(color: Colors.black54),
                                    ),
                                    const SizedBox(height: 10),
                                    ElevatedButton.icon(
                                      onPressed: _imporAtauGantiPdf,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFF0E4D1B),
                                        foregroundColor: Colors.white,
                                      ),
                                      icon: const Icon(Icons.upload_file),
                                      label: const Text('Impor Peta PDF Blok'),
                                    ),
                                  ],
                                ),
                              )
                            : Container(
                                color: Colors.white,
                                alignment: Alignment.center,
                                child: InteractiveViewer(
                                  transformationController: _transformCtrl,
                                  minScale: 0.5,
                                  maxScale: 14.0,
                                  boundaryMargin: const EdgeInsets.all(80),
                                  child: AspectRatio(
                                    aspectRatio: _pdfWidth / _pdfHeight,
                                    child: LayoutBuilder(
                                      builder: (ctx, box) {
                                        final double cw = box.maxWidth;
                                        final double ch = box.maxHeight;
                                        final List<Offset> trackOffsets =
                                            _trackPoints
                                                .map((p) =>
                                                    _latLngToCanvasOffset(
                                                        p.latitude,
                                                        p.longitude,
                                                        cw,
                                                        ch))
                                                .toList();

                                        return Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            Image.memory(
                                              _pdfImageBytes!,
                                              fit: BoxFit.fill,
                                            ),
                                            if (trackOffsets.length >= 2)
                                              CustomPaint(
                                                painter: _GpsTrackPainter(
                                                    trackOffsets),
                                              ),
                                            ...widget.daftarTemuan
                                                .where((it) =>
                                                    it.lat != null &&
                                                    it.lng != null)
                                                .map((it) {
                                              final pos =
                                                  _latLngToCanvasOffset(
                                                      it.lat!,
                                                      it.lng!,
                                                      cw,
                                                      ch);
                                              return Positioned(
                                                left: pos.dx - 7,
                                                top: pos.dy - 7,
                                                child: Tooltip(
                                                  message:
                                                      '${it.pemanen} (${it.blok})',
                                                  child: Container(
                                                    width: 14,
                                                    height: 14,
                                                    decoration: BoxDecoration(
                                                      color:
                                                          _warnaMarkerTemuan(
                                                              it),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                          color: Colors.white,
                                                          width: 2),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            }),
                                            if (_curLat != null &&
                                                _curLng != null)
                                              Builder(
                                                builder: (_) {
                                                  final me =
                                                      _latLngToCanvasOffset(
                                                          _curLat!,
                                                          _curLng!,
                                                          cw,
                                                          ch);
                                                  return Positioned(
                                                    left: me.dx - 8,
                                                    top: me.dy - 8,
                                                    child: Container(
                                                      width: 16,
                                                      height: 16,
                                                      decoration: BoxDecoration(
                                                        color: Colors.blue,
                                                        shape: BoxShape.circle,
                                                        border: Border.all(
                                                            color: Colors.white,
                                                            width: 2.5),
                                                        boxShadow: const [
                                                          BoxShadow(
                                                              color: Colors
                                                                  .black38,
                                                              blurRadius: 4),
                                                        ],
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              ),
              ),

              // TOMBOL ZOOM & FOKUS GPS DI KANAN BAWAH KANVAS
              Positioned(
                right: 12,
                bottom: 12,
                child: Column(
                  children: [
                    if (_isGoogleMode || _pdfImageBytes != null) ...[
                      FloatingActionButton.small(
                        heroTag: 'zoom_in_pdf',
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black87,
                        onPressed: () => _zoomKanvas(1.35),
                        child: const Icon(Icons.add),
                      ),
                      const SizedBox(height: 6),
                      FloatingActionButton.small(
                        heroTag: 'zoom_out_pdf',
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black87,
                        onPressed: () => _zoomKanvas(0.75),
                        child: const Icon(Icons.remove),
                      ),
                      const SizedBox(height: 6),
                    ],
                    FloatingActionButton.small(
                      heroTag: 'gps_focus_btn',
                      backgroundColor: const Color(0xFF14451E),
                      foregroundColor: Colors.white,
                      onPressed: _fokusKeLokasiSaya,
                      child: const Icon(Icons.my_location),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // TOMBOL BAWAH: TREK GPS ON/STOP, RESET TREK, & SS MAP
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  onPressed: _toggleTrekGps,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isTracking
                        ? Colors.red.shade700
                        : const Color(0xFF14451E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: Icon(_isTracking ? Icons.stop : Icons.play_arrow),
                  label: Text(
                    _isTracking ? 'STOP TREK GPS' : 'TREK GPS ON',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
              if (_trackPoints.isNotEmpty) ...[
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: _hapusJalurTrek,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Icon(Icons.refresh, size: 18),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: _ambilScreenshotPeta,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber.shade800,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.screenshot, size: 18),
                  label: const Text(
                    'SS MAP',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GpsTrackPainter extends CustomPainter {
  final List<Offset> points;
  _GpsTrackPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final outlinePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final trackPaint = Paint()
      ..color = const Color(0xFF0066FF)
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final path = ui.Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }

    canvas.drawPath(path, outlinePaint);
    canvas.drawPath(path, trackPaint);
  }

  @override
  bool shouldRepaint(covariant _GpsTrackPainter oldDelegate) => true;
}
