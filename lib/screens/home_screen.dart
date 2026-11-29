import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../models/ipd_models.dart';
import '../services/excel_service.dart';
import '../services/storage_service.dart';
import 'pdf_map_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  MasterDatabase _master = MasterDatabase();
  List<InspeksiItem> _riwayat = [];

  final _blokController = TextEditingController();
  final _pemanenController = TextEditingController();
  final _mandorController = TextEditingController();
  final _pokokSampelController = TextEditingController(text: '10');
  final _bjrController = TextEditingController(text: '15.0');

  // Controller angka langsung untuk berondolan & seluruh parameter
  final Map<String, TextEditingController> _qtyControllers = {};
  final List<File> _fotoTemuan = [];
  Position? _posisiGps;
  bool _loadingGps = false;
  String? _lastMapScreenshotPath;

  @override
  void initState() {
    super.initState();
    for (var item in kDaftarKriteria) {
      _qtyControllers[item.kode] = TextEditingController(text: '0');
    }
    _muatDataOffline();
    _ambilGps();
  }

  @override
  void dispose() {
    _blokController.dispose();
    _pemanenController.dispose();
    _mandorController.dispose();
    _pokokSampelController.dispose();
    _bjrController.dispose();
    for (var c in _qtyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _muatDataOffline() async {
    final m = await StorageService.loadMaster();
    final r = await StorageService.loadInspeksi();
    if (!mounted) return;
    setState(() {
      _master = m;
      _riwayat = r;
      if (_blokController.text.isEmpty && m.daftarBlok.isNotEmpty) {
        _blokController.text = m.daftarBlok.first;
      }
      if (_mandorController.text.isEmpty && m.daftarMandor.isNotEmpty) {
        _mandorController.text = m.daftarMandor.first;
      }
    });
  }

  Future<void> _ambilGps() async {
    setState(() => _loadingGps = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        if (mounted) setState(() => _posisiGps = pos);
      }
    } catch (_) {
      // Tetap jalan offline
    } finally {
      if (mounted) setState(() => _loadingGps = false);
    }
  }

  int _getNilai(String kode) {
    return int.tryParse(_qtyControllers[kode]?.text.trim() ?? '0') ?? 0;
  }

  void _ubahNilai(String kode, int delta) {
    final saatIni = _getNilai(kode);
    final baru = (saatIni + delta) < 0 ? 0 : (saatIni + delta);
    setState(() {
      _qtyControllers[kode]!.text = baru.toString();
    });
  }

  int get _totalDenda {
    int total = 0;
    for (var item in kDaftarKriteria) {
      total += _getNilai(item.kode) * item.denda;
    }
    return total;
  }

  double get _estimasiLossesKg {
    final bjr = double.tryParse(_bjrController.text.replaceAll(',', '.')) ?? 15.0;
    final brondolanKg = _getNilai('brondolan') * 0.015;
    final janjangTinggalKg = (_getNilai('buah_tinggal_pokok') +
            _getNilai('buah_tinggal_piringan')) *
        bjr;
    return brondolanKg + janjangTinggalKg;
  }

  Future<void> _ambilFoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 70,
    );
    if (picked != null) {
      setState(() {
        _fotoTemuan.add(File(picked.path));
      });
    }
  }

  Future<void> _simpanInspeksiOffline() async {
    if (_pemanenController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Isi Nama Pemanen terlebih dahulu!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final Map<String, int> temuanMap = {};
    for (var k in kDaftarKriteria) {
      temuanMap[k.kode] = _getNilai(k.kode);
    }

    final itemBaru = InspeksiItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      tanggal: DateTime.now().toString().substring(0, 16),
      blok: _blokController.text.trim().isEmpty ? '-' : _blokController.text.trim(),
      pemanen: _pemanenController.text.trim(),
      mandor: _mandorController.text.trim().isEmpty ? '-' : _mandorController.text.trim(),
      pokokSampel: int.tryParse(_pokokSampelController.text) ?? 10,
      bjr: double.tryParse(_bjrController.text.replaceAll(',', '.')) ?? 15.0,
      lat: _posisiGps?.latitude ?? 0.0,
      lng: _posisiGps?.longitude ?? 0.0,
      temuan: temuanMap,
      fotoPaths: _fotoTemuan.map((f) => f.path).toList(),
    );

    await StorageService.tambahInspeksi(itemBaru);
    await _muatDataOffline();

    // Reset angka temuan untuk pemanen berikutnya
    setState(() {
      for (var k in kDaftarKriteria) {
        _qtyControllers[k.kode]!.text = '0';
      }
      _fotoTemuan.clear();
      _pemanenController.clear();
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tersimpan Offline! Siap direkap ke Excel / WhatsApp.'),
          backgroundColor: Color(0xFF1B5E20),
        ),
      );
    }
  }

  void _kirimRekapWhatsApp() {
    if (_riwayat.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada data inspeksi tersimpan.')),
      );
      return;
    }

    int grandDenda = 0;
    double grandLosses = 0;
    final buffer = StringBuffer();
    buffer.writeln('*LAPORAN INSPEKSI MUTU PANEN (IPD)*');
    buffer.writeln('*${_master.namaPt}*');
    buffer.writeln('Afdeling : ${_master.afdeling}');
    buffer.writeln('Asisten  : ${_master.asisten}');
    buffer.writeln('Tanggal  : ${DateTime.now().toString().substring(0, 10)}');
    buffer.writeln('------------------------------------');

    for (int i = 0; i < _riwayat.length; i++) {
      final it = _riwayat[i];
      grandDenda += it.totalDenda;
      grandLosses += it.estimasiLossesKg;
      buffer.writeln(
          '${i + 1}. *${it.pemanen}* (Blok ${it.blok})');
      buffer.writeln(
          '   • Denda: Rp ${it.totalDenda} | Losses: ${it.estimasiLossesKg.toStringAsFixed(2)} Kg');
      buffer.writeln('   • Mutu : ${it.kategoriMutu}');
    }

    buffer.writeln('------------------------------------');
    buffer.writeln('*TOTAL KESELURUHAN LOSSES : ${grandLosses.toStringAsFixed(2)} Kg*');
    buffer.writeln('*TOTAL KESELURUHAN DENDA  : Rp $grandDenda*');

    Share.share(buffer.toString());
  }

  void _bukaDialogMasterData() {
    final ptCtrl = TextEditingController(text: _master.namaPt);
    final afdCtrl = TextEditingController(text: _master.afdeling);
    final astCtrl = TextEditingController(text: _master.asisten);
    final sheetCtrl = TextEditingController(text: _master.sheetUrl);
    final blokCtrl = TextEditingController(text: _master.daftarBlok.join(', '));
    final pemanenCtrl = TextEditingController(text: _master.daftarPemanen.join(', '));
    final importCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'PENGATURAN MASTER DATABASE & SHEETS',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Color(0xFF1B5E20)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ptCtrl,
                decoration: const InputDecoration(labelText: 'Nama Perusahaan / Kop'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: afdCtrl,
                decoration: const InputDecoration(labelText: 'Afdeling / Kebun'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: astCtrl,
                decoration: const InputDecoration(labelText: 'Nama Asisten'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: blokCtrl,
                decoration: const InputDecoration(
                    labelText: 'Daftar Blok (Pisahkan dengan koma)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: pemanenCtrl,
                decoration: const InputDecoration(
                    labelText: 'Daftar Pemanen (Pisahkan dengan koma)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: sheetCtrl,
                decoration: const InputDecoration(
                    labelText: 'URL Web App Google Sheets (Opsional)'),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () async {
                  final baru = MasterDatabase(
                    namaPt: ptCtrl.text.trim(),
                    afdeling: afdCtrl.text.trim(),
                    asisten: astCtrl.text.trim(),
                    sheetUrl: sheetCtrl.text.trim(),
                    daftarBlok: blokCtrl.text
                        .split(',')
                        .map((e) => e.trim())
                        .where((e) => e.isNotEmpty)
                        .toList(),
                    daftarPemanen: pemanenCtrl.text
                        .split(',')
                        .map((e) => e.trim())
                        .where((e) => e.isNotEmpty)
                        .toList(),
                  );
                  await StorageService.saveMaster(baru);
                  await _muatDataOffline();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                icon: const Icon(Icons.save),
                label: const Text('SIMPAN MASTER DATABASE'),
              ),
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => StorageService.shareMasterWhatsApp(_master),
                      icon: const Icon(Icons.share, color: Color(0xFF1B5E20)),
                      label: const Text('Ekspor ke WA'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        if (importCtrl.text.trim().isEmpty) return;
                        try {
                          final imported =
                              MasterDatabase.importString(importCtrl.text);
                          await StorageService.saveMaster(imported);
                          await _muatDataOffline();
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (_) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Format kode Master WA tidak valid!')),
                          );
                        }
                      },
                      icon: const Icon(Icons.download, color: Colors.blue),
                      label: const Text('Impor Kode WA'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: importCtrl,
                decoration: const InputDecoration(
                  hintText: 'Tempel teks MASTER_IPD:... dari WhatsApp di sini',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'IPD PLASMA WANGGARASI',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.map),
            tooltip: 'Peta PDF Avenza',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PdfMapScreen(
                    daftarTemuan: _riwayat,
                    onScreenshotCaptured: (path) {
                      setState(() => _lastMapScreenshotPath = path);
                    },
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Master Data & Sheets',
            onPressed: _bukaDialogMasterData,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // KOP LOGO ELEGAN PT KENCANA AGRI (SESUAI FOTO ASLI TANPA DIUBAH)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF1B5E20), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/images/logo_kencana.png',
                      width: 54,
                      height: 54,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.eco,
                        size: 48,
                        color: Color(0xFF1B5E20),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _master.namaPt,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Color(0xFF1B5E20),
                          ),
                        ),
                        Text(
                          '${_master.afdeling} • Asisten: ${_master.asisten}',
                          style: const TextStyle(
                              fontSize: 11, color: Colors.black87),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.gps_fixed,
                              size: 13,
                              color: _posisiGps != null
                                  ? Colors.green.shade700
                                  : Colors.orange,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _loadingGps
                                    ? 'Mencari GPS...'
                                    : _posisiGps != null
                                        ? '${_posisiGps!.latitude.toStringAsFixed(5)}, ${_posisiGps!.longitude.toStringAsFixed(5)}'
                                        : 'Mode Offline Aktif',
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // IDENTITAS ANCAK & PEMANEN
            Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _blokController,
                            decoration: const InputDecoration(labelText: 'Blok'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _pokokSampelController,
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'Pokok Sampel'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _bjrController,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration:
                                const InputDecoration(labelText: 'BJR (Kg)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _pemanenController,
                            decoration:
                                const InputDecoration(labelText: 'Nama Pemanen'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _mandorController,
                            decoration:
                                const InputDecoration(labelText: 'Mandor'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // DAFTAR 10 PARAMETER (INPUT LANGSUNG ANGKA + TOMBOL - & +)
            const Text(
              'INPUT TEMUAN MUTU PANEN',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Color(0xFF1B5E20),
              ),
            ),
            const SizedBox(height: 6),
            ...kDaftarKriteria.map((kriteria) {
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              kriteria.nama,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            Text(
                              'Rp ${kriteria.denda}/${kriteria.satuan}${kriteria.isLosses ? ' • LOSSES' : ''}',
                              style: TextStyle(
                                fontSize: 11,
                                color: kriteria.isLosses
                                    ? Colors.red.shade700
                                    : Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _ubahNilai(kriteria.kode, -1),
                        icon: const Icon(Icons.remove_circle,
                            color: Colors.red, size: 28),
                      ),
                      SizedBox(
                        width: 54,
                        height: 38,
                        child: TextField(
                          controller: _qtyControllers[kriteria.kode],
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 4, vertical: 6),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => _ubahNilai(kriteria.kode, 1),
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 28),
                      ),
                    ],
                  ),
                ),
              );
            }),

            const SizedBox(height: 8),

            // TOMBOL FOTO & PETA PDF
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _ambilFoto,
                    icon: const Icon(Icons.camera_alt),
                    label: Text('Foto (${_fotoTemuan.length})'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PdfMapScreen(
                            daftarTemuan: _riwayat,
                            onScreenshotCaptured: (path) {
                              setState(() => _lastMapScreenshotPath = path);
                            },
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.map),
                    label: const Text('Buka Peta PDF'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // PANEL RINGKASAN DENDA & LOSSES REAL-TIME
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1B5E20),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'ESTIMASI LOSSES:',
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                      Text(
                        '${_estimasiLossesKg.toStringAsFixed(2)} Kg',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'TOTAL DENDA ANCAK:',
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                      Text(
                        'Rp $_totalDenda',
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            ElevatedButton.icon(
              onPressed: _simpanInspeksiOffline,
              icon: const Icon(Icons.save),
              label: const Text(
                'SIMPAN INSPEKSI (OFFLINE)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),

            const Divider(height: 28),

            // MENU REKAPITULASI & EKSPOR (EXCEL 3 SHEET, WA, GOOGLE SHEETS)
            Text(
              'REKAPITULASI TERSIMPAN (${_riwayat.length} ANCAK)',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Color(0xFF1B5E20),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _riwayat.isEmpty
                        ? null
                        : () => ExcelService.exportDanShareExcel(
                              master: _master,
                              items: _riwayat,
                              mapScreenshotPath: _lastMapScreenshotPath,
                            ),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal.shade800),
                    icon: const Icon(Icons.table_chart, size: 18),
                    label: const Text('Excel 3 Sheet',
                        style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed:
                        _riwayat.isEmpty ? null : _kirimRekapWhatsApp,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700),
                    icon: const Icon(Icons.share, size: 18),
                    label:
                        const Text('Rekap WA', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                if (_master.sheetUrl.isEmpty) {
                  _bukaDialogMasterData();
                  return;
                }
                final ok = await StorageService.syncRingkasanKeSheets(
                    _master, _riwayat);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? 'Berhasil sinkronisasi Ranking & Denda ke Google Sheets!'
                          : 'Gagal kirim (Cek koneksi internet atau URL Sheets)'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.cloud_upload),
              label: const Text('Sinkron Ranking & Mutu ke Google Sheets'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
