import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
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
  static const String _prefPdfPath = 'saved_ipd_pdf_path_v3';
  static const String _prefPdfName = 'saved_ipd_pdf_name_v3';
  static const String _prefBounds = 'saved_ipd_pdf_bounds_v3';
  static const String _prefTrack = 'saved_ipd_gps_track_v3';

  final GlobalKey _repaintKey = GlobalKey();
  final TransformationController _transformCtrl = TransformationController();
  final MapController _mapController = MapController();

  bool _isGoogleMode = false;
  bool _isSatelitLayer = true;
  bool _isLoadingPdf = false;
  bool _showCenterCrosshair = true;
  String? _pdfFilePath;
  String _pdfFileName = 'Belum ada Peta PDF';
  Uint8List? _pdfImageBytes;
  double _pdfWidth = 1400;
  double _pdfHeight = 990;

  // Batas Georeferensi default terkalibrasi dari grid UTM 51N Peta Ancak MSM BSP
  // Sudut Kiri-Bawah (353300E, 57700N) s/d Kanan-Atas (362900E, 64600N)
  double _minLat = 0.521850;
  double _maxLat = 0.584250;
  double _minLng = 121.681900;
  double _maxLng = 121.768100;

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
      await _renderPdfFile(savedPath, savedName ?? 'Peta_Ancak.pdf');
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
      const double renderW = 2400;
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
        Future.delayed(const Duration(milliseconds: 250), () {
          if (mounted && _curLat != null && _curLng != null) {
            _fokusKeLokasiSaya(zoomScale: 2.2);
          }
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

    // Rekam titik awal langsung saat TREK GPS ON ditekan
    if (_curLat != null && _curLng != null) {
      _trackPoints.add(LatLng(_curLat!, _curLng!));
      _simpanTrackKeStorage();
    }

    setState(() => _isTracking = true);

    _posSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 1,
      ),
    ).listen((Position pos) {
      if (!mounted) return;
      final titikBaru = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _curLat = pos.latitude;
        _curLng = pos.longitude;
        _curAcc = pos.accuracy;
        if (_trackPoints.isEmpty) {
          _trackPoints.add(titikBaru);
        } else {
          final last = _trackPoints.last;
          final d = Geolocator.distanceBetween(
            last.latitude,
            last.longitude,
            titikBaru.latitude,
            titikBaru.longitude,
          );
          if (d >= 1.2) {
            _trackPoints.add(titikBaru);
          }
        }
      });
      _simpanTrackKeStorage();

      if (_isGoogleMode) {
        try {
          _mapController.move(titikBaru, _mapController.camera.zoom);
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

  // Konversi koordinat UTM Zona 51N (Easting, Northing) ke Lat/Lng WGS84
  LatLng _utm51nToLatLng(double easting, double northing) {
    const double a = 6378137.0;
    const double e = 0.081819190842622;
    const double e1sq = 0.00673949674227643;
    const double k0 = 0.9996;
    const double lon0 = 123.0 * math.pi / 180.0; // Central Meridian UTM 51N

    final double x = easting - 500000.0;
    final double y = northing;
    final double m = y / k0;
    final double mu = m /
        (a *
            (1 -
                math.pow(e, 2) / 4 -
                3 * math.pow(e, 4) / 64 -
                5 * math.pow(e, 6) / 256));

    final double e1 = (1 - math.sqrt(1 - math.pow(e, 2))) /
        (1 + math.sqrt(1 - math.pow(e, 2)));
    final double j1 = 3 * e1 / 2 - 27 * math.pow(e1, 3) / 32;
    final double j2 = 21 * math.pow(e1, 2) / 16 - 55 * math.pow(e1, 4) / 32;
    final double j3 = 151 * math.pow(e1, 3) / 96;
    final double j4 = 1097 * math.pow(e1, 4) / 512;

    final double fp = mu +
        j1 * math.sin(2 * mu) +
        j2 * math.sin(4 * mu) +
        j3 * math.sin(6 * mu) +
        j4 * math.sin(8 * mu);

    final double c1 = e1sq * math.pow(math.cos(fp), 2);
    final double t1 = math.pow(math.tan(fp), 2).toDouble();
    final double r1 = a *
        (1 - math.pow(e, 2)) /
        math.pow(1 - math.pow(e, 2) * math.pow(math.sin(fp), 2), 1.5);
    final double n1 =
        a / math.sqrt(1 - math.pow(e, 2) * math.pow(math.sin(fp), 2));
    final double d = x / (n1 * k0);

    final double q1 = n1 * math.tan(fp) / r1;
    final double q2 = math.pow(d, 2) / 2;
    final double q3 =
        (5 + 3 * t1 + 10 * c1 - 4 * math.pow(c1, 2) - 9 * e1sq) *
            math.pow(d, 4) /
            24;
    final double q4 = (61 +
            90 * t1 +
            298 * c1 +
            45 * math.pow(t1, 2) -
            3 * math.pow(c1, 2) -
            252 * e1sq) *
        math.pow(d, 6) /
        720;

    final double latRad = fp - q1 * (q2 - q3 + q4);
    final double q5 = d;
    final double q6 = (1 + 2 * t1 + c1) * math.pow(d, 3) / 6;
    final double q7 = (5 -
            2 * c1 +
            28 * t1 -
            3 * math.pow(c1, 2) +
            8 * e1sq +
            24 * math.pow(t1, 2)) *
        math.pow(d, 5) /
        120;
    final double lonRad = lon0 + (q5 - q6 + q7) / math.cos(fp);

    return LatLng(latRad * 180.0 / math.pi, lonRad * 180.0 / math.pi);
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
          _mapController.camera.center, newZoom.clamp(4.0, 20.5));
      return;
    }
    final current = _transformCtrl.value.clone();
    current.scale(factor);
    setState(() => _transformCtrl.value = current);
  }

  void _fokusKeLokasiSaya({double zoomScale = 3.0}) {
    if (_curLat == null || _curLng == null) {
      _initGpsAwal();
      return;
    }

    if (_isGoogleMode) {
      _mapController.move(LatLng(_curLat!, _curLng!), 18.0);
      return;
    }

    final pt = _latLngToCanvasOffset(_curLat!, _curLng!, _pdfWidth, _pdfHeight);
    final screenW = MediaQuery.of(context).size.width;
    final double tx = (screenW / 2) - (pt.dx * zoomScale);
    final double ty = 200 - (pt.dy * zoomScale);

    final m = Matrix4.identity()
      ..translate(tx, ty)
      ..scale(zoomScale);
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
        title: const Text('Kalibrasi Batas Peta PDF (Avenza)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Kalibrasi sudut bingkai PDF agar posisi titik GPS biru & jalur trek menempel presisi di blok:',
                style: TextStyle(fontSize: 11, color: Colors.black54),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: () {
                  final sw = _utm51nToLatLng(353300, 57700);
                  final ne = _utm51nToLatLng(362900, 64600);
                  minLatCtrl.text = sw.latitude.toStringAsFixed(6);
                  minLngCtrl.text = sw.longitude.toStringAsFixed(6);
                  maxLatCtrl.text = ne.latitude.toStringAsFixed(6);
                  maxLngCtrl.text = ne.longitude.toStringAsFixed(6);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal.shade800,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.grid_on, size: 16),
                label: const Text('Preset Grid UTM Peta Ancak MSM BSP',
                    style: TextStyle(fontSize: 11)),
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
                    minLatCtrl.text = (_curLat! - 0.028).toStringAsFixed(6);
                    maxLatCtrl.text = (_curLat! + 0.028).toStringAsFixed(6);
                    minLngCtrl.text = (_curLng! - 0.042).toStringAsFixed(6);
                    maxLngCtrl.text = (_curLng! + 0.042).toStringAsFixed(6);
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
          width: 10,
          height: 10,
          child: Tooltip(
            message: '${item.pemanen} (${item.blok})',
            child: Container(
              decoration: BoxDecoration(
                color: _warnaMarkerTemuan(item),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.2),
              ),
            ),
          ),
        ),
      );
    }

    // Pointer Lokasi GPS 5x lebih kecil (diameter 4.5px) agar tidak menutupi ancak
    if (_curLat != null && _curLng != null) {
      markers.add(
        Marker(
          point: LatLng(_curLat!, _curLng!),
          width: 12,
          height: 12,
          child: Center(
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: const Color(0xFF007AFF).withOpacity(0.22),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Container(
                  width: 4.5,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFF007AFF),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 0.9),
                  ),
                ),
              ),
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
        // HEADER KONTROL PETA
        Container(
          margin: const EdgeInsets.fromLTRB(10, 6, 10, 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF14451E),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.explore,
                      color: Colors.greenAccent, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isGoogleMode
                              ? (_isSatelitLayer
                                  ? 'Google / Esri Satelit'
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
                          'Trek: ${jarakMeter.toStringAsFixed(0)} m (${_trackPoints.length} titik) • Akurasi ±${_curAcc.toStringAsFixed(0)}m',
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
                            horizontal: 8, vertical: 5),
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
                          horizontal: 10, vertical: 5),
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
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        minimumSize: const Size(0, 30),
                      ),
                      icon: const Icon(Icons.folder_open, size: 14),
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
                            vertical: 5, horizontal: 9),
                        minimumSize: const Size(0, 30),
                      ),
                      icon: const Icon(Icons.delete_forever, size: 14),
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
                          vertical: 5, horizontal: 9),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: const Icon(Icons.tune, size: 14),
                    label: const Text('Kalibrasi',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),

        // LEGENDA KATEGORI TEMUAN (TETAP TIDAK DIUBAH)
        Container(
          height: 28,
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
                    width: 9,
                    height: 9,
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

        // KANVAS PETA BERGAYA AVENZA MAPS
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
                            _curLat ?? 0.548059,
                            _curLng ?? 121.721375,
                          ),
                          initialZoom: 16.5,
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
                                  color: const Color(0xFF007AFF),
                                  strokeWidth: 2.8,
                                  borderColor: Colors.white,
                                  borderStrokeWidth: 1.0,
                                ),
                              ],
                            ),
                          MarkerLayer(markers: _buildFlutterMapMarkers()),
                        ],
                      )
                    : _isLoadingPdf
                        ? const Center(child: CircularProgressIndicator())
                        : _pdfImageBytes == null
                            ? Container(
                                color: const Color(0xFF6E6E6E),
                                alignment: Alignment.center,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.picture_as_pdf,
                                        size: 56, color: Colors.white70),
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Belum ada Peta PDF Blok yang diimpor.',
                                      style: TextStyle(color: Colors.white),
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
                                color: const Color(0xFF6E6E6E),
                                alignment: Alignment.center,
                                child: InteractiveViewer(
                                  transformationController: _transformCtrl,
                                  minScale: 0.4,
                                  maxScale: 18.0,
                                  boundaryMargin: const EdgeInsets.all(240),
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
                                            // Jalur Trek GPS
                                            if (trackOffsets.length >= 2)
                                              CustomPaint(
                                                painter: _GpsTrackPainter(
                                                    trackOffsets),
                                              ),
                                            // Marker Titik Temuan IPD (Kecil & Presisi)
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
                                                left: pos.dx - 2.5,
                                                top: pos.dy - 2.5,
                                                child: Tooltip(
                                                  message:
                                                      '${it.pemanen} (${it.blok})',
                                                  child: Container(
                                                    width: 5.0,
                                                    height: 5.0,
                                                    decoration: BoxDecoration(
                                                      color:
                                                          _warnaMarkerTemuan(
                                                              it),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                          color: Colors.white,
                                                          width: 0.8),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            }),
                                            // Pointer Lokasi GPS 5x Lebih Kecil (3.5px)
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
                                                    left: me.dx - 5.0,
                                                    top: me.dy - 5.0,
                                                    child: Container(
                                                      width: 10.0,
                                                      height: 10.0,
                                                      decoration: BoxDecoration(
                                                        color: const Color(
                                                                0xFF007AFF)
                                                            .withOpacity(0.22),
                                                        shape: BoxShape.circle,
                                                      ),
                                                      child: Center(
                                                        child: Container(
                                                          width: 3.5,
                                                          height: 3.5,
                                                          decoration:
                                                              BoxDecoration(
                                                            color: const Color(
                                                                0xFF007AFF),
                                                            shape:
                                                                BoxShape.circle,
                                                            border: Border.all(
                                                                color: Colors
                                                                    .white,
                                                                width: 0.7),
                                                          ),
                                                        ),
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

              // CROSSHAIR BIDIK TENGAH ALA AVENZA MAPS
              if (_showCenterCrosshair &&
                  (_isGoogleMode || _pdfImageBytes != null))
                IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CustomPaint(
                        painter: _AvenzaCrosshairPainter(),
                      ),
                    ),
                  ),
                ),

              // TOMBOL KOMPAS / FOKUS GPS ALA AVENZA DI KANAN ATAS
              Positioned(
                right: 12,
                top: 12,
                child: Column(
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'avenza_gps_btn',
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF14451E),
       onPressed: () => _fokusKeLokasiSaya(zoomScale: 3.5),
                      child: const Icon(Icons.near_me),
                    ),
                    const SizedBox(height: 6),
                    FloatingActionButton.small(
                      heroTag: 'avenza_crosshair_toggle',
                      backgroundColor: Colors.white,
                      foregroundColor: _showCenterCrosshair
                          ? const Color(0xFF14451E)
                          : Colors.grey,
                      onPressed: () => setState(
                          () => _showCenterCrosshair = !_showCenterCrosshair),
                      child: const Icon(Icons.gps_fixed, size: 18),
                    ),
                  ],
                ),
              ),

              // TOMBOL ZOOM IN / OUT DI KANAN BAWAH
              if (_isGoogleMode || _pdfImageBytes != null)
                Positioned(
                  right: 12,
                  bottom: 42,
                  child: Column(
                    children: [
                      FloatingActionButton.small(
                        heroTag: 'zoom_in_avenza',
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black87,
                        onPressed: () => _zoomKanvas(1.4),
                        child: const Icon(Icons.add),
                      ),
                      const SizedBox(height: 6),
                      FloatingActionButton.small(
                        heroTag: 'zoom_out_avenza',
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black87,
                        onPressed: () => _zoomKanvas(0.72),
                        child: const Icon(Icons.remove),
                      ),
                    ],
                  ),
                ),

              // BILAH KOORDINAT LIVE DI BAGIAN BAWAH KANVAS ALA AVENZA
              Positioned(
                left: 48,
                right: 48,
                bottom: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.94),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 4),
                    ],
                  ),
                  child: Text(
                    _curLat != null && _curLng != null
                        ? '${_curLat!.toStringAsFixed(6)}, ${_curLng!.toStringAsFixed(6)}'
                        : 'Mencari koordinat GPS...',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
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
                    padding: const EdgeInsets.symmetric(vertical: 11),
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
                        vertical: 11, horizontal: 10),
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
                    padding: const EdgeInsets.symmetric(vertical: 11),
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

class _AvenzaCrosshairPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringPaint = Paint()
      ..color = Colors.black87
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final dotPaint = Paint()
      ..color = Colors.black87
      ..style = PaintingStyle.fill;

    canvas.drawCircle(center, 9, ringPaint);
    canvas.drawCircle(center, 1.5, dotPaint);
    canvas.drawLine(Offset(center.dx - 13, center.dy),
        Offset(center.dx - 6, center.dy), ringPaint);
    canvas.drawLine(Offset(center.dx + 6, center.dy),
        Offset(center.dx + 13, center.dy), ringPaint);
    canvas.drawLine(Offset(center.dx, center.dy - 13),
        Offset(center.dx, center.dy - 6), ringPaint);
    canvas.drawLine(Offset(center.dx, center.dy + 6),
        Offset(center.dx, center.dy + 13), ringPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GpsTrackPainter extends CustomPainter {
  final List<Offset> points;
  _GpsTrackPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final outlinePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final trackPaint = Paint()
      ..color = const Color(0xFF0066FF)
      ..strokeWidth = 1.6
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
