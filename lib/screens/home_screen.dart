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
  int _tabIndex = 0;
  MasterDatabase _master = MasterDatabase();
  List<InspeksiItem> _riwayat = [];

  String _selectedPt = 'PT KENCANA AGRI - PLASMA WANGGARASI';
  String _selectedAfdeling = 'AFDELING PLASMA BSP';
  String _selectedBlok = 'A01';
  String _selectedPemanen = 'Pemanen 1';
  String _selectedMandor = 'Mas Budi';
  String _selectedKerani = 'Ebhy';

  final _pokokSampelController = TextEditingController(text: '10');
  final _bjrController = TextEditingController(text: '15.0');

  final Map<String, TextEditingController> _qtyControllers = {};
  final List<File> _fotoTemuan = [];
  Position? _posisiGps;
  bool _loadingGps = false;
  String? _lastMapScreenshotPath;

  @override
  void initState() {
    super.initState();
    _syncQtyControllers();
    _muatDataOffline();
    _ambilGps();
  }

  void _syncQtyControllers() {
    for (var item in _master.daftarKriteria) {
      _qtyControllers.putIfAbsent(
        item.kode,
        () => TextEditingController(text: '0'),
      );
    }
  }

  @override
  void dispose() {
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
      _syncQtyControllers();
      if (m.daftarPt.isNotEmpty && !m.daftarPt.contains(_selectedPt)) {
        _selectedPt = m.daftarPt.first;
      }
      if (m.daftarAfdeling.isNotEmpty &&
          !m.daftarAfdeling.contains(_selectedAfdeling)) {
        _selectedAfdeling = m.daftarAfdeling.first;
      }
      if (m.daftarBlok.isNotEmpty && !m.daftarBlok.contains(_selectedBlok)) {
        _selectedBlok = m.daftarBlok.first;
      }
      if (m.daftarPemanen.isNotEmpty &&
          !m.daftarPemanen.contains(_selectedPemanen)) {
        _selectedPemanen = m.daftarPemanen.first;
      }
      if (m.daftarMandor.isNotEmpty &&
          !m.daftarMandor.contains(_selectedMandor)) {
        _selectedMandor = m.daftarMandor.first;
      }
      if (m.daftarKerani.isNotEmpty &&
          !m.daftarKerani.contains(_selectedKerani)) {
        _selectedKerani = m.daftarKerani.first;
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
    for (var item in _master.daftarKriteria) {
      total += _getNilai(item.kode) * item.denda;
    }
    return total;
  }

  double get _estimasiLossesKg {
    final bjr =
        double.tryParse(_bjrController.text.replaceAll(',', '.')) ?? 15.0;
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
    await _ambilGps();
    final Map<String, int> temuanMap = {};
    for (var k in _master.daftarKriteria) {
      temuanMap[k.kode] = _getNilai(k.kode);
    }

    final itemBaru = InspeksiItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      tanggal: DateTime.now().toString().substring(0, 16),
      pt: _selectedPt,
      afdeling: _selectedAfdeling,
      blok: _selectedBlok,
      pemanen: _selectedPemanen,
      mandor: _selectedMandor,
      kerani: _selectedKerani,
      pokokSampel: int.tryParse(_pokokSampelController.text) ?? 10,
      bjr: double.tryParse(_bjrController.text.replaceAll(',', '.')) ?? 15.0,
      lat: _posisiGps?.latitude ?? 0.0,
      lng: _posisiGps?.longitude ?? 0.0,
      temuan: temuanMap,
      fotoPaths: _fotoTemuan.map((f) => f.path).toList(),
    );

    await StorageService.tambahInspeksi(itemBaru);
    await _muatDataOffline();

    setState(() {
      for (var k in _master.daftarKriteria) {
        _qtyControllers[k.kode]?.text = '0';
      }
      _fotoTemuan.clear();
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tersimpan & Otomatis Ter-Plot di Peta PDF!'),
          backgroundColor: Color(0xFF0E4D1B),
        ),
      );
    }
  }
    void _kirimRekapWhatsApp() {
    if (_riwayat.isEmpty) return;

    int grandDenda = 0;
    double grandLosses = 0;
    final buffer = StringBuffer();
    buffer.writeln('*LAPORAN INSPEKSI MUTU PANEN (IPD)*');
    buffer.writeln('*$_selectedPt*');
    buffer.writeln('Afdeling : $_selectedAfdeling');
    buffer.writeln('Asisten  : ${_master.asisten}');
    buffer.writeln('Tanggal  : ${DateTime.now().toString().substring(0, 10)}');
    buffer.writeln('------------------------------------');

    for (int i = 0; i < _riwayat.length; i++) {
      final it = _riwayat[i];
      final dendaItem = it.hitungTotalDenda(_master.daftarKriteria);
      grandDenda += dendaItem;
      grandLosses += it.estimasiLossesKg;
      buffer.writeln('${i + 1}. *${it.pemanen}* (Blok ${it.blok})');
      buffer.writeln('   • Mandor: ${it.mandor} | Kerani: ${it.kerani}');
      buffer.writeln(
          '   • Denda: Rp $dendaItem | Losses: ${it.estimasiLossesKg.toStringAsFixed(2)} Kg');
      buffer.writeln('   • Mutu : ${it.kategoriMutu}');
    }

    buffer.writeln('------------------------------------');
    buffer.writeln(
        '*TOTAL KESELURUHAN LOSSES : ${grandLosses.toStringAsFixed(2)} Kg*');
    buffer.writeln('*TOTAL KESELURUHAN DENDA  : Rp $grandDenda*');

    Share.share(buffer.toString());
  }

  Widget _buildDropdownBox({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    final safeItems = items.isEmpty ? [value] : items;
    final safeValue = safeItems.contains(value) ? value : safeItems.first;
    return DropdownButtonFormField<String>(
      value: safeValue,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      items: safeItems
          .map((e) => DropdownMenuItem<String>(
                value: e,
                child: Text(e,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13)),
              ))
          .toList(),
      onChanged: onChanged,
    );
  }

  void _bukaDialogTambahSop() {
    final namaCtrl = TextEditingController();
    final satuanCtrl = TextEditingController(text: 'Janjang');
    final dendaCtrl = TextEditingController(text: '5000');
    bool isLosses = false;
    int selectedColor = 0xFFD32F2F;

    final pilihanWarna = [
      
      {'nama': 'Merah', 'hex': 0xFFD32F2F},
      {'nama': 'Oranye', 'hex': 0xFFF57C00},
      {'nama': 'Kuning', 'hex': 0xFFFBC02D},
      {'nama': 'Ungu', 'hex': 0xFF7B1FA2},
      {'nama': 'Biru', 'hex': 0xFF1976D2},
      {'nama': 'Cokelat', 'hex': 0xFF5D4037},
      {'nama': 'Toska', 'hex': 0xFF00796B},
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text(
            'Tambah Kategori SOP Baru',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: namaCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Nama Kategori SOP'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: satuanCtrl,
                        decoration: const InputDecoration(labelText: 'Satuan'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: dendaCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Denda (Rp)'),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Termasuk Losses Produksi?',
                      style: TextStyle(fontSize: 13)),
                  value: isLosses,
                  onChanged: (v) => setDialogState(() => isLosses = v),
                ),
                const Text('Warna Pin Peta:',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: pilihanWarna.map((w) {
                    final hex = w['hex'] as int;
                    final aktif = selectedColor == hex;
                    return GestureDetector(
                      onTap: () => setDialogState(() => selectedColor = hex),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Color(hex),
                          borderRadius: BorderRadius.circular(8),
                          border: aktif
                              ? Border.all(color: Colors.black, width: 2.5)
                              : null,
                        ),
                        child: Text(
                          w['nama'].toString(),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    );
                  }).toList(),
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
                if (namaCtrl.text.trim().isEmpty) return;
                final kodeBaru =
                    'sop_${DateTime.now().millisecondsSinceEpoch}';
                final baru = KriteriaIpd(
                  kode: kodeBaru,
                  nama: namaCtrl.text.trim(),
                  satuan: satuanCtrl.text.trim().isEmpty
                      ? 'Unit'
                      : satuanCtrl.text.trim(),
                  denda: int.tryParse(dendaCtrl.text.trim()) ?? 0,
                  isLosses: isLosses,
                  colorValue: selectedColor,
                );
                _master.daftarKriteria.add(baru);
                await StorageService.saveMaster(_master);
                await _muatDataOffline();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan SOP'),
            ),
          ],
        ),
      ),
    );
  }
    @override
  Widget build(BuildContext context) {
    final pages = [
      _buildTabInspeksi(),
      PdfMapView(
        daftarTemuan: _riwayat,
        daftarKriteria: _master.daftarKriteria,
        onScreenshotCaptured: (path) {
          setState(() => _lastMapScreenshotPath = path);
        },
      ),
      _buildTabRekapDanMaster(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset(
                'assets/images/logo_kencana.png',
                width: 28,
                height: 28,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const Icon(Icons.eco, color: Colors.amberAccent, size: 24),
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'IPD PLASMA PRO',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: 'Perbarui GPS',
            onPressed: _ambilGps,
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        indicatorColor: const Color(0xFFC8E6C9),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.fact_check_outlined),
            selectedIcon: Icon(Icons.fact_check, color: Color(0xFF0E4D1B)),
            label: 'Inspeksi',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map, color: Color(0xFF0E4D1B)),
            label: 'Peta PDF',
          ),
          NavigationDestination(
            icon: Icon(Icons.analytics_outlined),
            selectedIcon: Icon(Icons.analytics, color: Color(0xFF0E4D1B)),
            label: 'Rekap & Master',
          ),
        ],
      ),
    );
  }

  Widget _buildTabInspeksi() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0B3D14), Color(0xFF1E6B2D)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.14),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFD4AF37), width: 1.5),
                  ),
                  child: Image.asset(
                    'assets/images/logo_kencana.png',
                    width: 48,
                    height: 48,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.eco,
                      size: 44,
                      color: Color(0xFF0E4D1B),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _selectedPt,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '$_selectedAfdeling • Asisten: ${_master.asisten}',
                        style: const TextStyle(
                            fontSize: 11, color: Colors.amberAccent),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.gps_fixed,
                              size: 13, color: Colors.greenAccent),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _loadingGps
                                  ? 'Mencari GPS...'
                                  : _posisiGps != null
                                      ? '${_posisiGps!.latitude.toStringAsFixed(6)}, ${_posisiGps!.longitude.toStringAsFixed(6)}'
                                      : 'Mode Offline Siap',
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.white),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _buildDropdownBox(
                    label: 'Pilih PT / Kebun',
                    value: _selectedPt,
                    items: _master.daftarPt,
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedPt = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: _buildDropdownBox(
                          label: 'Afdeling',
                          value: _selectedAfdeling,
                          items: _master.daftarAfdeling,
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _selectedAfdeling = v);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: _buildDropdownBox(
                          label: 'Blok',
                          value: _selectedBlok,
                          items: _master.daftarBlok,
                          onChanged: (v) {
                            if (v != null) setState(() => _selectedBlok = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildDropdownBox(
                    label: 'Pilih Nama Pemanen',
                    value: _selectedPemanen,
                    items: _master.daftarPemanen,
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedPemanen = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _buildDropdownBox(
                          label: 'Mandor Panen',
                          value: _selectedMandor,
                          items: _master.daftarMandor,
                          onChanged: (v) {
                            if (v != null) setState(() => _selectedMandor = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildDropdownBox(
                          label: 'Kerani Panen',
                          value: _selectedKerani,
                          items: _master.daftarKerani,
                          onChanged: (v) {
                            if (v != null) setState(() => _selectedKerani = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'PARAMETER SOP MUTU & LOSSES',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF0E4D1B),
                ),
              ),
              TextButton.icon(
                onPressed: _bukaDialogTambahSop,
                icon: const Icon(Icons.add_circle_outline, size: 16),
                label: const Text('+ SOP Baru', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          ..._master.daftarKriteria.map((kriteria) {
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 36,
                      decoration: BoxDecoration(
                        color: kriteria.color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                      width: 56,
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
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _ubahNilai(kriteria.kode, 1),
                      icon: const Icon(Icons.add_circle,
                          color: Color(0xFF0E4D1B), size: 28),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _ambilFoto,
                  icon: const Icon(Icons.camera_alt),
                  label: Text('Foto Temuan (${_fotoTemuan.length})'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _tabIndex = 1),
                  icon: const Icon(Icons.map),
                  label: const Text('Lihat Peta PDF'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0E4D1B),
              borderRadius: BorderRadius.circular(14),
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
              'SIMPAN & PLOT OTOMATIS KE PETA',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
    Widget _buildTabRekapDanMaster() {
    int grandDenda = 0;
    double grandLosses = 0;
    for (var it in _riwayat) {
      grandDenda += it.hitungTotalDenda(_master.daftarKriteria);
      grandLosses += it.estimasiLossesKg;
    }

    final ptCtrl = TextEditingController(text: _master.daftarPt.join(', '));
    final afdCtrl =
        TextEditingController(text: _master.daftarAfdeling.join(', '));
    final blokCtrl = TextEditingController(text: _master.daftarBlok.join(', '));
    final pemanenCtrl =
        TextEditingController(text: _master.daftarPemanen.join(', '));
    final mandorCtrl =
        TextEditingController(text: _master.daftarMandor.join(', '));
    final keraniCtrl =
        TextEditingController(text: _master.daftarKerani.join(', '));
    final sheetCtrl = TextEditingController(text: _master.sheetUrl);
    final importCtrl = TextEditingController();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF07290D), Color(0xFF0E4D1B)],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text(
                  'RINGKASAN REKAP (${_riwayat.length} SAMPEL ANCAK)',
                  style: const TextStyle(
                      color: Colors.amberAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 13),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        const Text('TOTAL LOSSES',
                            style:
                                TextStyle(color: Colors.white70, fontSize: 11)),
                        Text('${grandLosses.toStringAsFixed(2)} Kg',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 18)),
                      ],
                    ),
                    Column(
                      children: [
                        const Text('TOTAL DENDA',
                            style:
                                TextStyle(color: Colors.white70, fontSize: 11)),
                        Text('Rp $grandDenda',
                            style: const TextStyle(
                                color: Colors.amberAccent,
                                fontWeight: FontWeight.bold,
                                fontSize: 18)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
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
                  onPressed: _riwayat.isEmpty ? null : _kirimRekapWhatsApp,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700),
                  icon: const Icon(Icons.share, size: 18),
                  label: const Text('Rekap WA', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final ok = await StorageService.syncRingkasanKeSheets(
                  _master, _riwayat);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(ok
                        ? 'Ranking Losses & Mutu Ancak tersinkron ke Google Sheets!'
                        : 'Isi URL Google Sheets di bawah & pastikan internet aktif'),
                  ),
                );
              }
            },
            icon: const Icon(Icons.cloud_upload),
            label: const Text('Sinkron Ranking & Mutu ke Google Sheets'),
          ),
          if (_riwayat.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'DAFTAR HASIL INSPEKSI',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: Color(0xFF0E4D1B)),
                ),
                TextButton.icon(
                  onPressed: () async {
                    await StorageService.saveInspeksi([]);
                    await _muatDataOffline();
                  },
                  icon: const Icon(Icons.delete_outline,
                      size: 16, color: Colors.red),
                  label: const Text('Hapus Semua',
                      style: TextStyle(color: Colors.red, fontSize: 12)),
                ),
              ],
            ),
            ..._riwayat.map((it) => Card(
                  child: ListTile(
                    dense: true,
                    title: Text('${it.pemanen} • Blok ${it.blok}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                        'Denda: Rp ${it.hitungTotalDenda(_master.daftarKriteria)} | Losses: ${it.estimasiLossesKg.toStringAsFixed(2)} Kg • ${it.kategoriMutu}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.redAccent),
                      onPressed: () async {
                        _riwayat.removeWhere((e) => e.id == it.id);
                        await StorageService.saveInspeksi(_riwayat);
                        await _muatDataOffline();
                      },
                    ),
                  ),
                )),
          ],
          const Divider(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'KELOLA KATEGORI SOP & TARIF DENDA',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: Color(0xFF0E4D1B)),
              ),
              ElevatedButton.icon(
                onPressed: _bukaDialogTambahSop,
                style: ElevatedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.add, size: 16),
                label:
                    const Text('Tambah SOP', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ..._master.daftarKriteria.map((k) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    backgroundColor: k.color,
                    radius: 12,
                  ),
                  title: Text(k.nama,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12)),
                  subtitle: Text(
                      'Tarif: Rp ${k.denda}/${k.satuan}${k.isLosses ? ' • Losses' : ''}',
                      style: const TextStyle(fontSize: 11)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline,
                        color: Colors.redAccent, size: 20),
                    onPressed: () async {
                      if (_master.daftarKriteria.length <= 1) return;
                      _master.daftarKriteria
                          .removeWhere((e) => e.kode == k.kode);
                      await StorageService.saveMaster(_master);
                      await _muatDataOffline();
                    },
                  ),
                ),
              )),
          const Divider(height: 28),
          const Text(
            'MASTER PILIHAN DROPDOWN (PISAHKAN DENGAN KOMA)',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: Color(0xFF0E4D1B)),
          ),
          const SizedBox(height: 8),
          TextField(
              controller: ptCtrl,
              decoration: const InputDecoration(labelText: 'Daftar PT')),
          const SizedBox(height: 8),
          TextField(
              controller: afdCtrl,
              decoration: const InputDecoration(labelText: 'Daftar Afdeling')),
          const SizedBox(height: 8),
          TextField(
              controller: blokCtrl,
              decoration: const InputDecoration(labelText: 'Daftar Blok')),
          const SizedBox(height: 8),
          TextField(
              controller: pemanenCtrl,
              decoration:
                  const InputDecoration(labelText: 'Daftar Nama Pemanen')),
          const SizedBox(height: 8),
          TextField(
              controller: mandorCtrl,
              decoration:
                  const InputDecoration(labelText: 'Daftar Mandor Panen')),
          const SizedBox(height: 8),
          TextField(
              controller: keraniCtrl,
              decoration:
                  const InputDecoration(labelText: 'Daftar Kerani Panen')),
          const SizedBox(height: 8),
          TextField(
              controller: sheetCtrl,
              decoration: const InputDecoration(
                  labelText: 'URL Web App Google Sheets')),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: () async {
              List<String> splitClean(String s) => s
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();

              final baru = MasterDatabase(
                namaPt: _selectedPt,
                afdeling: _selectedAfdeling,
                asisten: _master.asisten,
                sheetUrl: sheetCtrl.text.trim(),
                daftarPt: splitClean(ptCtrl.text),
                daftarAfdeling: splitClean(afdCtrl.text),
                daftarBlok: splitClean(blokCtrl.text),
                daftarPemanen: splitClean(pemanenCtrl.text),
                daftarMandor: splitClean(mandorCtrl.text),
                daftarKerani: splitClean(keraniCtrl.text),
                daftarKriteria: _master.daftarKriteria,
              );
              await StorageService.saveMaster(baru);
              await _muatDataOffline();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Master Pilihan Dropdown diperbarui!'),
                    backgroundColor: Color(0xFF0E4D1B),
                  ),
                );
              }
            },
            icon: const Icon(Icons.save),
            label: const Text('SIMPAN MASTER PILIHAN'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => StorageService.shareMasterWhatsApp(_master),
                  icon: const Icon(Icons.share, color: Color(0xFF0E4D1B)),
                  label: const Text('Share Master WA',
                      style: TextStyle(fontSize: 12)),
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
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content:
                                  Text('Master dari WhatsApp berhasil diimpor!')),
                        );
                      }
                    } catch (_) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Kode Master WA tidak valid!')),
                      );
                    }
                  },
                  icon: const Icon(Icons.download, color: Colors.blue),
                  label: const Text('Impor Master WA',
                      style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: importCtrl,
            decoration: const InputDecoration(
              hintText: 'Tempel kode MASTER_IPD:... dari WhatsApp di sini',
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
