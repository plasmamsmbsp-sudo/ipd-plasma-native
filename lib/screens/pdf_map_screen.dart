import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';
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

  PdfControllerPinch? _pdfController;
  String? _pdfFileName;
  bool _isTracking = false;
  StreamSubscription<Position>? _gpsSub;
  Position? _currentPos;
  final List<Position> _trackPoints = [];

  @override
  void initState() {
    super.initState();
    _initGps();
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    _pdfController?.dispose();
    _transformController.dispose();
    super.dispose();
  }

  Future<void> _initGps() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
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
      final path = result.files.single.path!;
      _pdfController?.dispose();
      setState(() {
        _pdfFileName = result.files.single.name;
        _pdfController = PdfControllerPinch(
          document: PdfDocument.openFile(path),
        );
      });
    }
  }

  void _toggleTracking() {
    if (_isTracking) {
      _gpsSub?.cancel();
      setState(() => _isTracking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Rekam Trek DIHENTIKAN (${_trackPoints.length} titik terekam)'),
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
          distanceFilter: 3,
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
          content: Text('Rekam Trek AKTIF (Berjalan otomatis)'),
          backgroundColor: Color(0xFF1B5E20),
        ),
      );
    }
  }

  void _zoomIn() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    final nextScale = (currentScale * 1.4).clamp(1.0, 8.0);
    _transformController.value = Matrix4.identity()..scale(nextScale);
  }

  void _zoomOut() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    final nextScale = (currentScale / 1.4).clamp(1.0, 8.0);
    _transformController.value = Matrix4.identity()..scale(nextScale);
  }

  Future<void> _lokasiSayaDanZoom() async {
    await _initGps();
    // Zoom otomatis ke area tengah/lokasi aktif saat tombol Lokasi Saya ditekan
    final size = MediaQuery.of(context).size;
    const double targetScale = 2.6;
    final dx = -size.width * (targetScale - 1) / 2;
    final dy = -size.height * (targetScale - 1) / 3;
    _transformController.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(targetScale);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _currentPos != null
                ? 'Lokasi Saya: ${_currentPos!.latitude.toStringAsFixed(6)}, ${_currentPos!.longitude.toStringAsFixed(6)}'
                : 'Memusatkan ke titik lokasi aktif...',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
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
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _pdfFileName ?? 'PETA BLOK PDF (AVENZA MODE)',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: 'Import Peta PDF',
            onPressed: _importPdfMap,
          ),
          IconButton(
            icon: const Icon(Icons.camera_alt),
            tooltip: 'Simpan SS Map ke Excel',
            onPressed: _captureScreenshotMap,
          ),
        ],
      ),
      body: Stack(
        children: [
          // Area Peta Interaktif + Overlay Trek & Pin Temuan
          RepaintBoundary(
            key: _mapCaptureKey,
            child: Container(
              color: const Color(0xFFE8EFE8),
              child: InteractiveViewer(
                transformationController: _transformController,
                minScale: 0.8,
                maxScale: 10.0,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_pdfController != null)
                      PdfViewPinch(controller: _pdfController!)
                    else
                      Center(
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
                              'Ketuk tombol "Import Peta PDF" di bawah\nuntuk membuka peta kerja kebun secara offline',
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
                      ),

                    // Layer Garis Trek GPS & Titik Lokasi Saat Ini
                    CustomPaint(
                      painter: _AvenzaOverlayPainter(
                        trackPoints: _trackPoints,
                        currentPos: _currentPos,
                        temuanList: widget.daftarTemuan,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bar Info Koordinat & Status Trek di Atas
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.75),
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
                          : 'Menunggu sinyal satelit GPS...',
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Tombol Kontrol Zoom In, Zoom Out & Lokasi Saya di Kanan
          Positioned(
            right: 12,
            bottom: 90,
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
                  tooltip: 'Lokasi Saya & Zoom',
                  child: const Icon(Icons.my_location),
                ),
              ],
            ),
          ),

          // Tombol Trek ON / STOP di Bawah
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
                    icon: Icon(_isTracking ? Icons.stop_circle : Icons.play_arrow),
                    label: Text(
                      _isTracking ? 'STOP REKAM TREK' : 'TREK GPS ON',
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

class _AvenzaOverlayPainter extends CustomPainter {
  final List<Position> trackPoints;
  final Position? currentPos;
  final List<InspeksiItem> temuanList;

  _AvenzaOverlayPainter({
    required this.trackPoints,
    required this.currentPos,
    required this.temuanList,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // 1. Gambar Garis Trek GPS Berjalan
    if (trackPoints.length > 1) {
      final trackPaint = Paint()
        ..color = Colors.blueAccent
        ..strokeWidth = 3.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = Path();
      final base = trackPoints.first;
      for (int i = 0; i < trackPoints.length; i++) {
        final dx = (trackPoints[i].longitude - base.longitude) * 111320 * 1.5;
        final dy = -(trackPoints[i].latitude - base.latitude) * 110540 * 1.5;
        final pt = Offset(center.dx + dx, center.dy + dy);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(path, trackPaint);
    }

    // 2. Gambar Marker Titik Temuan (Merah / Oranye / Kuning)
    if (currentPos != null) {
      for (int i = 0; i < temuanList.length; i++) {
        final item = temuanList[i];
        if (item.lat == 0 && item.lng == 0) continue;

        final dx = (item.lng - currentPos!.longitude) * 111320 * 1.5;
        final dy = -(item.lat - currentPos!.latitude) * 110540 * 1.5;
        final pinOffset = Offset(
          (center.dx + dx).clamp(24.0, size.width - 24.0),
          (center.dy + dy).clamp(60.0, size.height - 90.0),
        );

        Color pinColor = Colors.amber.shade700; // Kuning (Temuan Ringan)
        if (item.totalDenda >= 20000) {
          pinColor = Colors.red.shade700; // Merah (Denda Tinggi)
        } else if (item.totalDenda > 0) {
          pinColor = Colors.orange.shade800; // Oranye (Sedang)
        }

        final pinPaint = Paint()..color = pinColor;
        final borderPaint = Paint()
          ..color = Colors.white
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke;

        canvas.drawCircle(pinOffset, 10, pinPaint);
        canvas.drawCircle(pinOffset, 10, borderPaint);
      }

      // 3. Titik Lokasi Saya (Biru + Lingkaran Radar)
      final radarPaint = Paint()..color = Colors.blue.withOpacity(0.22);
      final dotPaint = Paint()..color = Colors.blue.shade700;
      final whiteRing = Paint()
        ..color = Colors.white
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;

      canvas.drawCircle(center, 22, radarPaint);
      canvas.drawCircle(center, 8, dotPaint);
      canvas.drawCircle(center, 8, whiteRing);
    }
  }

  @override
  bool shouldRepaint(covariant _AvenzaOverlayPainter oldDelegate) => true;
}
