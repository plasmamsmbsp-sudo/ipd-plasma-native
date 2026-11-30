import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../models/ipd_models.dart';
import '../services/storage_service.dart';

class MasterDataScreen extends StatefulWidget {
  final MasterDatabase master;
  final Function(MasterDatabase updated) onSave;

  const MasterDataScreen({super.key, required this.master, required this.onSave});

  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen> {
  late String _selectedPt;
  late String _selectedAfdeling;
  late TextEditingController _kebunCtrl;
  late TextEditingController _asistenCtrl;
  late TextEditingController _gasCtrl;

  late List<String> _listPt;
  late List<String> _listAfdeling;
  late List<String> _listMandor;
  late List<String> _listKerani;
  late List> _listPemanen;

  final TextEditingController _addPtCtrl = TextEditingController();
  final TextEditingController _addAfdCtrl = TextEditingController();
  final TextEditingController _addMandorCtrl = TextEditingController();
  final TextEditingController _addKeraniCtrl = TextEditingController();
  final TextEditingController _addPemanenNamaCtrl = TextEditingController();
  final TextEditingController _addPemanenNikCtrl = TextEditingController();
  final TextEditingController _importCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _listPt = List<String>.from(widget.master.daftarPt);
    if (!_listPt.contains(widget.master.pt)) _listPt.insert(0, widget.master.pt);
    _selectedPt = widget.master.pt;

    _listAfdeling = List<String>.from(widget.master.daftarAfdeling);
    if (!_listAfdeling.contains(widget.master.afdeling)) _listAfdeling.insert(0, widget.master.afdeling);
    _selectedAfdeling = widget.master.afdeling;

    _kebunCtrl = TextEditingController(text: widget.master.kebun);
    _asistenCtrl = TextEditingController(text: widget.master.asisten);
    _gasCtrl = TextEditingController(text: widget.master.gasWebhookUrl);

    _listMandor = List<String>.from(widget.master.daftarMandor);
    _listKerani = List<String>.from(widget.master.daftarKeraniPanen);
    _listPemanen = widget.master.daftarPemanen.map((e) => Map<String, String>.from(e)).toList();
  }

  MasterDatabase _buildCurrentMaster() {
    return MasterDatabase(
      pt: _selectedPt,
      kebun: _kebunCtrl.text.trim(),
      afdeling: _selectedAfdeling,
      asisten: _asistenCtrl.text.trim(),
      gasWebhookUrl: _gasCtrl.text.trim(),
      daftarPt: _listPt,
      daftarAfdeling: _listAfdeling,
      daftarMandor: _listMandor,
      daftarKeraniPanen: _listKerani,
      daftarPemanen: _listPemanen,
      daftarBlok: widget.master.daftarBlok,
    );
  }

  Future<void> _simpanPengaturan() async {
    final updated = _buildCurrentMaster();
    await StorageService.saveMaster(updated);
    widget.onSave(updated);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1B5E20),
          content: Text('Seluruh Master Data & Daftar Tim berhasil disimpan offline!'),
        ),
      );
    }
  }

  void _shareMasterKeWhatsApp() {
    final updated = _buildCurrentMaster();
    Share.share(updated.toShareableText(), subject: 'Master Database IPD PLASMA');
  }

  Future<void> _prosesImporMaster() async {
    final parsed = MasterDatabase.fromShareableText(_importCtrl.text);
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.red,
          content: Text('Format pesan Master Data tidak valid! Salin seluruh pesan dari WA.'),
        ),
      );
      return;
    }
    await StorageService.saveMaster(parsed);
    widget.onSave(parsed);
    setState(() {
      _listPt = List<String>.from(parsed.daftarPt);
      _selectedPt = parsed.pt;
      _listAfdeling = List<String>.from(parsed.daftarAfdeling);
      _selectedAfdeling = parsed.afdeling;
      _kebunCtrl.text = parsed.kebun;
      _asistenCtrl.text = parsed.asisten;
      _gasCtrl.text = parsed.gasWebhookUrl;
      _listMandor = List<String>.from(parsed.daftarMandor);
      _listKerani = List<String>.from(parsed.daftarKeraniPanen);
      _listPemanen = parsed.daftarPemanen.map((e) => Map<String, String>.from(e)).toList();
    });
    _importCtrl.clear();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1B5E20),
          content: Text('Master Database (PT, Afdeling, Mandor, Kerani, Pemanen) berhasil diimpor!'),
        ),
      );
    }
  }

  Widget _buildListSection({
    required String title,
    required String hint,
    required TextEditingController controller,
    required List<String> items,
    required VoidCallback onAdd,
    required Function(int idx) onDelete,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1B5E20))),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      hintText: hint,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white),
                  onPressed: onAdd,
                  child: const Text('Tambah'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: List.generate(items.length, (i) {
                return Chip(
                  label: Text(items[i], style: const TextStyle(fontSize: 12.5)),
                  deleteIcon: const Icon(Icons.close, size: 16, color: Colors.red),
                  onDeleted: () => onDelete(i),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Data PT, Afd & Tim'),
        actions: [
          IconButton(
            tooltip: 'Simpan Semua',
            icon: const Icon(Icons.save),
            onPressed: _simpanPengaturan,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // 1. Identitas Aktif PT & Afdeling
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Identitas Perusahaan & Kebun Aktif',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1B5E20))),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _listPt.contains(_selectedPt) ? _selectedPt : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Pilih PT Aktif', border: OutlineInputBorder()),
                    items: _listPt.map((pt) => DropdownMenuItem(value: pt, child: Text(pt))).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedPt = val);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _listAfdeling.contains(_selectedAfdeling) ? _selectedAfdeling : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Pilih Afdeling Aktif', border: OutlineInputBorder()),
                    items: _listAfdeling.map((afd) => DropdownMenuItem(value: afd, child: Text(afd))).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedAfdeling = val);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _kebunCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Kebun', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _asistenCtrl,
                    decoration: const InputDecoration(labelText: 'Asisten Afdeling', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _gasCtrl,
                    decoration: const InputDecoration(
                      labelText: 'URL Web App Google Sheets',
                      hintText: 'https://script.google.com/macros/s/.../exec',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 2. Daftar PT
          _buildListSection(
            title: 'Daftar Perusahaan (PT)',
            hint: 'Contoh: PT Kencana Agri (PT. STN)',
            controller: _addPtCtrl,
            items: _listPt,
            onAdd: () {
              final text = _addPtCtrl.text.trim();
              if (text.isNotEmpty && !_listPt.contains(text)) {
                setState(() {
                  _listPt.add(text);
                  _selectedPt = text;
                  _addPtCtrl.clear();
                });
              }
            },
            onDelete: (idx) {
              if (_listPt.length > 1) {
                setState(() {
                  _listPt.removeAt(idx);
                  _selectedPt = _listPt.first;
                });
              }
            },
          ),

          // 3. Daftar Afdeling
          _buildListSection(
            title: 'Daftar Afdeling',
            hint: 'Contoh: Afdeling Plasma BSP / MSM',
            controller: _addAfdCtrl,
            items: _listAfdeling,
            onAdd: () {
              final text = _addAfdCtrl.text.trim();
              if (text.isNotEmpty && !_listAfdeling.contains(text)) {
                setState(() {
                  _listAfdeling.add(text);
                  _selectedAfdeling = text;
                  _addAfdCtrl.clear();
                });
              }
            },
            onDelete: (idx) {
              if (_listAfdeling.length > 1) {
                setState(() {
                  _listAfdeling.removeAt(idx);
                  _selectedAfdeling = _listAfdeling.first;
                });
              }
            },
          ),

          // 4. Daftar Mandor Panen
          _buildListSection(
            title: 'Daftar Mandor Panen',
            hint: 'Nama Mandor (misal: Budi, Ramin, Candra)',
            controller: _addMandorCtrl,
            items: _listMandor,
            onAdd: () {
              final text = _addMandorCtrl.text.trim();
              if (text.isNotEmpty && !_listMandor.contains(text)) {
                setState(() {
                  _listMandor.add(text);
                  _addMandorCtrl.clear();
                });
              }
            },
            onDelete: (idx) => setState(() => _listMandor.removeAt(idx)),
          ),

          // 5. Daftar Kerani Panen
          _buildListSection(
            title: 'Daftar Kerani Panen',
            hint: 'Nama Kerani Panen (misal: Ebhy)',
            controller: _addKeraniCtrl,
            items: _listKerani,
            onAdd: () {
              final text = _addKeraniCtrl.text.trim();
              if (text.isNotEmpty && !_listKerani.contains(text)) {
                setState(() {
                  _listKerani.add(text);
                  _addKeraniCtrl.clear();
                });
              }
            },
            onDelete: (idx) => setState(() => _listKerani.removeAt(idx)),
          ),

          // 6. Daftar Pemanen (Nama + NIK)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Daftar Pemanen & NIK',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1B5E20))),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _addPemanenNamaCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Nama Pemanen',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _addPemanenNikCtrl,
                          decoration: const InputDecoration(
                            hintText: 'NIK',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white),
                        onPressed: () {
                          final nama = _addPemanenNamaCtrl.text.trim();
                          final nik = _addPemanenNikCtrl.text.trim();
                          if (nama.isNotEmpty) {
                            setState(() {
                              _listPemanen.add({'nama': nama, 'nik': nik.isEmpty ? '-' : nik});
                              _addPemanenNamaCtrl.clear();
                              _addPemanenNikCtrl.clear();
                            });
                          }
                        },
                        child: const Text('Tambah'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...List.generate(_listPemanen.length, (i) {
                    final p = _listPemanen[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person, color: Color(0xFF1B5E20)),
                      title: Text(p['nama'] ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('NIK: ${p['nik'] ?? '-'}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => setState(() => _listPemanen.removeAt(i)),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

          // Tombol Simpan Master
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B5E20),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _simpanPengaturan,
              icon: const Icon(Icons.save),
              label: const Text('SIMPAN SEMUA MASTER DATA', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 14),

          // Share & Impor Master via WhatsApp
          Card(
            color: const Color(0xFFE8F5E9),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Ekspor & Impor Master Database via WhatsApp',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white),
                      onPressed: _shareMasterKeWhatsApp,
                      icon: const Icon(Icons.share),
                      label: const Text('Share Master Data ke WhatsApp'),
                    ),
                  ),
                  const Divider(height: 22),
                  TextField(
                    controller: _importCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      filled: true,
                      fillColor: Colors.white,
                      labelText: 'Tempel Pesan Master Data dari WhatsApp',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _prosesImporMaster,
                      icon: const Icon(Icons.download),
                      label: const Text('Impor Master Data Sekarang'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
