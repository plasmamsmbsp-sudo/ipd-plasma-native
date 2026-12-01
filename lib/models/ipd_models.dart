import 'dart:convert';
import 'package:flutter/material.dart';

class KriteriaIpd {
  final String kode;
  final String nama;
  final String satuan;
  final int denda;
  final bool isLosses;
  final int colorValue;

  const KriteriaIpd({
    required this.kode,
    required this.nama,
    required this.satuan,
    required this.denda,
    this.isLosses = false,
    this.colorValue = 0xFFD32F2F,
  });

  Color get color => Color(colorValue);

  Map<String, dynamic> toJson() => {
        'kode': kode,
        'nama': nama,
        'satuan': satuan,
        'denda': denda,
        'isLosses': isLosses,
        'colorValue': colorValue,
      };

  factory KriteriaIpd.fromJson(Map<String, dynamic> json) => KriteriaIpd(
        kode: json['kode'] ?? '',
        nama: json['nama'] ?? '',
        satuan: json['satuan'] ?? 'Janjang',
        denda: json['denda'] ?? 0,
        isLosses: json['isLosses'] ?? false,
        colorValue: json['colorValue'] ?? 0xFFD32F2F,
      );
}

const List<KriteriaIpd> kDefaultKriteria = [
  KriteriaIpd(
    kode: 'buah_mentah',
    nama: 'Buah Mentah Dipanen',
    satuan: 'Janjang',
    denda: 10000,
    colorValue: 0xFFD32F2F, // Merah
  ),
  KriteriaIpd(
    kode: 'buah_tinggal_pokok',
    nama: 'Buah Matang Tidak Dipanen',
    satuan: 'Janjang',
    denda: 10000,
    isLosses: true,
    colorValue: 0xFFF57C00, // Oranye
  ),
  KriteriaIpd(
    kode: 'buah_tinggal_piringan',
    nama: 'Buah Tinggal di Piringan/Pasar Pikul',
    satuan: 'Janjang',
    denda: 10000,
    isLosses: true,
    colorValue: 0xFFFF8F00, // Oranye Tua
  ),
  KriteriaIpd(
    kode: 'brondolan',
    nama: 'Berondolan Tidak Dikutip',
    satuan: 'Butir',
    denda: 200,
    isLosses: true,
    colorValue: 0xFFFBC02D, // Kuning Emas
  ),
  KriteriaIpd(
    kode: 'pelepah_tidak_susun',
    nama: 'Pelepah Tidak Dipotong / Susun',
    satuan: 'Pokok',
    denda: 2000,
    colorValue: 0xFF7B1FA2, // Ungu
  ),
  KriteriaIpd(
    kode: 'pelepah_sengkleh',
    nama: 'Pelepah Sengkleh Tidak Diturunkan',
    satuan: 'Pelepah',
    denda: 5000,
    colorValue: 0xFF1976D2, // Biru
  ),
  KriteriaIpd(
    kode: 'over_pruning',
    nama: 'Over Pruning (Songgo Kurang)',
    satuan: 'Pokok',
    denda: 5000,
    colorValue: 0xFF5D4037, // Cokelat
  ),
  KriteriaIpd(
    kode: 'buah_peram',
    nama: 'Buah Mentah Diperam/Disembunyikan',
    satuan: 'Janjang',
    denda: 10000,
    colorValue: 0xFFC2185B, // Merah Tua
  ),
  KriteriaIpd(
    kode: 'tangkai_panjang',
    nama: 'Tangkai Panjang (> 3 cm)',
    satuan: 'Janjang',
    denda: 500,
    colorValue: 0xFF00796B, // Toska
  ),
  KriteriaIpd(
    kode: 'tph_kotor',
    nama: 'TPH Kotor / Tanpa Alas & Nomor',
    satuan: 'TPH',
    denda: 1000,
    colorValue: 0xFF455A64, // Abu Biru
  ),
];
const List<KriteriaIpd> kDaftarKriteria = kDefaultKriteria;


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
  List<KriteriaIpd> daftarKriteria;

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
    List<KriteriaIpd>? daftarKriteria,
  })  : daftarPt = daftarPt ??
            ['PT KENCANA AGRI - PLASMA WANGGARASI', 'PT. STN (PLASMA MSM)'],
        daftarAfdeling = daftarAfdeling ??
            ['AFDELING PLASMA BSP', 'AFDELING PLASMA MSM', 'PLASMA AREA 4'],
        daftarBlok = daftarBlok ?? ['A01', 'A02', 'B01', 'B02', 'C01'],
        daftarPemanen = daftarPemanen ?? ['Pemanen 1', 'Pemanen 2', 'Pemanen 3'],
        daftarMandor = daftarMandor ?? ['Mas Budi', 'Mandor 1'],
        daftarKerani = daftarKerani ?? ['Ebhy', 'Kerani 1'],
        daftarKriteria = daftarKriteria ?? List<KriteriaIpd>.from(kDefaultKriteria);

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
        'daftarKriteria': daftarKriteria.map((k) => k.toJson()).toList(),
      };

  factory MasterDatabase.fromJson(Map<String, dynamic> json) {
    final rawKriteria = json['daftarKriteria'] as List<dynamic>?;
    return MasterDatabase(
      namaPt: json['namaPt'] ?? 'PT KENCANA AGRI - PLASMA WANGGARASI',
      afdeling: json['afdeling'] ?? 'AFDELING PLASMA BSP',
      asisten: json['asisten'] ?? 'Bro Sukri',
      sheetUrl: json['sheetUrl'] ?? '',
      daftarPt: List<String>.from(
          json['daftarPt'] ?? ['PT KENCANA AGRI - PLASMA WANGGARASI']),
      daftarAfdeling: List<String>.from(
          json['daftarAfdeling'] ?? ['AFDELING PLASMA BSP']),
      daftarBlok: List<String>.from(json['daftarBlok'] ?? ['A01']),
      daftarPemanen: List<String>.from(json['daftarPemanen'] ?? ['Pemanen 1']),
      daftarMandor: List<String>.from(json['daftarMandor'] ?? ['Mas Budi']),
      daftarKerani: List<String>.from(json['daftarKerani'] ?? ['Ebhy']),
      daftarKriteria: rawKriteria != null && rawKriteria.isNotEmpty
          ? rawKriteria.map((e) => KriteriaIpd.fromJson(e)).toList()
          : List<KriteriaIpd>.from(kDefaultKriteria),
    );
  }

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

  int hitungTotalDenda(List<KriteriaIpd> kriteriaList) {
    int total = 0;
    for (var k in kriteriaList) {
      total += (temuan[k.kode] ?? 0) * k.denda;
    }
    return total;
  }

  int get totalDenda => hitungTotalDenda(kDefaultKriteria);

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
