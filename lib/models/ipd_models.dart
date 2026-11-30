import 'dart:convert';

class KriteriaIpd {
  final String kode;
  final String nama;
  final String satuan;
  final int denda;
  final bool isLosses;

  const KriteriaIpd({
    required this.kode,
    required this.nama,
    required this.satuan,
    required this.denda,
    this.isLosses = false,
  });
}

const List<KriteriaIpd> kDaftarKriteria = [
  KriteriaIpd(kode: 'brondolan', nama: 'Berondolan Tidak Dikutip', satuan: 'Butir', denda: 200, isLosses: true),
  KriteriaIpd(kode: 'buah_mentah', nama: 'Buah Mentah Dipanen', satuan: 'Janjang', denda: 10000),
  KriteriaIpd(kode: 'buah_tinggal_pokok', nama: 'Buah Matang Tidak Dipanen', satuan: 'Janjang', denda: 10000, isLosses: true),
  KriteriaIpd(kode: 'buah_tinggal_piringan', nama: 'Buah Tinggal di Piringan/Pasar Pikul', satuan: 'Janjang', denda: 10000, isLosses: true),
  KriteriaIpd(kode: 'buah_peram', nama: 'Buah Mentah Diperam/Disembunyikan', satuan: 'Janjang', denda: 10000),
  KriteriaIpd(kode: 'tangkai_panjang', nama: 'Tangkai Panjang (> 3 cm)', satuan: 'Janjang', denda: 500),
  KriteriaIpd(kode: 'pelepah_tidak_susun', nama: 'Pelepah Tidak Dipotong / Susun', satuan: 'Pokok', denda: 2000),
  KriteriaIpd(kode: 'over_pruning', nama: 'Over Pruning (Songgo Kurang)', satuan: 'Pokok', denda: 5000),
  KriteriaIpd(kode: 'pelepah_sengkleh', nama: 'Pelepah Sengkleh Tidak Diturunkan', satuan: 'Pelepah', denda: 5000),
  KriteriaIpd(kode: 'tph_kotor', nama: 'TPH Kotor / Tanpa Alas & Nomor', satuan: 'TPH', denda: 1000),
];

class MasterDatabase {
  String namaPt;
  String afdeling;
  String asisten;
  String sheetUrl;
  List<String> daftarPt;
  List<String> daftarAfdeling;
  List<String> daftarBlok;
  List<String> daftarPemanen;
  List<String> daftarMandor;
  List<String> daftarKerani;

  MasterDatabase({
    this.namaPt = 'PT KENCANA AGRI - PLASMA WANGGARASI',
    this.afdeling = 'AFDELING PLASMA BSP',
    this.asisten = 'Bro Sukri',
    this.sheetUrl = '',
    List<String>? daftarPt,
    List<String>? daftarAfdeling,
    List<String>? daftarBlok,
    List<String>? daftarPemanen,
    List<String>? daftarMandor,
    List<String>? daftarKerani,
  })  : daftarPt = daftarPt ?? ['PT KENCANA AGRI - PLASMA WANGGARASI', 'PT. STN (PLASMA MSM)'],
        daftarAfdeling = daftarAfdeling ?? ['AFDELING PLASMA BSP', 'AFDELING PLASMA MSM', 'PLASMA AREA 4'],
        daftarBlok = daftarBlok ?? ['A01', 'A02', 'B01', 'B02', 'C01'],
        daftarPemanen = daftarPemanen ?? ['Pemanen 1', 'Pemanen 2', 'Pemanen 3'],
        daftarMandor = daftarMandor ?? ['Mas Budi', 'Mandor 1'],
        daftarKerani = daftarKerani ?? ['Ebhy', 'Kerani 1'];

  Map<String, dynamic> toJson() => {
        'namaPt': namaPt,
        'afdeling': afdeling,
        'asisten': asisten,
        'sheetUrl': sheetUrl,
        'daftarPt': daftarPt,
        'daftarAfdeling': daftarAfdeling,
        'daftarBlok': daftarBlok,
        'daftarPemanen': daftarPemanen,
        'daftarMandor': daftarMandor,
        'daftarKerani': daftarKerani,
      };

  factory MasterDatabase.fromJson(Map<String, dynamic> json) => MasterDatabase(
        namaPt: json['namaPt'] ?? 'PT KENCANA AGRI - PLASMA WANGGARASI',
        afdeling: json['afdeling'] ?? 'AFDELING PLASMA BSP',
        asisten: json['asisten'] ?? 'Bro Sukri',
        sheetUrl: json['sheetUrl'] ?? '',
        daftarPt: List<String>.from(json['daftarPt'] ?? ['PT KENCANA AGRI - PLASMA WANGGARASI']),
        daftarAfdeling: List<String>.from(json['daftarAfdeling'] ?? ['AFDELING PLASMA BSP']),
        daftarBlok: List<String>.from(json['daftarBlok'] ?? ['A01']),
        daftarPemanen: List<String>.from(json['daftarPemanen'] ?? ['Pemanen 1']),
        daftarMandor: List<String>.from(json['daftarMandor'] ?? ['Mas Budi']),
        daftarKerani: List<String>.from(json['daftarKerani'] ?? ['Ebhy']),
      );

  String exportString() => base64Encode(utf8.encode(jsonEncode(toJson())));

  static MasterDatabase importString(String raw) {
    final clean = raw.trim().replaceAll('MASTER_IPD:', '').trim();
    final decoded = utf8.decode(base64Decode(clean));
    return MasterDatabase.fromJson(jsonDecode(decoded));
  }
}

class InspeksiItem {
  final String id;
  final String tanggal;
  final String pt;
  final String afdeling;
  final String blok;
  final String pemanen;
  final String mandor;
  final String kerani;
  final int pokokSampel;
  final double bjr;
  final double? lat;
  final double? lng;
  final Map<String, int> temuan;
  final List<String> fotoPaths;

  InspeksiItem({
    required this.id,
    required this.tanggal,
    required this.pt,
    required this.afdeling,
    required this.blok,
    required this.pemanen,
    required this.mandor,
    required this.kerani,
    required this.pokokSampel,
    required this.bjr,
    this.lat,
    this.lng,
    required this.temuan,
    required this.fotoPaths,
  });

  int get totalDenda {
    int total = 0;
    for (var k in kDaftarKriteria) {
      total += (temuan[k.kode] ?? 0) * k.denda;
    }
    return total;
  }

  double get estimasiLossesKg {
    final brondolan = (temuan['brondolan'] ?? 0) * 0.015;
    final janjangTinggal = ((temuan['buah_tinggal_pokok'] ?? 0) +
            (temuan['buah_tinggal_piringan'] ?? 0)) *
        bjr;
    return brondolan + janjangTinggal;
  }

  String get kategoriMutu {
    if (totalDenda == 0 && estimasiLossesKg == 0) return 'SANGAT BAIK';
    if (totalDenda <= 10000) return 'BAIK';
    if (totalDenda <= 30000) return 'PERLU PEMBINAAN';
    return 'KRITIS / SP';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tanggal': tanggal,
        'pt': pt,
        'afdeling': afdeling,
        'blok': blok,
        'pemanen': pemanen,
        'mandor': mandor,
        'kerani': kerani,
        'pokokSampel': pokokSampel,
        'bjr': bjr,
        'lat': lat,
        'lng': lng,
        'temuan': temuan,
        'fotoPaths': fotoPaths,
      };

  factory InspeksiItem.fromJson(Map<String, dynamic> json) => InspeksiItem(
        id: json['id'] ?? '',
        tanggal: json['tanggal'] ?? '',
        pt: json['pt'] ?? 'PT KENCANA AGRI - PLASMA WANGGARASI',
        afdeling: json['afdeling'] ?? 'AFDELING PLASMA BSP',
        blok: json['blok'] ?? '',
        pemanen: json['pemanen'] ?? '',
        mandor: json['mandor'] ?? '',
        kerani: json['kerani'] ?? '',
        pokokSampel: json['pokokSampel'] ?? 10,
        bjr: (json['bjr'] ?? 15.0).toDouble(),
        lat: (json['lat'] as num?)?.toDouble(),
        lng: (json['lng'] as num?)?.toDouble(),
        temuan: Map<String, int>.from(json['temuan'] ?? {}),
        fotoPaths: List<String>.from(json['fotoPaths'] ?? []),
      );
}
