import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/ipd_models.dart';

class _EmbeddedImg {
  final String sheetXmlPath;
  final Uint8List bytes;
  final int col;
  final int row;
  final int widthPx;
  final int heightPx;

  _EmbeddedImg({
    required this.sheetXmlPath,
    required this.bytes,
    required this.col,
    required this.row,
    required this.widthPx,
    required this.heightPx,
  });
}

class ExcelService {
  // Palet Warna Persis Form Referensi + Aksen Kuning-Hijau Kencana Agri
  static final ExcelColor _headerAbuBiru = ExcelColor.fromHexString('#FFD9E1F2');
  static final ExcelColor _hijauTua = ExcelColor.fromHexString('#FF0E4D1B');
  static final ExcelColor _hijauSedang = ExcelColor.fromHexString('#FF1B6B2B');
  static final ExcelColor _hijauMuda = ExcelColor.fromHexString('#FFF2F8F3');
  static final ExcelColor _kuningJumlah = ExcelColor.fromHexString('#FFFFF2CC');
  static final ExcelColor _putih = ExcelColor.fromHexString('#FFFFFFFF');
  static final ExcelColor _hitam = ExcelColor.fromHexString('#FF000000');

  static CellStyle _styleHeaderForm({
    int fontSize = 9,
    bool bold = true,
    HorizontalAlign align = HorizontalAlign.Center,
  }) {
    return CellStyle(
      backgroundColorHex: _headerAbuBiru,
      fontColorHex: _hitam,
      fontSize: fontSize,
      bold: bold,
      horizontalAlign: align,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      bottomBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      leftBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      rightBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
    );
  }

  static CellStyle _styleTarifForm() {
    return CellStyle(
      backgroundColorHex: _putih,
      fontColorHex: _hitam,
      fontSize: 9,
      bold: true,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      bottomBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      leftBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      rightBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
    );
  }

  static CellStyle _styleDataCell({
    HorizontalAlign align = HorizontalAlign.Right,
    bool bold = false,
  }) {
    return CellStyle(
      backgroundColorHex: _putih,
      fontColorHex: _hitam,
      fontSize: 9,
      bold: bold,
      horizontalAlign: align,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      bottomBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      leftBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      rightBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
    );
  }

  static CellStyle _styleTotalKuning({
    HorizontalAlign align = HorizontalAlign.Right,
  }) {
    return CellStyle(
      backgroundColorHex: _kuningJumlah,
      fontColorHex: _hitam,
      fontSize: 9,
      bold: true,
      horizontalAlign: align,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      bottomBorder: Border(borderStyle: BorderStyle.Double, borderColorHex: _hitam),
      leftBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      rightBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
    );
  }

  static CellStyle _styleSubHeaderHijau() {
    return CellStyle(
      backgroundColorHex: _hijauSedang,
      fontColorHex: _putih,
      fontSize: 9,
      bold: true,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      bottomBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      leftBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      rightBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
    );
  }

  // Kompresi foto kualitas sedang (max lebar 560px) agar file Excel ringan & tajam
  static Future<Uint8List> _kompresFotoSedang(Uint8List rawBytes,
      {int targetWidth = 560}) async {
    try {
      final codec = await ui.instantiateImageCodec(
        rawBytes,
        targetWidth: targetWidth,
      );
      final frame = await codec.getNextFrame();
      final byteData =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      if (byteData != null) {
        return byteData.buffer.asUint8List();
      }
    } catch (_) {}
    return rawBytes;
  }

  static int _ambilQtyKriteria(
      InspeksiItem item, String kodeTarget, List aliasNama) {
    if (item.temuan.containsKey(kodeTarget)) {
      return item.temuan[kodeTarget] ?? 0;
    }
    final upperTarget = kodeTarget.toUpperCase();
    for (final entry in item.temuan.entries) {
      final kUpper = entry.key.toUpperCase();
      if (kUpper == upperTarget) return entry.value;
      for (final alias in aliasNama) {
        if (kUpper.contains(alias.toString().toUpperCase())) {
          return entry.value;
        }
      }
    }
    return 0;
  }

  static Future<void> exportDanShareExcel({
    required MasterDatabase master,
    required List<InspeksiItem> items,
    String? mapScreenshotPath,
  }) async {
    final excel = Excel.createExcel();
    const String sheet1Name = 'DENDA PANEN';
    const String sheet2Name = 'FOTO TEMUAN';
    const String sheet3Name = 'PETA TEMUAN';

    final String defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    excel.rename(defaultSheet, sheet1Name);
    final Sheet s1 = excel[sheet1Name];
    final Sheet s2 = excel[sheet2Name];
    final Sheet s3 = excel[sheet3Name];

    final embeddedImages = <_EmbeddedImg>[];

    final String afd =
        items.isNotEmpty ? items.first.afdeling : master.afdeling;
    final String tgl = items.isNotEmpty
        ? items.first.tanggal.split(' ').first
        : DateTime.now().toIso8601String().split('T').first;
    final String mandorKerani = items.isNotEmpty
        ? '${items.first.mandor} / ${items.first.kerani}'
        : '-';

    // ==================== HEADER FORM PERSIS FOTO REFERENSI ====================
    s1.cell(CellIndex.indexByString('B1')).value = TextCellValue('Afdeling :');
    s1.cell(CellIndex.indexByString('B1')).cellStyle =
        CellStyle(bold: true, fontSize: 10);
    s1.cell(CellIndex.indexByString('D1')).value = TextCellValue(afd);
    s1.cell(CellIndex.indexByString('D1')).cellStyle =
        CellStyle(bold: true, fontSize: 10);

    s1.cell(CellIndex.indexByString('B2')).value = TextCellValue('Tanggal :');
    s1.cell(CellIndex.indexByString('B2')).cellStyle =
        CellStyle(bold: true, fontSize: 10);
    s1.cell(CellIndex.indexByString('D2')).value = TextCellValue(tgl);
    s1.cell(CellIndex.indexByString('D2')).cellStyle =
        CellStyle(bold: true, fontSize: 10);

    s1.merge(CellIndex.indexByString('H1'), CellIndex.indexByString('V1'));
    s1.cell(CellIndex.indexByString('H1')).value =
        TextCellValue('DENDA PANEN');
    s1.cell(CellIndex.indexByString('H1')).cellStyle = CellStyle(
      bold: true,
      fontSize: 14,
      horizontalAlign: HorizontalAlign.Center,
    );

    s1.merge(CellIndex.indexByString('H2'), CellIndex.indexByString('V2'));
    s1.cell(CellIndex.indexByString('H2')).value =
        TextCellValue('Mandor/Kerani Panen : $mandorKerani');
    s1.cell(CellIndex.indexByString('H2')).cellStyle = CellStyle(
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
    );

    s1.cell(CellIndex.indexByString('W1')).value =
        TextCellValue('Standart Administrasi Kebun');
    s1.cell(CellIndex.indexByString('W1')).cellStyle =
        CellStyle(fontSize: 9);

    try {
      final ByteData logoData =
          await rootBundle.load('assets/images/logo_kencana.png');
      embeddedImages.add(
        _EmbeddedImg(
          sheetXmlPath: 'xl/worksheets/sheet1.xml',
          bytes: logoData.buffer.asUint8List(),
          col: 0,
          row: 0,
          widthPx: 44,
          heightPx: 34,
        ),
      );
    } catch (_) {}

    // ==================== HEADER TABEL UTAMA (BARIS 4-6) ====================
    // Kolom: A=No. Urut, B=Nama, C=Hasil Bruto (Jjg),
    // D-E=BM, F-G=BTP, H-I=BTC, J-K=BPM, L-M=TP, N-O=SP, P-Q=OP, R-S=PS, T-U=BRDT, V-W=ALT,
    // X=Jumlah (Rp), Y=Blok
    s1.merge(CellIndex.indexByString('A4'), CellIndex.indexByString('A6'));
    s1.cell(CellIndex.indexByString('A4')).value = TextCellValue('No.\nUrut');

    s1.merge(CellIndex.indexByString('B4'), CellIndex.indexByString('B6'));
    s1.cell(CellIndex.indexByString('B4')).value = TextCellValue('Nama');

    s1.merge(CellIndex.indexByString('C4'), CellIndex.indexByString('C6'));
    s1.cell(CellIndex.indexByString('C4')).value =
        TextCellValue('Hasil\nBruto\n(Jjg)');

    s1.merge(CellIndex.indexByString('D4'), CellIndex.indexByString('W4'));
    s1.cell(CellIndex.indexByString('D4')).value = TextCellValue('DENDA');

    s1.merge(CellIndex.indexByString('X4'), CellIndex.indexByString('X6'));
    s1.cell(CellIndex.indexByString('X4')).value =
        TextCellValue('Jumlah\n(Rp)');

    for (int col = 0; col <= 23; col++) {
      for (int row = 3; row <= 5; row++) {
        s1
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
            .cellStyle = _styleHeaderForm();
      }
    }

    final kolomDenda = [
      {'kode': 'BM', 'sat': 'Jjg', 'tarif': 10000, 'col': 3},
      {'kode': 'BTP', 'sat': 'Jjg', 'tarif': 10000, 'col': 5},
      {'kode': 'BTC', 'sat': 'Jjg', 'tarif': 10000, 'col': 7},
      {'kode': 'BPM', 'sat': 'Jjg', 'tarif': 10000, 'col': 9},
      {'kode': 'TP', 'sat': 'Jjg', 'tarif': 500, 'col': 11},
      {'kode': 'SP', 'sat': 'pkk', 'tarif': 2000, 'col': 13},
      {'kode': 'OP', 'sat': 'pkk', 'tarif': 5000, 'col': 15},
      {'kode': 'PS', 'sat': 'Pkk', 'tarif': 5000, 'col': 17},
      {'kode': 'BRDT', 'sat': 'Butir', 'tarif': 200, 'col': 19},
      {'kode': 'ALT', 'sat': 'TPH', 'tarif': 1000, 'col': 21},
    ];

    for (final kd in kolomDenda) {
      final int c = kd['col'] as int;
      final String kode = kd['kode'] as String;
      final String sat = kd['sat'] as String;
      final int tarif = kd['tarif'] as int;

      s1.merge(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4),
        CellIndex.indexByColumnRow(columnIndex: c + 1, rowIndex: 4),
      );
      final cTitle =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4));
      cTitle.value = TextCellValue(kode);
      cTitle.cellStyle = _styleHeaderForm();
      s1
          .cell(CellIndex.indexByColumnRow(columnIndex: c + 1, rowIndex: 4))
          .cellStyle = _styleHeaderForm();

      final cSat =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 5));
      cSat.value = TextCellValue(sat);
      cSat.cellStyle = _styleHeaderForm();

      final cTarif =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: c + 1, rowIndex: 5));
      cTarif.value = IntCellValue(tarif);
      cTarif.cellStyle = _styleTarifForm();
    }
        // ==================== ISI DATA 25 BARIS PEMANEN (BARIS 7 - 31) ====================
    final int totalBarisForm = items.length > 25 ? items.length : 25;
    const int startRow = 6; // Index 0-based -> baris Excel 7

    final aliasMap = {
      'BM': ['MENTAH', 'BUAH MENTAH'],
      'BTP': ['POKOK', 'TINGGAL DI POKOK'],
      'BTC': ['GAWANGAN', 'PIRINGAN', 'TINGGAL DI GAWANGAN'],
      'BPM': ['DIPERAM', 'MENTAH DIPERAM'],
      'TP': ['TANGKAI', 'TANGKAI PANJANG'],
      'SP': ['SUSUNAN', 'PELEPAH'],
      'OP': ['OVER', 'PRUNING', 'OVERPRUN'],
      'PS': ['SENGKLEH', 'PELEPAH SENGKLEH'],
      'BRDT': ['BERONDOL', 'BRONDOLAN'],
      'ALT': ['ALAS', 'TPH', 'ALAS TPH'],
    };

    for (int i = 0; i < totalBarisForm; i++) {
      final int r = startRow + i;
      final int excelRowNum = r + 1;
      final InspeksiItem? item = i < items.length ? items[i] : null;

      final cNo =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r));
      cNo.value = IntCellValue(i + 1);
      cNo.cellStyle = _styleDataCell(align: HorizontalAlign.Center);

      final cNama =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r));
      cNama.value = TextCellValue(item != null ? item.pemanen : '');
      cNama.cellStyle =
          _styleDataCell(align: HorizontalAlign.Left, bold: item != null);

      final cBruto =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r));
      if (item != null && item.pokokSampel > 0) {
        cBruto.value = IntCellValue(item.pokokSampel);
      } else {
        cBruto.value = TextCellValue('');
      }
      cBruto.cellStyle = _styleDataCell();

      for (final kd in kolomDenda) {
        final int c = kd['col'] as int;
        final String kode = kd['kode'] as String;
        final int tarif = kd['tarif'] as int;

        final int qty = item != null
            ? _ambilQtyKriteria(item, kode, aliasMap[kode] ?? [])
            : 0;
        final int rp = qty * tarif;

        final cQty =
            s1.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r));
        if (item != null && qty > 0) {
          cQty.value = IntCellValue(qty);
        } else {
          cQty.value = TextCellValue('');
        }
        cQty.cellStyle = _styleDataCell(align: HorizontalAlign.Center);

        final cRp = s1
            .cell(CellIndex.indexByColumnRow(columnIndex: c + 1, rowIndex: r));
        cRp.value = IntCellValue(rp);
        cRp.cellStyle = _styleDataCell();
      }

      // Kolom X (index 23): Jumlah (Rp) dengan rumus SUM semua kolom Rp
      final cJml =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: 23, rowIndex: r));
      cJml.value = FormulaCellValue(
          '=E$excelRowNum+G$excelRowNum+I$excelRowNum+K$excelRowNum+M$excelRowNum+O$excelRowNum+Q$excelRowNum+S$excelRowNum+U$excelRowNum+W$excelRowNum');
      cJml.cellStyle = _styleDataCell(bold: true);

      // Kolom Y (index 24): Kode Blok persis di sebelah kanan Jumlah (Rp) sesuai foto
      if (item != null && item.blok.isNotEmpty) {
        final cBlok =
            s1.cell(CellIndex.indexByColumnRow(columnIndex: 24, rowIndex: r));
        cBlok.value = TextCellValue('Blok ${item.blok}');
        cBlok.cellStyle =
            CellStyle(fontSize: 9, horizontalAlign: HorizontalAlign.Left);
      }
    }

    // ==================== BARIS JUMLAH (KUNING LEMBUT PERSIS FOTO) ====================
    final int sumRowIdx = startRow + totalBarisForm;
    final int firstDataExcelRow = startRow + 1;
    final int lastDataExcelRow = sumRowIdx;

    s1.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: sumRowIdx),
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: sumRowIdx),
    );
    s1.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: sumRowIdx))
      ..value = TextCellValue('JUMLAH')
      ..cellStyle = _styleTotalKuning(align: HorizontalAlign.Center);
    s1
        .cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: sumRowIdx))
        .cellStyle = _styleTotalKuning(align: HorizontalAlign.Center);

    const colLetters = [
      'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L',
      'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X'
    ];

    for (int col = 2; col <= 23; col++) {
      final letter = colLetters[col];
      final cell = s1.cell(
          CellIndex.indexByColumnRow(columnIndex: col, rowIndex: sumRowIdx));
      cell.value = FormulaCellValue(
          '=SUM($letter$firstDataExcelRow:$letter$lastDataExcelRow)');
      cell.cellStyle = _styleTotalKuning();
    }

    // ==================== RATA-RATA, KETERANGAN & TANDA TANGAN ====================
    final int avgRow = sumRowIdx + 1;
    s1.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: avgRow))
      ..value = TextCellValue(
          'Rata - rata hasil panen per orang = ...... Jjg = ...... Kg')
      ..cellStyle = CellStyle(bold: true, fontSize: 9);

    final int ketStart = sumRowIdx + 2;
    s1.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: ketStart))
      ..value = TextCellValue('Keterangan :')
      ..cellStyle = CellStyle(bold: true, fontSize: 9);

    final daftarKet = [
      ['BM', 'Memotong Buah Mentah'],
      ['BTP', 'Buah Tinggal di Pokok'],
      ['BTC', 'Buah Tinggal di Gawangan / Piringan'],
      ['BPM', 'Buah Mentah Diperam'],
      ['TP', 'Tangkai Panjang > 3 CM'],
      ['SP', 'Susunan Pelepah & Tidak potong 2 pelepah'],
      ['OP', 'Over Pruning'],
      ['PS', 'Pelepah Sengkleh'],
      ['BRDT', 'Berondol Tinggal (Ancak & TPH)'],
      ['ALT', 'Alas TPH'],
    ];

    for (int k = 0; k < daftarKet.length; k++) {
      final int kr = ketStart + 1 + k;
      s1.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: kr))
        ..value = TextCellValue(daftarKet[k][0])
        ..cellStyle = CellStyle(bold: true, fontSize: 8);
      s1.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: kr))
        ..value = TextCellValue(daftarKet[k][1])
        ..cellStyle = CellStyle(fontSize: 8);
    }

    // Kotak Tanda Tangan Kanan Bawah (Disetujui / Diperiksa / Dibuat Oleh)
    final int ttdRow = ketStart + 1;
    final ttdBlocks = [
      {
        'start': 15,
        'end': 17,
        'atas': 'Disetujui Oleh',
        'jabatan': 'Asisten Afdeling'
      },
      {
        'start': 18,
        'end': 20,
        'atas': 'Diperiksa Oleh',
        'jabatan': 'Mandor 1'
      },
      {
        'start': 21,
        'end': 23,
        'atas': 'Dibuat Oleh',
        'jabatan': 'Mandor Panen'
      },
    ];

    for (final tb in ttdBlocks) {
      final int sc = tb['start'] as int;
      final int ec = tb['end'] as int;

      s1.merge(
        CellIndex.indexByColumnRow(columnIndex: sc, rowIndex: ttdRow),
        CellIndex.indexByColumnRow(columnIndex: ec, rowIndex: ttdRow),
      );
      s1.cell(CellIndex.indexByColumnRow(columnIndex: sc, rowIndex: ttdRow))
        ..value = TextCellValue(tb['atas'] as String)
        ..cellStyle = _styleHeaderForm(fontSize: 9);

      s1.merge(
        CellIndex.indexByColumnRow(columnIndex: sc, rowIndex: ttdRow + 1),
        CellIndex.indexByColumnRow(columnIndex: ec, rowIndex: ttdRow + 4),
      );
      for (int rr = ttdRow + 1; rr <= ttdRow + 4; rr++) {
        for (int cc = sc; cc <= ec; cc++) {
          s1
              .cell(CellIndex.indexByColumnRow(columnIndex: cc, rowIndex: rr))
              .cellStyle = _styleDataCell(align: HorizontalAlign.Center);
        }
      }

      s1.merge(
        CellIndex.indexByColumnRow(columnIndex: sc, rowIndex: ttdRow + 5),
        CellIndex.indexByColumnRow(columnIndex: ec, rowIndex: ttdRow + 5),
      );
      s1.cell(CellIndex.indexByColumnRow(columnIndex: sc, rowIndex: ttdRow + 5))
        ..value = TextCellValue(tb['jabatan'] as String)
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Center, bold: true);
    }

    s1.setColumnWidth(0, 6);
    s1.setColumnWidth(1, 20);
    s1.setColumnWidth(2, 8);
    for (int col = 3; col <= 22; col++) {
      s1.setColumnWidth(col, col % 2 == 1 ? 5.5 : 9.5);
    }
    s1.setColumnWidth(23, 12);
    s1.setColumnWidth(24, 12);

    // ==================== SHEET 2: DOKUMENTASI FOTO TEMUAN (KOMPRESI SEDANG) ====================
    s2.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('E1'));
    s2.cell(CellIndex.indexByString('A1'))
      ..value = TextCellValue(
          'DOKUMENTASI FOTO TEMUAN IPD - ${master.namaPt.toUpperCase()} ($afd)')
      ..cellStyle = _styleSubHeaderHijau();

    const headS2 = [
      'No',
      'Pemanen & Blok',
      'Waktu & GPS',
      'Detail Pelanggaran',
      'Foto Dokumentasi (Kualitas Sedang)'
    ];
    for (int c = 0; c < headS2.length; c++) {
      s2.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))
        ..value = TextCellValue(headS2[c])
        ..cellStyle = _styleHeaderForm();
    }

    int fotoRow = 3;
    int fotoNo = 1;
    for (final item in items) {
      final rincian = [];
      item.temuan.forEach((k, v) {
        if (v > 0) rincian.add('$k: $v');
      });
      final String ketTemuan =
          rincian.isEmpty ? 'Ancak Bersih (0 Temuan)' : rincian.join(', ');
      final String gpsStr = item.lat != null && item.lng != null
          ? '${item.tanggal}\nGPS: ${item.lat!.toStringAsFixed(6)}, ${item.lng!.toStringAsFixed(6)}'
          : item.tanggal;

      if (item.fotoPaths.isEmpty) {
        s2.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: fotoRow))
          ..value = IntCellValue(fotoNo++)
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Center);
        s2.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: fotoRow))
          ..value = TextCellValue('${item.pemanen}\nBlok ${item.blok}')
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Left, bold: true);
        s2.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: fotoRow))
          ..value = TextCellValue(gpsStr)
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
        s2.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: fotoRow))
          ..value = TextCellValue(ketTemuan)
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
        s2.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: fotoRow))
          ..value = TextCellValue('(Tidak ada foto dilampirkan)')
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Center);
        fotoRow++;
      } else {
        for (final path in item.fotoPaths) {
          s2.setRowHeight(fotoRow, 125);
          s2.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: fotoRow))
            ..value = IntCellValue(fotoNo++)
            ..cellStyle = _styleDataCell(align: HorizontalAlign.Center);
          s2.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: fotoRow))
            ..value = TextCellValue('${item.pemanen}\nBlok ${item.blok}')
            ..cellStyle =
                _styleDataCell(align: HorizontalAlign.Left, bold: true);
          s2.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: fotoRow))
            ..value = TextCellValue(gpsStr)
            ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
          s2.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: fotoRow))
            ..value = TextCellValue(ketTemuan)
            ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
          s2.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: fotoRow))
              .cellStyle = _styleDataCell(align: HorizontalAlign.Center);

          try {
            final f = File(path);
            if (await f.exists()) {
              final rawImg = await f.readAsBytes();
              final mediumImg = await _kompresFotoSedang(rawImg, targetWidth: 560);
              embeddedImages.add(
                _EmbeddedImg(
                  sheetXmlPath: 'xl/worksheets/sheet2.xml',
                  bytes: mediumImg,
                  col: 4,
                  row: fotoRow,
                  widthPx: 165,
                  heightPx: 150,
                ),
              );
            }
          } catch (_) {}
          fotoRow++;
        }
      }
    }

    s2.setColumnWidth(0, 6);
    s2.setColumnWidth(1, 22);
    s2.setColumnWidth(2, 24);
    s2.setColumnWidth(3, 28);
    s2.setColumnWidth(4, 28);

    // ==================== SHEET 3: PETA TEMUAN & SCREENSHOT ====================
    s3.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('F1'));
    s3.cell(CellIndex.indexByString('A1'))
      ..value = TextCellValue(
          'PETA SEBARAN TEMUAN INSPEKSI PANEN - ${master.namaPt.toUpperCase()} ($afd)')
      ..cellStyle = _styleSubHeaderHijau();

    bool adaGambarPeta = false;
    if (mapScreenshotPath != null && mapScreenshotPath.isNotEmpty) {
      try {
        final mf = File(mapScreenshotPath);
        if (await mf.exists()) {
          final rawMap = await mf.readAsBytes();
          final mediumMap = await _kompresFotoSedang(rawMap, targetWidth: 720);
          embeddedImages.add(
            _EmbeddedImg(
              sheetXmlPath: 'xl/worksheets/sheet3.xml',
              bytes: mediumMap,
              col: 0,
              row: 2,
              widthPx: 540,
              heightPx: 360,
            ),
          );
          adaGambarPeta = true;
        }
      } catch (_) {}
    }

    if (!adaGambarPeta) {
      s3.cell(CellIndex.indexByString('A3'))
        ..value = TextCellValue(
            'Catatan: Tekan tombol SS MAP di tab Peta sebelum Export Excel untuk melampirkan gambar peta.')
        ..cellStyle = CellStyle(italic: true, fontSize: 10);
    }

    const int tabelMapRow = 23;
    const headS3 = [
      'No',
      'Pemanen',
      'Blok',
      'Latitude',
      'Longitude',
      'Temuan Utama'
    ];
    for (int c = 0; c < headS3.length; c++) {
      s3.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: tabelMapRow))
        ..value = TextCellValue(headS3[c])
        ..cellStyle = _styleHeaderForm();
    }

    for (int i = 0; i < items.length; i++) {
      final it = items[i];
      final int r = tabelMapRow + 1 + i;
      final ket = [];
      it.temuan.forEach((k, v) {
        if (v > 0) ket.add('$k($v)');
      });

      s3.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r))
        ..value = IntCellValue(i + 1)
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Center);
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r))
        ..value = TextCellValue(it.pemanen)
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Left, bold: true);
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r))
        ..value = TextCellValue(it.blok)
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Center);
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r))
        ..value = TextCellValue(it.lat?.toStringAsFixed(6) ?? '-')
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Center);
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: r))
        ..value = TextCellValue(it.lng?.toStringAsFixed(6) ?? '-')
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Center);
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: r))
        ..value = TextCellValue(ket.isEmpty ? 'Bersih' : ket.join(', '))
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
    }

    s3.setColumnWidth(0, 6);
    s3.setColumnWidth(1, 22);
    s3.setColumnWidth(2, 10);
    s3.setColumnWidth(3, 15);
    s3.setColumnWidth(4, 15);
    s3.setColumnWidth(5, 28);

    // ==================== ENCODE & INJEKSI GAMBAR KE .XLSX ====================
    final rawBytes = excel.encode();
    if (rawBytes != null) {
      final finalBytes = _injectImagesIntoXlsx(
        Uint8List.fromList(rawBytes),
        embeddedImages,
      );
      final dir = await getApplicationDocumentsDirectory();
      final safeAfd = afd.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final filePath = '${dir.path}/DENDA_PANEN_${safeAfd}_$tgl.xlsx';
      final outFile = File(filePath);
      await outFile.writeAsBytes(finalBytes, flush: true);
      await Share.shareXFiles(
        [XFile(outFile.path)],
        text: 'Rekap Denda Panen, Foto & Peta Temuan IPD ($afd - $tgl)',
      );
    }
  }

  static Uint8List _injectImagesIntoXlsx(
      Uint8List xlsxBytes, List<_EmbeddedImg> images) {
    if (images.isEmpty) return xlsxBytes;
    try {
      final archive = ZipDecoder().decodeBytes(xlsxBytes);
      final newArchive = Archive();

      final grouped = <String, List<_EmbeddedImg>>{};
      for (final img in images) {
        grouped.putIfAbsent(img.sheetXmlPath, () => []).add(img);
      }

      int globalMediaIdx = 1;
      int drawingIdx = 1;
      final sheetToDrawing = <String, int>{};

      for (final entry in grouped.entries) {
        final sheetPath = entry.key;
        final sheetImgs = entry.value;
        final dIdx = drawingIdx++;
        sheetToDrawing[sheetPath] = dIdx;

        final relsBuf = StringBuffer()
          ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
          ..writeln(
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');

        final drawBuf = StringBuffer()
          ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
          ..writeln(
              '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">');

        for (int i = 0; i < sheetImgs.length; i++) {
          final img = sheetImgs[i];
          final mIdx = globalMediaIdx++;
          final rId = 'rId${i + 1}';
          final mediaName = 'image$mIdx.png';

          newArchive.addFile(
              ArchiveFile('xl/media/$mediaName', img.bytes.length, img.bytes));

          relsBuf.writeln(
              '<Relationship Id="$rId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/$mediaName"/>');

          final cx = img.widthPx * 9525;
          final cy = img.heightPx * 9525;

          drawBuf
            ..writeln('<xdr:oneCellAnchor>')
            ..writeln(
                '<xdr:from><xdr:col>${img.col}</xdr:col><xdr:colOff>19050</xdr:colOff><xdr:row>${img.row}</xdr:row><xdr:rowOff>19050</xdr:rowOff></xdr:from>')
            ..writeln('<xdr:ext cx="$cx" cy="$cy"/>')
            ..writeln('<xdr:pic>')
            ..writeln(
                '<xdr:nvPicPr><xdr:cNvPr id="${i + 2}" name="Picture ${i + 1}"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>')
            ..writeln(
                '<xdr:blipFill><a:blip xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" r:embed="$rId"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>')
            ..writeln(
                '<xdr:spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr>')
            ..writeln('</xdr:pic>')
            ..writeln('<xdr:clientData/>')
            ..writeln('</xdr:oneCellAnchor>');
        }

        relsBuf.writeln('</Relationships>');
        drawBuf.writeln('</xdr:wsDr>');

        final relsBytes = utf8.encode(relsBuf.toString());
        final drawBytes = utf8.encode(drawBuf.toString());

        newArchive.addFile(ArchiveFile(
            'xl/drawings/drawing$dIdx.xml', drawBytes.length, drawBytes));
        newArchive.addFile(ArchiveFile(
            'xl/drawings/_rels/drawing$dIdx.xml.rels',
            relsBytes.length,
            relsBytes));
      }

      for (final file in archive.files) {
        if (!file.isFile) continue;
        final name = file.name;
        final data = file.content as List<int>;

        if (name == '[Content_Types].xml') {
          var xml = utf8.decode(data);
          if (!xml.contains('Extension="png"')) {
            xml = xml.replaceFirst('</Types>',
                 '<Default Extension="png" ContentType="image/png"/></Types>');
          }
          for (final dIdx in sheetToDrawing.values) {
            final overrideTag =
                '<Override PartName="/xl/drawings/drawing$dIdx.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>';
            if (!xml.contains('/xl/drawings/drawing$dIdx.xml')) {
              xml = xml.replaceFirst('</Types>', '$overrideTag</Types>');
            }
          }
          final out = utf8.encode(xml);
          newArchive.addFile(ArchiveFile(name, out.length, out));
        } else if (sheetToDrawing.containsKey(name)) {
          final dIdx = sheetToDrawing[name]!;
          var xml = utf8.decode(data);
          if (!xml.contains('xmlns:r=')) {
            xml = xml.replaceFirst('<worksheet ',
                '<worksheet xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" ');
          }
          if (!xml.contains('<drawing ')) {
            xml = xml.replaceFirst(
                '</worksheet>', '<drawing r:id="rIdDrawing1"/></worksheet>');
          }
          final out = utf8.encode(xml);
          newArchive.addFile(ArchiveFile(name, out.length, out));

          final sheetFileName = name.split('/').last;
          final sheetRelPath = 'xl/worksheets/_rels/$sheetFileName.rels';
          final existingRel = archive.findFile(sheetRelPath);
          final relEntry =
              '<Relationship Id="rIdDrawing1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing$dIdx.xml"/>';
          if (existingRel != null) {
            var relXml = utf8.decode(existingRel.content as List<int>);
            if (!relXml.contains('rIdDrawing1')) {
              relXml = relXml.replaceFirst(
                  '</Relationships>', '$relEntry</Relationships>');
            }
            final relOut = utf8.encode(relXml);
            newArchive.addFile(ArchiveFile(sheetRelPath, relOut.length, relOut));
          } else {
            final relXml =
                '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$relEntry</Relationships>';
            final relOut = utf8.encode(relXml);
            newArchive.addFile(ArchiveFile(sheetRelPath, relOut.length, relOut));
          }
        } else if (name.startsWith('xl/worksheets/_rels/') &&
            sheetToDrawing.keys
                .any((s) => name.endsWith('${s.split('/').last}.rels'))) {
          continue;
        } else {
          newArchive.addFile(ArchiveFile(name, data.length, data));
        }
      }

      final encoded = ZipEncoder().encode(newArchive);
      if (encoded != null) return Uint8List.fromList(encoded);
    } catch (_) {}
    return xlsxBytes;
  }
}
