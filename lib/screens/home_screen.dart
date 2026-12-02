import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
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
  int _selectedIndex = 0;
  MasterDatabase _master = MasterDatabase.fromJson({});
  List<InspeksiItem> _daftarTemuan = [];
  bool _isLoading = true;
  bool _isSyncing = false;
  String? _lastMapScreenshotPath;

  String _selectedPt = '';
  String _selectedAfdeling = '';
  String _selectedBlok = '';
  String _selectedPemanen = '';
  String _selectedMandor = '';
  String _selectedKerani = '';
  int _pokokSampel = 10;
  double _bjr = 15.0;

  final Map<String, int> _inputTemuan = {};
  final List<String> _fotoPaths = [];
  double? _currentLat;
  double? _currentLng;
  bool _gettingGps = false;

  final ImagePicker _picker = ImagePicker();

  List<KriteriaIpd> get _daftarKriteria => _master.daftarKriteria.isNotEmpty
      ? _master.daftarKriteria
      : kDefaultKriteria;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final loadedMaster = await StorageService.loadMaster();
    final loadedTemuan = await StorageService.loadInspeksi();

    if (!mounted) return;
    setState(() {
      _master = loadedMaster;
      _daftarTemuan = loadedTemuan;

      _selectedPt = _master.daftarPt.isNotEmpty
          ? _master.daftarPt.first
          : _master.namaPt;
      _selectedAfdeling = _master.daftarAfdeling.isNotEmpty
          ? _master.daftarAfdeling.first
          : _master.afdeling;
      _selectedBlok =
          _master.daftarBlok.isNotEmpty ? _master.daftarBlok.first : 'A01';
      _selectedPemanen = _master.daftarPemanen.isNotEmpty
          ? _master.daftarPemanen.first
          : 'Pemanen 1';
      _selectedMandor = _master.daftarMandor.isNotEmpty
          ? _master.daftarMandor.first
          : 'Mas Budi';
      _selectedKerani =
          _master.daftarKerani.isNotEmpty ? _master.daftarKerani.first : 'Ebhy';

      _resetInputForm();
      _isLoading = false;
    });

    _ambilGpsOtomatis();
  }

  void _resetInputForm() {
    _inputTemuan.clear();
    for (final k in _daftarKriteria) {
      _inputTemuan[k.kode] = 0;
    }
    _fotoPaths.clear();
  }

  Future<void> _ambilGpsOtomatis() async {
    setState(() => _gettingGps = true);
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
            _currentLat = pos.latitude;
            _currentLng = pos.longitude;
          });
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _gettingGps = false);
    }
  }

  Future<void> _ambilFotoTemuan() async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 75,
        maxWidth: 1280,
      );
      if (picked != null) {
        final dir = await getApplicationDocumentsDirectory();
        final fileName = 'IPD_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final saved = await File(picked.path).copy('${dir.path}/$fileName');
        setState(() {
          _fotoPaths.add(saved.path);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengambil foto: $e')),
        );
      }
    }
  }

  int _hitungTotalDendaInput() {
    int total = 0;
    for (final k in _daftarKriteria) {
      final qty = _inputTemuan[k.kode] ?? 0;
      total += qty * k.denda;
    }
    return total;
  }

  Future<void> _simpanInspeksi() async {
    if (_selectedPemanen.isEmpty || _selectedBlok.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih Pemanen dan Blok terlebih dahulu!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    await _ambilGpsOtomatis();

    final now = DateTime.now();
    final tglStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final itemBaru = InspeksiItem(
      id: now.millisecondsSinceEpoch.toString(),
      tanggal: tglStr,
      pt: _selectedPt,
      afdeling: _selectedAfdeling,
      blok: _selectedBlok,
      pemanen: _selectedPemanen,
      mandor: _selectedMandor,
      kerani: _selectedKerani,
      pokokSampel: _pokokSampel,
      bjr: _bjr,
      lat: _currentLat,
      lng: _currentLng,
      temuan: Map<String, int>.from(_inputTemuan),
      fotoPaths: List<String>.from(_fotoPaths),
    );

    setState(() {
      _daftarTemuan.insert(0, itemBaru);
      _resetInputForm();
    });

    await StorageService.saveInspeksi(_daftarTemuan);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data Inspeksi & Titik GPS Berhasil Disimpan!'),
          backgroundColor: Color(0xFF0E4D1B),
        ),
      );
    }
  }

  void _kirimLaporanWhatsapp() {
    if (_daftarTemuan.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada data inspeksi untuk dikirim.')),
      );
      return;
    }

    final String tglLaporan = _daftarTemuan.first.tanggal.split(' ').first;
    final String afdLaporan = _daftarTemuan.first.afdeling;
    final StringBuffer sb = StringBuffer();

    sb.writeln('*LAPORAN INSPEKSI PANEN DETAIL (IPD)*');
    sb.writeln('*PT KENCANA AGRI - PLASMA WANGGARASI*');
    sb.writeln('Afdeling : $afdLaporan');
    sb.writeln('Tanggal : $tglLaporan');
    sb.writeln('====================================');

    int totalDendaKeseluruhan = 0;
    double totalLossesKeseluruhan = 0;

    for (int i = 0; i < _daftarTemuan.length; i++) {
      final item = _daftarTemuan[i];
      final int dendaItem = item.hitungTotalDenda(_daftarKriteria);
      final double lossesItem = item.estimasiLossesKg;
      totalDendaKeseluruhan += dendaItem;
      totalLossesKeseluruhan += lossesItem;

      sb.writeln('');
      sb.writeln('*${i + 1}. Pemanen : ${item.pemanen}*');
      sb.writeln('   Blok : ${item.blok}');
      sb.writeln('   Tanggal : ${item.tanggal}');
      sb.writeln('   Mandor/Kerani : ${item.mandor} / ${item.kerani}');
      sb.writeln('   *Detail Temuan :*');

      bool adaTemuan = false;
      for (final k in _daftarKriteria) {
        final int qty = item.temuan[k.kode] ?? 0;
        if (qty > 0) {
          adaTemuan = true;
          final int subDenda = qty * k.denda;
          sb.writeln('   - ${k.nama} : $qty ${k.satuan} (Rp $subDenda)');
        }
      }

      if (!adaTemuan) {
        sb.writeln('   - Ancak Bersih (0 Temuan)');
      }

      sb.writeln('   Losses : ${lossesItem.toStringAsFixed(2)} Kg');
      sb.writeln('   Total Denda : Rp $dendaItem');
      sb.writeln('------------------------------------');
    }

    sb.writeln('');
    sb.writeln('*REKAPITULASI TOTAL*');
    sb.writeln('Total Sampel Pemanen : ${_daftarTemuan.length} Orang');
    sb.writeln(
        'Total Losses : ${totalLossesKeseluruhan.toStringAsFixed(2)} Kg');
    sb.writeln('Total Denda Panen : Rp $totalDendaKeseluruhan');

    Share.share(sb.toString());
  }

  Future<void> _sinkronGoogleSheets() async {
    if (_daftarTemuan.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada data inspeksi.')),
      );
      return;
    }

    setState(() => _isSyncing = true);
    try {
      final ok = await SheetsService.syncToSheets(
        master: _master,
        items: _daftarTemuan,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ok
                ? 'Sinkronisasi ke Google Sheets Berhasil!'
                : 'Gagal sinkron. Cek URL Web App di Master Data.'),
            backgroundColor: ok ? const Color(0xFF0E4D1B) : Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _hapusSemuaData() async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Semua Data?'),
        content: const Text(
            'Seluruh riwayat inspeksi hari ini akan dihapus dari perangkat.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (konfirmasi == true) {
      setState(() => _daftarTemuan.clear());
      await StorageService.saveInspeksi(_daftarTemuan);
    }
  }

  Future<void> _bukaMasterData() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MasterDataScreen(
          master: _master,
          onSaved: (updatedMaster) async {
            setState(() {
              _master = updatedMaster;
              _selectedPt = _master.daftarPt.isNotEmpty
                  ? _master.daftarPt.first
                  : _master.namaPt;
              _selectedAfdeling = _master.daftarAfdeling.isNotEmpty
                  ? _master.daftarAfdeling.first
                  : _master.afdeling;
              _selectedBlok = _master.daftarBlok.isNotEmpty
                  ? _master.daftarBlok.first
                  : '';
              _selectedPemanen = _master.daftarPemanen.isNotEmpty
                  ? _master.daftarPemanen.first
                  : '';
              _selectedMandor = _master.daftarMandor.isNotEmpty
                  ? _master.daftarMandor.first
                  : '';
              _selectedKerani = _master.daftarKerani.isNotEmpty
                  ? _master.daftarKerani.first
                  : '';
              _resetInputForm();
            });
            await StorageService.saveMaster(updatedMaster);
          },
        ),
      ),
    );
  }
    @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E4D1B),
        foregroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Image.asset(
                'assets/images/logo_kencana.png',
                width: 24,
                height: 24,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.eco,
                  color: Color(0xFF0E4D1B),
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'IPD PLASMA PRO',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              _gettingGps ? Icons.gps_not_fixed : Icons.gps_fixed,
              color: _currentLat != null ? Colors.greenAccent : Colors.white,
            ),
            tooltip: 'Perbarui GPS',
            onPressed: _ambilGpsOtomatis,
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _buildTabInspeksi(),
          PdfMapView(
            daftarTemuan: _daftarTemuan,
            daftarKriteria: _daftarKriteria,
            onScreenshotCaptured: (path) {
              setState(() => _lastMapScreenshotPath = path);
            },
          ),
          _buildTabRekapDanMaster(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Inspeksi',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Peta PDF',
          ),
          NavigationDestination(
            icon: Icon(Icons.analytics_outlined),
            selectedIcon: Icon(Icons.analytics),
            label: 'Rekap & Master',
          ),
        ],
      ),
    );
  }

  Widget _buildTabInspeksi() {
    final totalDendaSekarang = _hitungTotalDendaInput();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_city,
                        color: Color(0xFF0E4D1B), size: 18),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'IDENTITAS SAMPEL PANEN',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Color(0xFF0E4D1B)),
                      ),
                    ),
                    Text(
                      _currentLat != null
                          ? '${_currentLat!.toStringAsFixed(5)}, ${_currentLng!.toStringAsFixed(5)}'
                          : 'GPS...',
                      style:
                          const TextStyle(fontSize: 10, color: Colors.black54),
                    ),
                  ],
                ),
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: _buildDropdownField(
                        label: 'PT',
                        value: _selectedPt,
                        items: _master.daftarPt,
                        onChanged: (v) => setState(() => _selectedPt = v ?? ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildDropdownField(
                        label: 'Afdeling',
                        value: _selectedAfdeling,
                        items: _master.daftarAfdeling,
                        onChanged: (v) =>
                            setState(() => _selectedAfdeling = v ?? ''),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildDropdownField(
                        label: 'Blok',
                        value: _selectedBlok,
                        items: _master.daftarBlok,
                        onChanged: (v) =>
                            setState(() => _selectedBlok = v ?? ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildDropdownField(
                        label: 'Pemanen',
                        value: _selectedPemanen,
                        items: _master.daftarPemanen,
                        onChanged: (v) =>
                            setState(() => _selectedPemanen = v ?? ''),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildDropdownField(
                        label: 'Mandor Panen',
                        value: _selectedMandor,
                        items: _master.daftarMandor,
                        onChanged: (v) =>
                            setState(() => _selectedMandor = v ?? ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildDropdownField(
                        label: 'Kerani Panen',
                        value: _selectedKerani,
                        items: _master.daftarKerani,
                        onChanged: (v) =>
                            setState(() => _selectedKerani = v ?? ''),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: _pokokSampel.toString(),
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Pokok Sampel',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onChanged: (v) =>
                            _pokokSampel = int.tryParse(v) ?? _pokokSampel,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        initialValue: _bjr.toString(),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: 'BJR (Kg)',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onChanged: (v) => _bjr =
                            double.tryParse(v.replaceAll(',', '.')) ?? _bjr,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'PARAMETER TEMUAN & DENDA SOP',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Color(0xFF0E4D1B)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Text(
                        'Rp $totalDendaSekarang',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: Colors.red.shade900),
                      ),
                    ),
                  ],
                ),
                const Divider(),
                ..._daftarKriteria.map((k) {
                  final int qty = _inputTemuan[k.kode] ?? 0;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 36,
                          decoration: BoxDecoration(
                            color: k.color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                k.nama,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                              Text(
                                'Denda: Rp ${k.denda} / ${k.satuan}',
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.black54),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline,
                              color: Colors.red),
                          onPressed: qty > 0
                              ? () =>
                                  setState(() => _inputTemuan[k.kode] = qty - 1)
                              : null,
                        ),
                        SizedBox(
                          width: 36,
                          child: Text(
                            '$qty',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle_outline,
                              color: Color(0xFF0E4D1B)),
                          onPressed: () =>
                              setState(() => _inputTemuan[k.kode] = qty + 1),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'DOKUMENTASI FOTO (${_fotoPaths.length})',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: Color(0xFF0E4D1B)),
                    ),
                    OutlinedButton.icon(
                      onPressed: _ambilFotoTemuan,
                      icon: const Icon(Icons.camera_alt, size: 18),
                      label: const Text('Ambil Foto'),
                    ),
                  ],
                ),
                if (_fotoPaths.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 80,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _fotoPaths.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (ctx, idx) => Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(_fotoPaths[idx]),
                              width: 80,
                              height: 80,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            right: 0,
                            top: 0,
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _fotoPaths.removeAt(idx)),
                              child: Container(
                                color: Colors.black54,
                                child: const Icon(Icons.close,
                                    color: Colors.white, size: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: _simpanInspeksi,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0E4D1B),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.save),
          label: const Text(
            'SIMPAN INSPEKSI & KUNCI GPS',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
    Widget _buildDropdownField({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    final safeItems = items.toSet().toList();
    if (value.isNotEmpty && !safeItems.contains(value)) {
      safeItems.insert(0, value);
    }

    return DropdownButtonFormField<String>(
      value: safeItems.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      items: safeItems
          .map((e) => DropdownMenuItem<String>(
                value: e,
                child: Text(e,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12)),
              ))
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildTabRekapDanMaster() {
    int grandTotalDenda = 0;
    double grandTotalLosses = 0;
    for (final it in _daftarTemuan) {
      grandTotalDenda += it.hitungTotalDenda(_daftarKriteria);
      grandTotalLosses += it.estimasiLossesKg;
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: const Color(0xFF0E4D1B),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'RINGKASAN REKAPITULASI IPD',
                  style: TextStyle(
                      color: Colors.amberAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 13),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _statBox('Total Sampel', '${_daftarTemuan.length} Pmn'),
                    _statBox('Total Losses',
                        '${grandTotalLosses.toStringAsFixed(1)} Kg'),
                    _statBox('Total Denda', 'Rp $grandTotalDenda'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => ExcelService.exportDanShareExcel(
                  master: _master,
                  items: _daftarTemuan,
                  mapScreenshotPath: _lastMapScreenshotPath,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade800,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.table_view),
                label: const Text('Export Excel (.xlsx)',
                    style: TextStyle(fontSize: 12)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _kirimLaporanWhatsapp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF128C7E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.share),
                label: const Text('Kirim WhatsApp',
                    style: TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _isSyncing ? null : _sinkronGoogleSheets,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade800,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.cloud_upload),
                label: Text(
                  _isSyncing ? 'Menyinkronkan...' : 'Sinkron Google Sheets',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: _bukaMasterData,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.amber.shade800,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              ),
              icon: const Icon(Icons.settings),
              label: const Text('Master', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'RIWAYAT INSPEKSI HARI INI',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF0E4D1B)),
            ),
            if (_daftarTemuan.isNotEmpty)
              TextButton.icon(
                onPressed: _hapusSemuaData,
                icon: const Icon(Icons.delete_outline,
                    color: Colors.red, size: 18),
                label: const Text('Hapus Semua',
                    style: TextStyle(color: Colors.red, fontSize: 12)),
              ),
          ],
        ),
        if (_daftarTemuan.isNotEmpty)
          ..._daftarTemuan.map((item) {
            final denda = item.hitungTotalDenda(_daftarKriteria);
            final losses = item.estimasiLossesKg;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  '${item.pemanen} • Blok ${item.blok}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13),
                ),
                subtitle: Text(
                  '${item.tanggal} | Losses: ${losses.toStringAsFixed(2)} Kg',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Text(
                  'Rp $denda',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFB71C1C),
                      fontSize: 12),
                ),
              ),
            );
          })
        else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                'Belum ada data inspeksi tersimpan.',
                style: TextStyle(color: Colors.black54),
              ),
            ),
          ),
      ],
    );
  }

  Widget _statBox(String label, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 11)),
        const SizedBox(height: 2),
        Text(val,
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14)),
      ],
    );
  }
}

class SheetsService {
  static Future<bool> syncToSheets({
    required MasterDatabase master,
    required List<InspeksiItem> items,
  }) async {
    final urlStr = master.sheetUrl.trim();
    if (urlStr.isEmpty || !urlStr.startsWith('http')) return false;

    try {
      final payload = {
        'pt': master.namaPt,
        'afdeling': master.afdeling,
        'asisten': master.asisten,
        'items': items.map((e) => e.toJson()).toList(),
      };

      final client = HttpClient();
      final req = await client.postUrl(Uri.parse(urlStr));
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.write(jsonEncode(payload));
      final res = await req.close();
      await res.drain();
      client.close();
      return res.statusCode >= 200 && res.statusCode < 400;
    } catch (_) {
      return false;
    }
  }
}

class MasterDataScreen extends StatefulWidget {
  final MasterDatabase master;
  final Future<void> Function(MasterDatabase updatedMaster) onSaved;

  const MasterDataScreen({
    super.key,
    required this.master,
    required this.onSaved,
  });

  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen> {
  late TextEditingController _ptCtrl;
  late TextEditingController _afdCtrl;
  late TextEditingController _asistenCtrl;
  late TextEditingController _urlCtrl;
  late TextEditingController _blokCtrl;
  late TextEditingController _pemanenCtrl;
  late TextEditingController _mandorCtrl;
  late TextEditingController _keraniCtrl;
  final TextEditingController _importCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final m = widget.master;
    _ptCtrl = TextEditingController(text: m.namaPt);
    _afdCtrl = TextEditingController(text: m.afdeling);
    _asistenCtrl = TextEditingController(text: m.asisten);
    _urlCtrl = TextEditingController(text: m.sheetUrl);
    _blokCtrl = TextEditingController(text: m.daftarBlok.join(', '));
    _pemanenCtrl = TextEditingController(text: m.daftarPemanen.join(', '));
    _mandorCtrl = TextEditingController(text: m.daftarMandor.join(', '));
    _keraniCtrl = TextEditingController(text: m.daftarKerani.join(', '));
  }

  @override
  void dispose() {
    _ptCtrl.dispose();
    _afdCtrl.dispose();
    _asistenCtrl.dispose();
    _urlCtrl.dispose();
    _blokCtrl.dispose();
    _pemanenCtrl.dispose();
    _mandorCtrl.dispose();
    _keraniCtrl.dispose();
    _importCtrl.dispose();
    super.dispose();
  }

  List<String> _splitList(String raw, String fallback) {
    final list = raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return list.isNotEmpty ? list : [fallback];
  }

  MasterDatabase _buildUpdatedMaster() {
    final pt = _ptCtrl.text.trim().isNotEmpty
        ? _ptCtrl.text.trim()
        : widget.master.namaPt;
    final afd = _afdCtrl.text.trim().isNotEmpty
        ? _afdCtrl.text.trim()
        : widget.master.afdeling;
    return MasterDatabase(
      namaPt: pt,
      afdeling: afd,
      asisten: _asistenCtrl.text.trim(),
      sheetUrl: _urlCtrl.text.trim(),
      daftarPt: [pt],
      daftarAfdeling: [afd],
      daftarBlok: _splitList(_blokCtrl.text, 'A01'),
      daftarPemanen: _splitList(_pemanenCtrl.text, 'Pemanen 1'),
      daftarMandor: _splitList(_mandorCtrl.text, 'Mas Budi'),
      daftarKerani: _splitList(_keraniCtrl.text, 'Ebhy'),
      daftarKriteria: widget.master.daftarKriteria,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E4D1B),
        foregroundColor: Colors.white,
        title: const Text('Master Data & Web App',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            controller: _ptCtrl,
            decoration: const InputDecoration(
                labelText: 'Nama PT / Estate', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _afdCtrl,
            decoration: const InputDecoration(
                labelText: 'Afdeling', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _asistenCtrl,
            decoration: const InputDecoration(
                labelText: 'Nama Asisten', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _urlCtrl,
            decoration: const InputDecoration(
                labelText: 'URL Web App Google Sheets (/exec)',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _blokCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'Daftar Blok (pisahkan dengan koma)',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pemanenCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
                labelText: 'Daftar Nama Pemanen (pisahkan dengan koma)',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _mandorCtrl,
            decoration: const InputDecoration(
                labelText: 'Daftar Mandor (pisahkan dengan koma)',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _keraniCtrl,
            decoration: const InputDecoration(
                labelText: 'Daftar Kerani (pisahkan dengan koma)',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () async {
              final updated = _buildUpdatedMaster();
              await widget.onSaved(updated);
              if (mounted) Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0E4D1B),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.save),
            label: const Text('SIMPAN MASTER PILIHAN',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              final code = 'MASTER_IPD:${_buildUpdatedMaster().exportString()}';
              Share.share(code);
            },
            icon: const Icon(Icons.share),
            label: const Text('Bagikan Master Database ke WhatsApp'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _importCtrl,
            decoration: const InputDecoration(
                labelText: 'Tempel Kode MASTER_IPD:... untuk Impor',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: () async {
              try {
                final imported = MasterDatabase.importString(_importCtrl.text);
                await widget.onSaved(imported);
                if (mounted) Navigator.pop(context);
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Kode MASTER_IPD tidak valid!'),
                        backgroundColor: Colors.red),
                  );
                }
              }
            },
            icon: const Icon(Icons.download),
            label: const Text('IMPOR MASTER DARI TEKS'),
          ),
        ],
      ),
    );
  }
}
