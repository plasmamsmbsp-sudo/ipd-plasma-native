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
  static final ExcelColor _headerAbuBiru = ExcelColor.fromHexString('#FFD9E1F2');
  static final ExcelColor _hijauTua = ExcelColor.fromHexString('#FF0E4D1B');
  static final ExcelColor _hijauSedang = ExcelColor.fromHexString('#FF1B6B2B');
  static final ExcelColor _hijauMuda = ExcelColor.fromHexString('#FFE8F5E9');
  static final ExcelColor _kuningJumlah = ExcelColor.fromHexString('#FFFFF2CC');
  static final ExcelColor _kuningEmas = ExcelColor.fromHexString('#FFFFD54F');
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
    ExcelColor? bg,
  }) {
    return CellStyle(
      backgroundColorHex: bg ?? _putih,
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

  static CellStyle _styleCardHeaderHijau({
    HorizontalAlign align = HorizontalAlign.Left,
    int fontSize = 10,
  }) {
    return CellStyle(
      backgroundColorHex: _hijauTua,
      fontColorHex: _putih,
      fontSize: fontSize,
      bold: true,
      horizontalAlign: align,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Medium, borderColorHex: _hijauTua),
      bottomBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      leftBorder: Border(borderStyle: BorderStyle.Medium, borderColorHex: _hijauTua),
      rightBorder: Border(borderStyle: BorderStyle.Medium, borderColorHex: _hijauTua),
    );
  }

  static CellStyle _styleSubHeaderHijau({
    HorizontalAlign align = HorizontalAlign.Center,
  }) {
    return CellStyle(
      backgroundColorHex: _hijauSedang,
      fontColorHex: _kuningEmas,
      fontSize: 9,
      bold: true,
      horizontalAlign: align,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      bottomBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      leftBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
      rightBorder: Border(borderStyle: BorderStyle.Thin, borderColorHex: _hitam),
    );
  }

  // Kompresi foto kualitas sedang (max lebar 560px)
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

  // Potong & ubah screenshot peta menjadi persegi sama sisi (square 1:1)
  static Future<Uint8List> _buatPersegiSamaSisi(Uint8List rawBytes,
      {int sizePx = 640}) async {
    try {
      final codec = await ui.instantiateImageCodec(rawBytes);
      final frame = await codec.getNextFrame();
      final src = frame.image;

      final int minSide = src.width < src.height ? src.width : src.height;
      final double srcLeft = (src.width - minSide) / 2.0;
      final double srcTop = (src.height - minSide) / 2.0;

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final paint = ui.Paint()..filterQuality = ui.FilterQuality.medium;

      canvas.drawImageRect(
        src,
        ui.Rect.fromLTWH(
            srcLeft, srcTop, minSide.toDouble(), minSide.toDouble()),
        ui.Rect.fromLTWH(0, 0, sizePx.toDouble(), sizePx.toDouble()),
        paint,
      );

      final picture = recorder.endRecording();
      final sqImg = await picture.toImage(sizePx, sizePx);
      final byteData = await sqImg.toByteData(format: ui.ImageByteFormat.png);
      src.dispose();
      sqImg.dispose();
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

    // ==================== SHEET 1: HEADER & LOGO KENCANA KIRI ATAS ====================
    s1.setRowHeight(0, 24);
    s1.setRowHeight(1, 24);

    // Sisipkan Logo Kencana Agri di pojok kiri atas (Kolom A, Baris 1)
    try {
      final ByteData logoData =
          await rootBundle.load('assets/images/logo_kencana.png');
      embeddedImages.add(
        _EmbeddedImg(
          sheetXmlPath: 'xl/worksheets/sheet1.xml',
          bytes: logoData.buffer.asUint8List(),
          col: 0,
          row: 0,
          widthPx: 62,
          heightPx: 46,
        ),
      );
    } catch (_) {}

    s1.merge(CellIndex.indexByString('B1'), CellIndex.indexByString('C1'));
    s1.cell(CellIndex.indexByString('B1'))
      ..value = TextCellValue('Afdeling :')
      ..cellStyle = CellStyle(
          bold: true, fontSize: 10, horizontalAlign: HorizontalAlign.Left);
    s1.merge(CellIndex.indexByString('D1'), CellIndex.indexByString('F1'));
    s1.cell(CellIndex.indexByString('D1'))
      ..value = TextCellValue(afd)
      ..cellStyle = CellStyle(bold: true, fontSize: 10);

    s1.merge(CellIndex.indexByString('B2'), CellIndex.indexByString('C2'));
    s1.cell(CellIndex.indexByString('B2'))
      ..value = TextCellValue('Tanggal :')
      ..cellStyle = CellStyle(
          bold: true, fontSize: 10, horizontalAlign: HorizontalAlign.Left);
    s1.merge(CellIndex.indexByString('D2'), CellIndex.indexByString('F2'));
    s1.cell(CellIndex.indexByString('D2'))
      ..value = TextCellValue(tgl)
      ..cellStyle = CellStyle(bold: true, fontSize: 10);

    s1.merge(CellIndex.indexByString('H1'), CellIndex.indexByString('V1'));
    s1.cell(CellIndex.indexByString('H1'))
      ..value = TextCellValue('DENDA PANEN')
      ..cellStyle = CellStyle(
        bold: true,
        fontSize: 14,
        horizontalAlign: HorizontalAlign.Center,
      );

    s1.merge(CellIndex.indexByString('H2'), CellIndex.indexByString('V2'));
    s1.cell(CellIndex.indexByString('H2'))
      ..value = TextCellValue('Mandor/Kerani Panen : $mandorKerani')
      ..cellStyle = CellStyle(
        bold: true,
        fontSize: 10,
        horizontalAlign: HorizontalAlign.Center,
      );

    s1.cell(CellIndex.indexByString('W1'))
      ..value = TextCellValue('Standart Administrasi Kebun')
      ..cellStyle = CellStyle(fontSize: 9);

    // ==================== HEADER TABEL UTAMA (BARIS 4-6) ====================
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

      // Kolom X (index 23): Jumlah (Rp)
      final cJml =
          s1.cell(CellIndex.indexByColumnRow(columnIndex: 23, rowIndex: r));
      cJml.value = FormulaCellValue(
          '=E$excelRowNum+G$excelRowNum+I$excelRowNum+K$excelRowNum+M$excelRowNum+O$excelRowNum+Q$excelRowNum+S$excelRowNum+U$excelRowNum+W$excelRowNum');
      cJml.cellStyle = _styleDataCell(bold: true);

      // Kolom Y (index 24): Kode Blok di sebelah kanan Jumlah (Rp) sesuai foto
      if (item != null && item.blok.isNotEmpty) {
        final cBlok =
            s1.cell(CellIndex.indexByColumnRow(columnIndex: 24, rowIndex: r));
        cBlok.value = TextCellValue('Blok ${item.blok}');
        cBlok.cellStyle =
            CellStyle(fontSize: 9, horizontalAlign: HorizontalAlign.Left);
      }
    }

    // ==================== BARIS JUMLAH (KUNING LEMBUT) ====================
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

    // Kotak Tanda Tangan Kanan Bawah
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

    s1.setColumnWidth(0, 7.5);
    s1.setColumnWidth(1, 20);
    s1.setColumnWidth(2, 8);
    for (int col = 3; col <= 22; col++) {
      s1.setColumnWidth(col, col % 2 == 1 ? 5.5 : 9.5);
    }
    s1.setColumnWidth(23, 12);
    s1.setColumnWidth(24, 12);
        // ==================== SHEET 2: DOKUMENTASI FOTO TEMUAN (MOBILE CARD VIEW) ====================
    s2.setRowHeight(0, 28);
    s2.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('B1'));
    s2.cell(CellIndex.indexByString('A1'))
      ..value = TextCellValue(
          'DOKUMENTASI FOTO TEMUAN IPD\n${master.namaPt.toUpperCase()} ($afd - $tgl)')
      ..cellStyle = _styleCardHeaderHijau(
          align: HorizontalAlign.Center, fontSize: 11);

    int cardRow = 2;
    int cardNo = 1;
    for (final item in items) {
      final rincian = [];
      item.temuan.forEach((k, v) {
        if (v > 0) rincian.add('$k ($v)');
      });
      final String ketTemuan =
          rincian.isEmpty ? 'Ancak Bersih (0 Temuan)' : rincian.join(' • ');
      final String gpsStr = item.lat != null && item.lng != null
          ? '${item.lat!.toStringAsFixed(6)}, ${item.lng!.toStringAsFixed(6)}'
          : 'GPS Tidak Tercatat';

      // Header Kartu Hijau Tua (Pas Layar HP)
      s2.setRowHeight(cardRow, 24);
      s2.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: cardRow),
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: cardRow),
      );
      s2.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: cardRow))
        ..value = TextCellValue(
            '#$cardNo  ${item.pemanen.toUpperCase()}  |  BLOK ${item.blok}')
        ..cellStyle = _styleCardHeaderHijau(fontSize: 10);
      cardRow++;

      // Baris Info Waktu, GPS & Temuan
      s2.setRowHeight(cardRow, 20);
      s2.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: cardRow))
        ..value = TextCellValue('Waktu & GPS')
        ..cellStyle = _styleDataCell(
            align: HorizontalAlign.Left, bold: true, bg: _hijauMuda);
      s2.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: cardRow))
        ..value = TextCellValue('${item.tanggal}  ($gpsStr)')
        ..cellStyle =
            _styleDataCell(align: HorizontalAlign.Left, bg: _hijauMuda);
      cardRow++;

      s2.setRowHeight(cardRow, 22);
      s2.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: cardRow))
        ..value = TextCellValue('Temuan IPD')
        ..cellStyle = _styleDataCell(
            align: HorizontalAlign.Left, bold: true, bg: _kuningJumlah);
      s2.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: cardRow))
        ..value = TextCellValue(ketTemuan)
        ..cellStyle = _styleDataCell(
            align: HorizontalAlign.Left, bold: true, bg: _kuningJumlah);
      cardRow++;

      if (item.fotoPaths.isEmpty) {
        s2.setRowHeight(cardRow, 24);
        s2.merge(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: cardRow),
          CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: cardRow),
        );
        s2.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: cardRow))
          ..value = TextCellValue('(Tidak ada foto dokumentasi dilampirkan)')
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Center);
        cardRow += 2;
      } else {
        for (final path in item.fotoPaths) {
          s2.setRowHeight(cardRow, 195);
          s2.merge(
            CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: cardRow),
            CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: cardRow),
          );
          s2.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: cardRow))
              .cellStyle = _styleDataCell(align: HorizontalAlign.Center);

          try {
            final f = File(path);
            if (await f.exists()) {
              final rawImg = await f.readAsBytes();
              final mediumImg =
                  await _kompresFotoSedang(rawImg, targetWidth: 560);
              embeddedImages.add(
                _EmbeddedImg(
                  sheetXmlPath: 'xl/worksheets/sheet2.xml',
                  bytes: mediumImg,
                  col: 0,
                  row: cardRow,
                  widthPx: 330,
                  heightPx: 245,
                ),
              );
            }
          } catch (_) {}
          cardRow++;
        }
        cardRow++; // Jarak 1 baris kosong antar kartu
      }
      cardNo++;
    }

    s2.setColumnWidth(0, 15);
    s2.setColumnWidth(1, 34);

    // ==================== SHEET 3: PETA TEMUAN (SS PERSEGI SAMA SISI SEJAJAR TEMUAN) ====================
    s3.setRowHeight(0, 28);
    s3.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('E1'));
    s3.cell(CellIndex.indexByString('A1'))
      ..value = TextCellValue(
          'PETA SEBARAN TEMUAN IPD - ${master.namaPt.toUpperCase()} ($afd | $tgl)')
      ..cellStyle = _styleCardHeaderHijau(
          align: HorizontalAlign.Center, fontSize: 11);

    // Header Kolom Sejajar: Kiri = Foto SS Peta Persegi (A3:B3), Kanan = Rekap Temuan Peta (C3:E3)
    s3.setRowHeight(2, 22);
    s3.merge(CellIndex.indexByString('A3'), CellIndex.indexByString('B3'));
    s3.cell(CellIndex.indexByString('A3'))
      ..value = TextCellValue('SCREENSHOT PETA TEMUAN (1:1)')
      ..cellStyle = _styleSubHeaderHijau();

    s3.merge(CellIndex.indexByString('C3'), CellIndex.indexByString('E3'));
    s3.cell(CellIndex.indexByString('C3'))
      ..value = TextCellValue('RINGKASAN & LEGENDA TITIK TEMUAN')
      ..cellStyle = _styleSubHeaderHijau();

    // Bingkai Foto SS Persegi Sama Sisi di Kiri (A4:B17 -> tinggi total ~320px)
    const int mapStartRow = 3; // Index 0-based -> Excel baris 4
    const int mapRowSpan = 14;
    for (int r = mapStartRow; r < mapStartRow + mapRowSpan; r++) {
      s3.setRowHeight(r, 23);
    }

    s3.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: mapStartRow),
      CellIndex.indexByColumnRow(
          columnIndex: 1, rowIndex: mapStartRow + mapRowSpan - 1),
    );
    for (int r = mapStartRow; r < mapStartRow + mapRowSpan; r++) {
      for (int c = 0; c <= 1; c++) {
        s3
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
            .cellStyle = _styleDataCell(align: HorizontalAlign.Center);
      }
    }

    bool adaGambarPeta = false;
    if (mapScreenshotPath != null && mapScreenshotPath.isNotEmpty) {
      try {
        final mf = File(mapScreenshotPath);
        if (await mf.exists()) {
          final rawMap = await mf.readAsBytes();
          final squareMap =
              await _buatPersegiSamaSisi(rawMap, sizePx: 640);
          embeddedImages.add(
            _EmbeddedImg(
              sheetXmlPath: 'xl/worksheets/sheet3.xml',
              bytes: squareMap,
              col: 0,
              row: mapStartRow,
              widthPx: 315,
              heightPx: 315,
            ),
          );
          adaGambarPeta = true;
        }
      } catch (_) {}
    }

    if (!adaGambarPeta) {
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: mapStartRow))
          .value = TextCellValue('Belum ada SS Peta.\nTekan SS MAP di tab Peta.');
    }

    // Panel Sejajar di Sebelah Kanan Peta (Kolom C, D, E baris 4 s/d 17)
    final legendRows = [
      ['MERAH', 'Buah Tinggal (BTP/BTC) & Mentah (BM/BPM)'],
      ['KUNING', 'Berondolan Tinggal (BRDT)'],
      ['UNGU', 'Pelepah Sengkleh (PS) & Tdk Potong 2 (SP)'],
      ['BIRU', 'Posisi GPS & Jalur Trek Inspeksi'],
    ];

    for (int i = 0; i < legendRows.length; i++) {
      final int r = mapStartRow + i;
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r))
        ..value = TextCellValue(legendRows[i][0])
        ..cellStyle = _styleDataCell(
            align: HorizontalAlign.Center, bold: true, bg: _kuningJumlah);
      s3.merge(
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r),
        CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: r),
      );
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r))
        ..value = TextCellValue(legendRows[i][1])
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: r))
          .cellStyle = _styleDataCell(align: HorizontalAlign.Left);
    }

    // Header Daftar Titik Sejajar di Kanan Peta (Baris 8)
    const int sideListHeaderRow = mapStartRow + 4;
    s3.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: sideListHeaderRow))
      ..value = TextCellValue('Blok')
      ..cellStyle = _styleHeaderForm();
    s3.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: sideListHeaderRow))
      ..value = TextCellValue('Pemanen')
      ..cellStyle = _styleHeaderForm();
    s3.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: sideListHeaderRow))
      ..value = TextCellValue('Temuan & GPS')
      ..cellStyle = _styleHeaderForm();

    // Isi hingga 9 temuan sejajar persis di samping persegi peta
    for (int idx = 0; idx < 9; idx++) {
      final int r = sideListHeaderRow + 1 + idx;
      final InspeksiItem? it = idx < items.length ? items[idx] : null;
      final ket = [];
      if (it != null) {
        it.temuan.forEach((k, v) {
          if (v > 0) ket.add('$k($v)');
        });
      }
      final String gpsShort = (it != null && it.lat != null && it.lng != null)
          ? '${it.lat!.toStringAsFixed(4)},${it.lng!.toStringAsFixed(4)}'
          : '';

      s3.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r))
        ..value = TextCellValue(it != null ? it.blok : '')
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Center, bold: true);
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r))
        ..value = TextCellValue(it != null ? it.pemanen : '')
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
      s3.cell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: r))
        ..value = TextCellValue(it == null
            ? ''
            : '${ket.isEmpty ? 'Bersih' : ket.join(',')} [$gpsShort]')
        ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
    }

    // Jika temuan lebih dari 9, lanjutkan rapi di bawah persegi peta
    if (items.length > 9) {
      int extraRow = mapStartRow + mapRowSpan + 1;
      for (int idx = 9; idx < items.length; idx++) {
        final it = items[idx];
        final ket = [];
        it.temuan.forEach((k, v) {
          if (v > 0) ket.add('$k($v)');
        });
        s3.cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: extraRow))
          ..value = TextCellValue(it.blok)
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Center, bold: true);
        s3.cell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: extraRow))
          ..value = TextCellValue(it.pemanen)
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
        s3.merge(
          CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: extraRow),
          CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: extraRow),
        );
        s3.cell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: extraRow))
          ..value = TextCellValue(
              '${ket.isEmpty ? 'Bersih' : ket.join(', ')} (${it.lat?.toStringAsFixed(5) ?? '-'}, ${it.lng?.toStringAsFixed(5) ?? '-'})')
          ..cellStyle = _styleDataCell(align: HorizontalAlign.Left);
        extraRow++;
      }
    }

    s3.setColumnWidth(0, 14);
    s3.setColumnWidth(1, 30);
    s3.setColumnWidth(2, 10);
    s3.setColumnWidth(3, 18);
    s3.setColumnWidth(4, 26);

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
