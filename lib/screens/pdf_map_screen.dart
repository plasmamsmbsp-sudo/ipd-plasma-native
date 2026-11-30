import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ipd_models.dart';

class PdfMapScreen extends StatefulWidget {
  final List<InspeksiItem> daftarTemuan;
  final Function(String screenshotPath)? onScreenshotCaptured;

  const PdfMapScreen({
    super.key,
    required this.daftarTemuan,
    this.onScreenshotCaptured,
  });

  @override
  State<PdfMapScreen> createState() => _PdfMapScreenState();
}

class _PdfMapScreenState extends State<PdfMapScreen> {
  final GlobalKey _mapCaptureKey = GlobalKey();
  final TransformationController _transformController = TransformationController();

  Uint8List? _pdfImageBytes;
  double _imgWidth = 1000;
  double _imgHeight = 700;
  String? _pdfFileName;
  bool _loadingPdf = false;

  bool _isTracking = false;
  StreamSubscription<Position>? _gpsSub;
  Position? _currentPos;
  final List<Position> _trackPoints = [];

  double _topLat = 0.575000;
  double _bottomLat = 0.515000;
  double _leftLng = 121.665000;
  double _rightLng = 121.755000;

  @override
  void initState() {
    super.initState();
    _loadKalibrasi();
    _initGps();
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _transformController.dispose();
    super.dispose();
  }

  Future<void> _loadKalibrasi() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _topLat = prefs.getDouble('map_top_lat') ?? 0.575000;
      _bottomLat = prefs.getDouble('map_bot_lat') ?? 0.515000;
      _leftLng = prefs.getDouble('map_left_lng') ?? 121.665000;
      _rightLng = prefs.getDouble('map_right_lng') ?? 121.755000;
    });
  }

  Future<void> _saveKalibrasi() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('map_top_lat', _topLat);
    await prefs.setDouble('map_bot_lat', _bottomLat);
    await prefs.setDouble('map_left_lng', _leftLng);
    await prefs.setDouble('map_right_lng', _rightLng);
  }

  Future<void> _initGps() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        if (mounted) {
          setState(() => _currentPos = pos);
        }
      }
    } catch (_) {}
  }

  Future<void> _importPdfMap() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result != null && result.files.single.path != null) {
      setState(() => _loadingPdf = true);
      try {
        final doc = await PdfDocument.openFile(result.files.single.path!);
        final page = await doc.getPage(1);
        final pageImage = await page.render(
          width: page.width * 2,
          height: page.height * 2,
          format: PdfPageImageFormat.png,
        );
        await page.close();
        await doc.close();

        if (pageImage != null && mounted) {
          setState(() {
            _pdfFileName = result.files.single.name;
            _pdfImageBytes = pageImage.bytes;
            _imgWidth = pageImage.width!.toDouble();
            _imgHeight = pageImage.height!.toDouble();
          });
          Future.delayed(const Duration(milliseconds: 300), _lokasiSayaDanZoom);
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
  }

  Offset _latLngToPixel(double lat, double lng, double canvasW, double canvasH) {
    final normX = ((lng - _leftLng) / (_rightLng - _leftLng)).clamp(0.02, 0.98);
    final normY = ((_topLat - lat) / (_topLat - _bottomLat)).clamp(0.02, 0.98);
    return Offset(normX * canvasW, normY * canvasH);
  }

  void _toggleTracking() {
    if (_isTracking) {
      _gpsSub?.cancel();
      setState(() => _isTracking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Rekam Trek BERHENTI (${_trackPoints.length} titik tersimpan)'),
          backgroundColor: Colors.orange.shade800,
        ),
      );
    } else {
      setState(() {
        _isTracking = true;
        if (_currentPos != null) _trackPoints.add(_currentPos!);
      });
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 2,
        ),
      ).listen((Position pos) {
        if (!mounted) return;
        setState(() {
          _currentPos = pos;
          _trackPoints.add(pos);
        });
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rekam Trek AKTIF — Berjalan mengikuti pergerakan GPS'),
          backgroundColor: Color(0xFF1B5E20),
        ),
      );
    }
  }

  void _zoomIn() {
    final current = _transformController.value.clone();
    final scale = current.getMaxScaleOnAxis();
    if (scale < 10.0) {
      _transformController.value = current..scale(1.35);
    }
  }

  void _zoomOut() {
    final current = _transformController.value.clone();
    final scale = current.getMaxScaleOnAxis();
    if (scale > 0.6) {
      _transformController.value = current..scale(0.75);
    }
  }

  Future<void> _lokasiSayaDanZoom() async {
    await _initGps();
    if (!mounted || _currentPos == null) return;

    final viewSize = MediaQuery.of(context).size;
    final aspect = _imgHeight / _imgWidth;
    final canvasW = viewSize.width;
    final canvasH = viewSize.width * aspect;

    final targetPt = _latLngToPixel(
      _currentPos!.latitude,
      _currentPos!.longitude,
      canvasW,
      canvasH,
    );

    const double zoomScale = 3.0;
    final tx = (viewSize.width / 2) - (targetPt.dx * zoomScale);
    final ty = (viewSize.height / 2.3) - (targetPt.dy * zoomScale);

    setState(() {
      _transformController.value = Matrix4.identity()
        ..translate(tx, ty)
        ..scale(zoomScale);
    });
  }
    void _bukaDialogKalibrasi() {
    final topCtrl = TextEditingController(text: _topLat.toString());
    final botCtrl = TextEditingController(text: _bottomLat.toString());
    final leftCtrl = TextEditingController(text: _leftLng.toString());
    final rightCtrl = TextEditingController(text: _rightLng.toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Kalibrasi Batas Peta PDF',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Sesuaikan koordinat tepi peta agar titik biru pas di blok Anda (atau ketuk "Pas-kan Posisi Saya Sekarang"):',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              if (_currentPos != null)
                ElevatedButton.icon(
                  onPressed: () async {
                    setState(() {
                      _topLat = _currentPos!.latitude + 0.025;
                      _bottomLat = _currentPos!.latitude - 0.025;
                      _leftLng = _currentPos!.longitude - 0.035;
                      _rightLng = _currentPos!.longitude + 0.035;
                    });
                    await _saveKalibrasi();
                    if (ctx.mounted) Navigator.pop(ctx);
                    _lokasiSayaDanZoom();
                  },
                  icon: const Icon(Icons.my_location, size: 18),
                  label: const Text(
                    'Pas-kan Posisi Saya Sekarang',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: topCtrl,
                decoration: const InputDecoration(labelText: 'Latitude Atas (Utara)'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: botCtrl,
                decoration: const InputDecoration(labelText: 'Latitude Bawah (Selatan)'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: leftCtrl,
                decoration: const InputDecoration(labelText: 'Longitude Kiri (Barat)'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: rightCtrl,
                decoration: const InputDecoration(labelText: 'Longitude Kanan (Timur)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              setState(() {
                _topLat = double.tryParse(topCtrl.text) ?? _topLat;
                _bottomLat = double.tryParse(botCtrl.text) ?? _bottomLat;
                _leftLng = double.tryParse(leftCtrl.text) ?? _leftLng;
                _rightLng = double.tryParse(rightCtrl.text) ?? _rightLng;
              });
              await _saveKalibrasi();
              if (ctx.mounted) Navigator.pop(ctx);
              _lokasiSayaDanZoom();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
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
              backgroundColor: Color(0xFF1B5E20),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal capture peta: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final aspect = _imgHeight / _imgWidth;
    final canvasW = screenW;
    final canvasH = screenW * aspect;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _pdfFileName ?? 'PETA BLOK PDF (AVENZA)',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            tooltip: 'Kalibrasi Koordinat Peta',
            onPressed: _bukaDialogKalibrasi,
          ),
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: 'Import Peta PDF',
            onPressed: _importPdfMap,
          ),
        ],
      ),
      body: Stack(
        children: [
          RepaintBoundary(
            key: _mapCaptureKey,
            child: Container(
              width: double.infinity,
              height: double.infinity,
              color: const Color(0xFFE8EFE8),
              child: _loadingPdf
                  ? const Center(child: CircularProgressIndicator())
                  : _pdfImageBytes == null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.map_outlined,
                                  size: 72, color: Colors.green.shade800),
                              const SizedBox(height: 12),
                              const Text(
                                'Belum Ada Peta PDF Blok Dipilih',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Ketuk tombol di bawah untuk membuka\nPeta Ancak MSM / BSP (Offline)',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.black54),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: _importPdfMap,
                                icon: const Icon(Icons.upload_file),
                                label: const Text('IMPORT PETA PDF'),
                              ),
                            ],
                          ),
                        )
                      : InteractiveViewer(
                          transformationController: _transformController,
                          minScale: 0.5,
                          maxScale: 12.0,
                          boundaryMargin: const EdgeInsets.all(200),
                          child: Center(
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
                                    painter: _GeoMapOverlayPainter(
                                      trackPoints: _trackPoints,
                                      currentPos: _currentPos,
                                      temuanList: widget.daftarTemuan,
                                      latLngToPixel: (lat, lng) =>
                                          _latLngToPixel(
                                              lat, lng, canvasW, canvasH),
                                    ),
                                  ),
                                ],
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
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.78),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    _isTracking ? Icons.fiber_manual_record : Icons.gps_fixed,
                    color: _isTracking ? Colors.redAccent : Colors.greenAccent,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _currentPos != null
                          ? 'Lat: ${_currentPos!.latitude.toStringAsFixed(6)} | Lng: ${_currentPos!.longitude.toStringAsFixed(6)} | Trek: ${_trackPoints.length} ttk'
                          : 'Mencari sinyal satelit GPS...',
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 88,
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'btn_zoom_in',
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF1B5E20),
                  onPressed: _zoomIn,
                  child: const Icon(Icons.add),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'btn_zoom_out',
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF1B5E20),
                  onPressed: _zoomOut,
                  child: const Icon(Icons.remove),
                ),
                const SizedBox(height: 12),
                FloatingActionButton(
                  heroTag: 'btn_my_loc',
                  backgroundColor: const Color(0xFF1B5E20),
                  foregroundColor: Colors.white,
                  onPressed: _lokasiSayaDanZoom,
                  tooltip: 'Fokus & Zoom ke Lokasi Saya',
                  child: const Icon(Icons.my_location),
                ),
              ],
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 16,
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _toggleTracking,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isTracking
                          ? Colors.red.shade700
                          : const Color(0xFF1B5E20),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: Icon(
                        _isTracking ? Icons.stop_circle : Icons.play_arrow),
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
                    padding: const EdgeInsets.symmetric(
                        vertical: 14, horizontal: 14),
                  ),
                  icon: const Icon(Icons.screenshot),
                  label: const Text('SS MAP'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GeoMapOverlayPainter extends CustomPainter {
  final List<Position> trackPoints;
  final Position? currentPos;
  final List<InspeksiItem> temuanList;
  final Offset Function(double lat, double lng) latLngToPixel;

  _GeoMapOverlayPainter({
    required this.trackPoints,
    required this.currentPos,
    required this.temuanList,
    required this.latLngToPixel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (trackPoints.length > 1) {
      final trackPaint = Paint()
        ..color = Colors.blueAccent
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = Path();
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

    for (final item in temuanList) {
      final double? lat = item.lat;
      final double? lng = item.lng;
      if (lat == null || lng == null || (lat == 0 && lng == 0)) continue;
      final pinOffset = latLngToPixel(lat, lng);

      Color pinColor = Colors.amber.shade700;
      if (item.totalDenda >= 20000) {
        pinColor = Colors.red.shade700;
      } else if (item.totalDenda > 0) {
        pinColor = Colors.orange.shade800;
      }

      canvas.drawCircle(pinOffset, 6.5, Paint()..color = pinColor);
      canvas.drawCircle(
        pinOffset,
        6.5,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
    }

    if (currentPos != null) {
      final myOffset =
          latLngToPixel(currentPos!.latitude, currentPos!.longitude);
      canvas.drawCircle(
          myOffset, 15, Paint()..color = Colors.blue.withOpacity(0.25));
      canvas.drawCircle(myOffset, 5.5, Paint()..color = Colors.blue.shade700);
      canvas.drawCircle(
        myOffset,
        5.5,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 1.8
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GeoMapOverlayPainter oldDelegate) => true;
}
