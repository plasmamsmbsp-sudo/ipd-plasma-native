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

class PdfMapView extends StatefulWidget {
  final List<InspeksiItem> daftarTemuan;
  final Function(String screenshotPath)? onScreenshotCaptured;

  const PdfMapView({
    super.key,
    required this.daftarTemuan,
    this.onScreenshotCaptured,
  });

  @override
  State<PdfMapView> createState() => _PdfMapViewState();
}

class _PdfMapViewState extends State<PdfMapView> {
  final GlobalKey _mapCaptureKey = GlobalKey();
  final TransformationController _transformController = TransformationController();

  Uint8List? _pdfImageBytes;
  double _imgWidth = 1000;
  double _imgHeight = 700;
  String? _pdfFileName;
  bool _loadingPdf = false;
  bool _showKalibrasiPanel = false;

  bool _isTracking = false;
  StreamSubscription<Position>? _gpsSub;
  Position? _currentPos;
  final List<Position> _trackPoints = [];

  double _topLat = 0.575000;
  double _bottomLat = 0.515000;
  double _leftLng = 121.665000;
  double _rightLng = 121.755000;

  final _topCtrl = TextEditingController();
  final _botCtrl = TextEditingController();
  final _leftCtrl = TextEditingController();
  final _rightCtrl = TextEditingController();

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
    _topCtrl.dispose();
    _botCtrl.dispose();
    _leftCtrl.dispose();
    _rightCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadKalibrasi() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _topLat = prefs.getDouble('map_top_lat') ?? 0.575000;
      _bottomLat = prefs.getDouble('map_bot_lat') ?? 0.515000;
      _leftLng = prefs.getDouble('map_left_lng') ?? 121.665000;
      _rightLng = prefs.getDouble('map_right_lng') ?? 121.755000;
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
        if (mounted) setState(() => _currentPos = pos);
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
          Future.delayed(const Duration(milliseconds: 250), _lokasiSayaDanZoom);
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
    final normX = ((lng - _leftLng) / (_rightLng - _leftLng)).clamp(0.01, 0.99);
    final normY = ((_topLat - lat) / (_topLat - _bottomLat)).clamp(0.01, 0.99);
    return Offset(normX * canvasW, normY * canvasH);
  }

  void _toggleTracking() {
    if (_isTracking) {
      _gpsSub?.cancel();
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
    }
  }

  void _zoomIn() {
    final current = _transformController.value.clone();
    if (current.getMaxScaleOnAxis() < 12.0) {
      _transformController.value = current..scale(1.35);
    }
  }

  void _zoomOut() {
    final current = _transformController.value.clone();
    if (current.getMaxScaleOnAxis() > 0.5) {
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

    const double zoomScale = 3.2;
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
              backgroundColor: Color(0xFF1B5E20),
            ),
          );
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final aspect = _imgHeight / _imgWidth;
    final canvasW = screenW;
    final canvasH = screenW * aspect;

    return Stack(
      children: [
        // 1. Kanvas Peta PDF + Overlay Trek & Pin Temuan
        RepaintBoundary(
          key: _mapCaptureKey,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            color: const Color(0xFFE6ECE6),
            child: _loadingPdf
                ? const Center(child: CircularProgressIndicator())
                : _pdfImageBytes == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.08),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                                child: const Icon(Icons.map_rounded,
                                    size: 64, color: Color(0xFF1B5E20)),
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'PETA KERJA BLOK (AVENZA MODE)',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Import file PDF Peta Ancak MSM / BSP untuk melihat posisi GPS, merekam trek, & menandai titik temuan',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: Colors.black54, fontSize: 12),
                              ),
                              const SizedBox(height: 18),
                              ElevatedButton.icon(
                                onPressed: _importPdfMap,
                                icon: const Icon(Icons.upload_file),
                                label: const Text('IMPORT FILE PETA PDF'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : InteractiveViewer(
                        transformationController: _transformController,
                        minScale: 0.5,
                        maxScale: 14.0,
                        boundaryMargin: const EdgeInsets.all(240),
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

        // 2. Bar Status Koordinat + Tombol Import PDF & Kalibrasi Terpadu di Atas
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
                  color: Colors.black.withOpacity(0.82),
                  borderRadius: BorderRadius.circular(12),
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
                            _pdfFileName ?? 'Belum ada PDF dipilih',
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
                                ? '${_currentPos!.latitude.toStringAsFixed(6)}, ${_currentPos!.longitude.toStringAsFixed(6)} • Trek: ${_trackPoints.length} ttk'
                                : 'Mencari sinyal satelit GPS...',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.folder_open,
                          color: Colors.white, size: 20),
                      tooltip: 'Ganti / Import PDF',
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
                      tooltip: 'Panel Kalibrasi Peta',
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

              // Panel Kalibrasi Terpadu (Muncul Langsung di Layar Peta Tanpa Pindah Halaman)
              if (_showKalibrasiPanel)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.96),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF1B5E20)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.15),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'KALIBRASI KOORDINAT PETA PDF',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              color: Color(0xFF1B5E20),
                            ),
                          ),
                          if (_currentPos != null)
                            TextButton.icon(
                              onPressed: () async {
                                setState(() {
                                  _topLat = _currentPos!.latitude + 0.025;
                                  _bottomLat = _currentPos!.latitude - 0.025;
                                  _leftLng = _currentPos!.longitude - 0.035;
                                  _rightLng = _currentPos!.longitude + 0.035;
                                  _syncControllers();
                                });
                                await _saveKalibrasi();
                                _lokasiSayaDanZoom();
                              },
                              icon: const Icon(Icons.my_location, size: 14),
                              label: const Text('Pas-kan Titik Saya',
                                  style: TextStyle(fontSize: 11)),
                              style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 26)),
                            ),
                        ],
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

        // 3. Tombol Zoom In (+), Zoom Out (-), & Lokasi Saya (Target)
        Positioned(
          right: 12,
          bottom: 84,
          child: Column(
            children: [
              FloatingActionButton.small(
                heroTag: 'btn_zoom_in_tab',
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1B5E20),
                onPressed: _zoomIn,
                child: const Icon(Icons.add),
              ),
              const SizedBox(height: 6),
              FloatingActionButton.small(
                heroTag: 'btn_zoom_out_tab',
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1B5E20),
                onPressed: _zoomOut,
                child: const Icon(Icons.remove),
              ),
              const SizedBox(height: 10),
              FloatingActionButton(
                heroTag: 'btn_my_loc_tab',
                backgroundColor: const Color(0xFF1B5E20),
                foregroundColor: Colors.white,
                onPressed: _lokasiSayaDanZoom,
                tooltip: 'Zoom ke Lokasi Saya',
                child: const Icon(Icons.my_location),
              ),
            ],
          ),
        ),

        // 4. Tombol Rekam Trek ON/STOP & Screenshot Map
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
                        : const Color(0xFF1B5E20),
                    padding: const EdgeInsets.symmetric(vertical: 13),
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
                  padding:
                      const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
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
