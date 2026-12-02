import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/ipd_models.dart';

class ExcelService {
  // Palet Warna Tema Kuning-Hijau (Dominasi Hijau Kencana Agri)
  static final ExcelColor _hijauTua = ExcelColor.fromHexString('#FF0E4D1B');
  static final ExcelColor _hijauSedang = ExcelColor.fromHexString('#FF1B6B2B');
  static final ExcelColor _hijauMuda = ExcelColor.fromHexString('#FFE8F5E9');
  static final ExcelColor _kuningEmas = ExcelColor.fromHexString('#FFFFD54F');
  static final ExcelColor _kuningLembut = ExcelColor.fromHexString('#FFFFF9C4');
  static final ExcelColor _putih = ExcelColor.fromHexString('#FFFFFFFF');
  static final ExcelColor _hitam = ExcelColor.fromHexString('#FF000000');

  static CellStyle _styleHeaderHijau({
    int fontSize = 10,
    bool bold = true,
    HorizontalAlign align = HorizontalAlign.Center,
  }) {
    return CellStyle(
      backgroundColorHex: _hijauTua,
      fontColorHex: _putih,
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

  static CellStyle _styleSubHeaderHijau() {
    return CellStyle(
      backgroundColorHex: _hijauSedang,
      fontColorHex: _kuningEmas,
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

  static CellStyle _styleTarifKuning() {
    return CellStyle(
      backgroundColorHex: _kuningLembut,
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
    bool zebra = false,
    HorizontalAlign align = HorizontalAlign.Right,
    bool bold = false,
  }) {
    return CellStyle(
      backgroundColorHex: zebra ? _hijauMuda : _putih,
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

  static CellStyle _styleTotalKuningHijau({
    HorizontalAlign align = HorizontalAlign.Right,
  }) {
    return CellStyle(
      backgroundColorHex: _kuningEmas,
      fontColorHex: _hijauTua,
      fontSize: 10,
      bold: true,
      horizontalAlign: align,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Medium, borderColorHex: _hitam),
      bottomBorder:
          Border(borderStyle: BorderStyle.Double, borderColorHex: _hitam),
      leftBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      rightBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
    );
  }

  static int _ambilQtyKriteria(
      InspeksiItem item, String kodeTarget, List<String> aliasNama) {
    if (item.temuan.containsKey(kodeTarget)) {
      return item.temuan[kodeTarget] ?? 0;
    }
    final upperTarget = kodeTarget.toUpperCase();
    for (final entry in item.temuan.entries) {
      final kUpper = entry.key.toUpperCase();
      if (kUpper == upperTarget) return entry.value;
      for (final alias in aliasNama) {
        if (kUpper.contains(alias.toUpperCase())) {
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

    final String afd =
        items.isNotEmpty ? items.first.afdeling : master.afdeling;
    final String tgl = items.isNotEmpty
        ? items.first.tanggal.split(' ').first
        : DateTime.now().toIso8601String().split('T').first;
    final String mandorKerani = items.isNotEmpty
        ? '${items.first.mandor} / ${items.first.kerani}'
        : '-';

    // ==================== HEADER ATAS FORM DENDA PANEN ====================
    s1.cell(CellIndex.indexByString('A1')).value = TextCellValue('Afdeling :');
    s1.cell(CellIndex.indexByString('A1')).cellStyle =
        CellStyle(bold: true, fontSize: 10, fontColorHex: _hijauTua);
    s1.cell(CellIndex.indexByString('C1')).value = TextCellValue(afd);
    s1.cell(CellIndex.indexByString('C1')).cellStyle =
        CellStyle(bold: true, fontSize: 10);

    s1.cell(CellIndex.indexByString('A2')).value = TextCellValue('Tanggal :');
    s1.cell(CellIndex.indexByString('A2')).cellStyle =
        CellStyle(bold: true, fontSize: 10, fontColorHex: _hijauTua);
    s1.cell(CellIndex.indexByString('C2')).value = TextCellValue(tgl);
    s1.cell(CellIndex.indexByString('C2')).cellStyle =
        CellStyle(bold: true, fontSize: 10);

    s1.merge(CellIndex.indexByString('G1'), CellIndex.indexByString('W1'));
    s1.cell(CellIndex.indexByString('G1')).value =
        TextCellValue('DENDA PANEN - ${master.namaPt.toUpperCase()}');
    s1.cell(CellIndex.indexByString('G1')).cellStyle = CellStyle(
      bold: true,
      fontSize: 14,
      fontColorHex: _hijauTua,
      horizontalAlign: HorizontalAlign.Center,
    );

    s1.merge(CellIndex.indexByString('G2'), CellIndex.indexByString('W2'));
    s1.cell(CellIndex.indexByString('G2')).value =
        TextCellValue('Mandor/Kerani Panen : $mandorKerani');
    s1.cell(CellIndex.indexByString('G2')).cellStyle = CellStyle(
      bold: true,
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
    );

    s1.cell(CellIndex.indexByString('X1')).value =
        TextCellValue('Standard Administrasi Kebun');
    s1.cell(CellIndex.indexByString('X1')).cellStyle =
        CellStyle(fontSize: 8, italic: true);

    // Sisipkan Logo Kencana Agri di Kiri Atas jika tersedia
    try {
      final ByteData logoData =
          await rootBundle.load('assets/images/logo_kencana.png');
      final Uint8List logoBytes = logoData.buffer.asUint8List();
      s1.insertImage(
        logoBytes,
        CellIndex.indexByString('B1'),
        width: 48,
        height: 36,
      );
    } catch (_) {}

    // ==================== HEADER TABEL UTAMA (BARIS 4-6) ====================
    // Kolom: A=No Urut, B=Nama, C=Hasil Bruto (Jjg),
    // D-E=BM, F-G=BTP, H-I=BTC, J-K=BPM, L-M=TP, N-O=SP, P-Q=OP, R-S=PS, T-U=BRDT, V-W=ALT, X=Jumlah (Rp)
    s1.merge(CellIndex.indexByString('A4'), CellIndex.indexByString('A6'));
    s1.cell(CellIndex.indexByString('A4')).value = TextCellValue('No.\nUrut');

    s1.merge(CellIndex.indexByString('B4'), CellIndex.indexByString('B6'));
    s1.cell(CellIndex.indexByString('B4')).value =
        TextCellValue('Nama Pemanen');

    s1.merge(CellIndex.indexByString('C4'), CellIndex.indexByString('C6'));
    s1.cell(CellIndex.indexByString('C4')).value =
        TextCellValue('Hasil\nBruto\n(Jjg)');

    s1.merge(CellIndex.indexByString('D4'), CellIndex.indexByString('W4'));
    s1.cell(CellIndex.indexByString('D4')).value =
        TextCellValue('DENDA & KUALITAS PANEN (SOP)');

    s1.merge(CellIndex.indexByString('X4'), CellIndex.indexByString('X6'));
    s1.cell(CellIndex.indexByString('X4')).value =
        TextCellValue('Jumlah\n(Rp)');

    for (int col = 0; col <= 23; col++) {
      for (int row = 3; row <= 5; row++) {
        s1
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
            .cellStyle = _styleHeaderHijau();
      }
    }

    final List> kolomDenda = [
      {'kode': 'BM', 'sat': 'Jjg', 'tarif': 10000, 'col': 3},
      {'kode': 'BTP', 'sat': 'Jjg', 'tarif': 10000, 'col': 5},
      {'kode': 'BTC', 'sat': 'Jjg', 'tarif': 10000, 'col': 7},
      {'kode': 'BPM', 'sat': 'Jjg', 'tarif': 10000, 'col': 9},
      {'kode': 'TP', 'sat': 'Jjg', 'tarif': 500, 'col': 11},
      {'kode': 'SP', 'sat': 'Pkk', 'tarif': 2000, 'col': 13},
      {'kode': 'OP', 'sat': 'Pkk', 'tarif': 5000, 'col': 15},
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
      cTitle.cellStyle = _styleSubHeaderHijau();
      s1
          .cell(CellIndex.indexByColumnRow(columnIndex: c + 1, rowIndex: 4))
          .cellStyle = _styleSubHeaderHijau();

      final cSat =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 5));
      cSat.value = TextCellValue(sat);
      cSat.cellStyle = _styleSubHeaderHijau();

      final cTarif =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: c + 1, rowIndex: 5));
      cTarif.value = IntCellValue(tarif);
      cTarif.cellStyle = _styleTarifKuning();
    }
        // ==================== ISI DATA 25 BARIS PEMANEN (BARIS 7 - 31) ====================
    final int totalBarisForm = items.length > 25 ? items.length : 25;
    const int startRow = 6; // Index 0-based -> baris Excel 7

    final Map<String, List<String>> aliasMap = {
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
      final bool zebra = i % 2 == 1;
      final InspeksiItem? item = i < items.length ? items[i] : null;

      final cNo = s1.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r));
      cNo.value = IntCellValue(i + 1);
      cNo.cellStyle =
          _styleDataCell(zebra: zebra, align: HorizontalAlign.Center);

      final cNama =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r));
      cNama.value = TextCellValue(
          item != null ? '${item.pemanen} (${item.blok})' : '');
      cNama.cellStyle =
          _styleDataCell(zebra: zebra, align: HorizontalAlign.Left, bold: item != null);

      final cBruto =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r));
      cBruto.value = IntCellValue(item != null ? item.pokokSampel : 0);
      cBruto.cellStyle = _styleDataCell(zebra: zebra);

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
        cQty.cellStyle =
            _styleDataCell(zebra: zebra, align: HorizontalAlign.Center);

        final cRp = s1
            .cell(CellIndex.indexByColumnRow(columnIndex: c + 1, rowIndex: r));
        cRp.value = IntCellValue(rp);
        cRp.cellStyle = _styleDataCell(zebra: zebra);
      }

      // Kolom X (index 23): Jumlah (Rp) dengan rumus SUM semua kolom Rp baris tersebut
      final cJml =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: 23, rowIndex: r));
      cJml.value = FormulaCellValue(
          '=E$excelRowNum+G$excelRowNum+I$excelRowNum+K$excelRowNum+M$excelRowNum+O$excelRowNum+Q$excelRowNum+S$excelRowNum+U$excelRowNum+W$excelRowNum');
      cJml.cellStyle = _styleDataCell(zebra: zebra, bold: true);
    }

    // ==================== BARIS JUMLAH (KUNING EMAS & HIJAU TUA) ====================
    final int sumRowIdx = startRow + totalBarisForm;
    final int firstDataExcelRow = startRow + 1;
    final int lastDataExcelRow = sumRowIdx;

    s1.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: sumRowIdx),
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: sumRowIdx),
    );
    s1.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: sumRowIdx))
      ..value = TextCellValue('JUMLAH')
      ..cellStyle = _styleTotalKuningHijau(align: HorizontalAlign.Center);
    s1
        .cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: sumRowIdx))
        .cellStyle = _styleTotalKuningHijau(align: HorizontalAlign.Center);

    const List<String> colLetters = [
      'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L',
      'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X'
    ];

    for (int col = 2; col <= 23; col++) {
      final letter = colLetters[col];
      final cell = s1
          .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: sumRowIdx));
      cell.value = FormulaCellValue(
          '=SUM($letter$firstDataExcelRow:$letter$lastDataExcelRow)');
      cell.cellStyle = _styleTotalKuningHijau();
    }

    // ==================== KETERANGAN SINGKATAN & TANDA TANGAN ====================
    final int ketStart = sumRowIdx + 2;
    s1.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: ketStart))
      ..value = TextCellValue('Keterangan :')
      ..cellStyle = CellStyle(bold: true, fontSize: 9, fontColorHex: _hijauTua);

    final List<List<String>> daftarKet = [
      ['BM', 'Memotong Buah Mentah'],
      ['BTP', 'Buah Tinggal di Pokok'],
      ['BTC', 'Buah Tinggal di Gawangan / Piringan'],
      ['BPM', 'Buah Mentah Diperam'],
      ['TP', 'Tangkai Panjang > 3 CM'],
      ['SP', 'Susunan Pelepah & Tidak potong 2 pelepah'],
      ['OP', 'Over Pruning'],
      ['PS', 'Pelepah Sengkleh'],
      ['BRDT', 'Brondol Tinggal (Ancak & TPH)'],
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

    // Kotak Tanda Tangan di Kanan Bawah (Disetujui / Diperiksa / Dibuat Oleh)
    final int ttdRow = ketStart + 1;
    final List> ttdBlocks = [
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
        ..cellStyle = _styleHeaderHijau(fontSize: 9);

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
        ..cellStyle = _styleTotalKuningHijau(align: HorizontalAlign.Center);
    }

    s1.setColumnWidth(0, 6);
    s1.setColumnWidth(1, 24);
    s1.setColumnWidth(2, 9);
    for (int col = 3; col <= 22; col++) {
      s1.setColumnWidth(col, col % 2 == 1 ? 6 : 10);
    }
    s1.setColumnWidth(23, 13);

    // ==================== SHEET 2: DOKUMENTASI FOTO TEMUAN ====================
    s2.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('E1'));
    s2.cell(CellIndex.indexByString('A1'))
      ..value = TextCellValue(
          'DOKUMENTASI FOTO TEMUAN IPD - ${master.namaPt.toUpperCase()} ($afd)')
      ..cellStyle = _styleHeaderHijau(fontSize: 12);

    final List<String> headS2 = [
      'No',
      'Pemanen & Blok',
      'Waktu & GPS',
      'Detail Pelanggaran',
      'Foto Dokumentasi Lapangan'
    ];
    for (int c = 0; c < headS2.length; c++) {
      s2.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))
        ..value = TextCellValue(headS2[c])
        ..cellStyle = _styleSubHeaderHijau();
    }

    int fotoRow = 3;
    int fotoNo = 1;
    for (final item in items) {
      final List<String> rincian = [];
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
          s2.setRowHeight(fotoRow, 130);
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
              final imgBytes = await f.readAsBytes();
              s2.insertImage(
                imgBytes,
                CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: fotoRow),
                width: 170,
                height: 155,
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

    // ==================== SHEET 3: PETA TEMUAN & SCREENSHOT OTOMATIS ====================
    s3.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('F1'));
    s3.cell(CellIndex.indexByString('A1'))
      ..value = TextCellValue(
          'PETA SEBARAN TEMUAN INSPEKSI PANEN - ${master.namaPt.toUpperCase()} ($afd)')
      ..cellStyle = _styleHeaderHijau(fontSize: 12);

    bool adaGambarPeta = false;
    if (mapScreenshotPath != null && mapScreenshotPath.isNotEmpty) {
      try {
        final mf = File(mapScreenshotPath);
        if (await mf.exists()) {
          final mapBytes = await mf.readAsBytes();
          s3.insertImage(
            mapBytes,
            CellIndex.indexByString('A3'),
            width: 560,
            height: 360,
          );
          adaGambarPeta = true;
        }
      } catch (_) {}
    }

    if (!adaGambarPeta) {
      s3.cell(CellIndex.indexByString('A3'))
        ..value = TextCellValue(
            'Catatan: Buka tab Peta PDF sebelum export agar tangkapan layar peta otomatis terlampir.')
        ..cellStyle = CellStyle(italic: true, fontSize: 10);
    }

    const int tabelMapRow = 23;
    final List<String> headS3 = [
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
        ..cellStyle = _styleSubHeaderHijau();
    }

    for (int i = 0; i < items.length; i++) {
      final it = items[i];
      final int r = tabelMapRow + 1 + i;
      final List<String> ket = [];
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

    // ==================== SIMPAN & BAGIKAN FILE .XLSX ====================
    final dir = await getApplicationDocumentsDirectory();
    final safeAfd = afd.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final filePath = '${dir.path}/DENDA_PANEN_${safeAfd}_$tgl.xlsx';
    final fileBytes = excel.encode();
    if (fileBytes != null) {
      final outFile = File(filePath);
      await outFile.writeAsBytes(fileBytes, flush: true);
      await Share.shareXFiles(
        [XFile(outFile.path)],
        text: 'Rekap Denda Panen, Foto & Peta Temuan IPD ($afd - $tgl)',
      );
    }
  }
}
