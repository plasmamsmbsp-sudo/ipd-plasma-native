import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ipd_models.dart';

class StorageService {
  static const String _keyMaster = 'ipd_master_db_v2';
  static const String _keyInspeksi = 'ipd_list_inspeksi_v2';

  static Future<MasterDatabase> loadMaster() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyMaster);
    if (raw == null || raw.isEmpty) return MasterDatabase();
    try {
      return MasterDatabase.fromJson(jsonDecode(raw));
    } catch (_) {
      return MasterDatabase();
    }
  }

  static Future<void> saveMaster(MasterDatabase master) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMaster, jsonEncode(master.toJson()));
  }

  static Future<List<InspeksiItem>> loadInspeksi() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyInspeksi);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => InspeksiItem.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveInspeksi(List<InspeksiItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyInspeksi,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  static Future<void> tambahInspeksi(InspeksiItem baru) async {
    final list = await loadInspeksi();
    list.insert(0, baru);
    await saveInspeksi(list);
  }

  /// Ekspor Master Database untuk dibagikan langsung ke WhatsApp
  static Future<void> shareMasterWhatsApp(MasterDatabase master) async {
    final kode = master.exportString();
    final pesan = '*MASTER DATABASE IPD PLASMA*\n'
        'PT: ${master.namaPt}\n'
        'Afdeling: ${master.afdeling}\n'
        'Asisten: ${master.asisten}\n'
        'Blok (${master.daftarBlok.length}), Pemanen (${master.daftarPemanen.length})\n\n'
        'Salin seluruh pesan ini lalu tempel di menu *Impor Master* aplikasi IPD PLASMA:\n\n'
        'MASTER_IPD:$kode';
    await Share.share(pesan);
  }

  /// Kirim Ringkasan Ranking Losses, Mutu Ancak & Total Denda ke Google Sheets
  static Future<bool> syncRingkasanKeSheets(
    MasterDatabase master,
    List<InspeksiItem> items,
  ) async {
    if (master.sheetUrl.trim().isEmpty || items.isEmpty) return false;

    // Hitung rekap per pemanen untuk ranking losses & mutu ancak
    final Map<String, Map<String, dynamic>> rekapPemanen = {};
    int grandTotalDenda = 0;
    double grandTotalLossesKg = 0;

    for (var item in items) {
      grandTotalDenda += item.totalDenda;
      grandTotalLossesKg += item.estimasiLossesKg;

      rekapPemanen.putIfAbsent(item.pemanen, () => {
            'pemanen': item.pemanen,
            'blok': item.blok,
            'mandor': item.mandor,
            'totalDenda': 0,
            'totalLossesKg': 0.0,
            'jumlahInspeksi': 0,
          });

      rekapPemanen[item.pemanen]!['totalDenda'] += item.totalDenda;
      rekapPemanen[item.pemanen]!['totalLossesKg'] += item.estimasiLossesKg;
      rekapPemanen[item.pemanen]!['jumlahInspeksi'] += 1;
    }

    // Urutkan ranking berdasarkan losses terbesar lalu denda terbesar
    final rankingList = rekapPemanen.values.toList()
      ..sort((a, b) {
        final cmpLoss =
            (b['totalLossesKg'] as double).compareTo(a['totalLossesKg'] as double);
        if (cmpLoss != 0) return cmpLoss;
        return (b['totalDenda'] as int).compareTo(a['totalDenda'] as int);
      });

    for (int i = 0; i < rankingList.length; i++) {
      final denda = rankingList[i]['totalDenda'] as int;
      final loss = rankingList[i]['totalLossesKg'] as double;
      rankingList[i]['ranking'] = i + 1;
      rankingList[i]['mutuAncak'] = (denda == 0 && loss == 0)
          ? 'SANGAT BAIK'
          : (denda <= 10000 ? 'BAIK' : (denda <= 30000 ? 'PEMBINAAN' : 'KRITIS'));
    }

    try {
      final res = await http.post(
        Uri.parse(master.sheetUrl.trim()),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'SYNC_RINGKASAN_IPD',
          'pt': master.namaPt,
          'afdeling': master.afdeling,
          'asisten': master.asisten,
          'grandTotalDenda': grandTotalDenda,
          'grandTotalLossesKg': double.parse(grandTotalLossesKg.toStringAsFixed(2)),
          'rankingPemanen': rankingList,
          'detailInspeksi': items.map((e) => e.toJson()).toList(),
        }),
      );
      return res.statusCode == 200 || res.statusCode == 302;
    } catch (_) {
      return false;
    }
  }
}
