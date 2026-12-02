import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/ipd_models.dart';

class ExcelService {
  static int _qtyByKode(InspeksiItem it, List<String> kodes) {
    int sum = 0;
    for (final k in kodes) {
      sum += it.temuan[k] ?? 0;
    }
    return sum;
  }

  static Future<void> exportDanShareExcel({
    required MasterDatabase master,
    required List<InspeksiItem> items,
    String? mapScreenshotPath,
  }) async {
    final excel = Excel.createExcel();
    const sheetName = 'DENDA PANEN';
    excel.rename('Sheet1', sheetName);
    final sheet = excel[sheetName];

    final afdeling = items.isNotEmpty ? items.first.afdeling : master.afdeling;
    final tanggal = items.isNotEmpty
        ? items.first.tanggal.split(' ').first
        : DateTime.now().toString().substring(0, 10);
    final mandor = items.isNotEmpty ? items.first.mandor : '-';
    final kerani = items.isNotEmpty ? items.first.kerani : '-';

    final boldTitle = CellStyle(
      bold: true,
      fontSize: 15,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final subTitleStyle = CellStyle(
      fontSize: 10,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final metaLabelStyle = CellStyle(
      bold: true,
      fontSize: 10,
      verticalAlign: VerticalAlign.Center,
    );
    final headerStyle = CellStyle(
      bold: true,
      fontSize: 9,
      backgroundColorHex: ExcelColor.fromHexString('#E8ECEF'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );
    final tarifStyle = CellStyle(
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Medium),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );

    // Baris 1-3: Header Identitas Form DENDA PANEN
    sheet.cell(CellIndex.indexByString('A1')).value =
        TextCellValue('PT KENCANA AGRI');
    sheet.cell(CellIndex.indexByString('A1')).cellStyle = metaLabelStyle;

    sheet.cell(CellIndex.indexByString('B1')).value = TextCellValue('Afdeling :');
    sheet.cell(CellIndex.indexByString('B1')).cellStyle = metaLabelStyle;
    sheet.cell(CellIndex.indexByString('D1')).value = TextCellValue(afdeling);

    sheet.cell(CellIndex.indexByString('B2')).value = TextCellValue('Tanggal :');
    sheet.cell(CellIndex.indexByString('B2')).cellStyle = metaLabelStyle;
    sheet.cell(CellIndex.indexByString('D2')).value = TextCellValue(tanggal);

    sheet.merge(CellIndex.indexByString('G1'), CellIndex.indexByString('V2'));
    final judulCell = sheet.cell(CellIndex.indexByString('G1'));
    judulCell.value = TextCellValue('DENDA PANEN');
    judulCell.cellStyle = boldTitle;

    sheet.merge(CellIndex.indexByString('G3'), CellIndex.indexByString('V3'));
    final mandorCell = sheet.cell(CellIndex.indexByString('G3'));
    mandorCell.value =
        TextCellValue('Mandor/Kerani Panen : $mandor / $kerani');
    mandorCell.cellStyle = subTitleStyle;

    sheet.cell(CellIndex.indexByString('X1')).value =
        TextCellValue('Standard Administrasi');

    // Baris 5-8: Header Tabel Multi-Baris persis seperti Form DENDA PANEN
    sheet.merge(CellIndex.indexByString('A5'), CellIndex.indexByString('A7'));
    sheet.cell(CellIndex.indexByString('A5')).value = TextCellValue('No.\nUrut');

    sheet.merge(CellIndex.indexByString('B5'), CellIndex.indexByString('B7'));
    sheet.cell(CellIndex.indexByString('B5')).value = TextCellValue('Nama');

    sheet.merge(CellIndex.indexByString('C5'), CellIndex.indexByString('C7'));
    sheet.cell(CellIndex.indexByString('C5')).value =
        TextCellValue('Hasil\nBruto\n(Jjg)');

    sheet.merge(CellIndex.indexByString('D5'), CellIndex.indexByString('W5'));
    sheet.cell(CellIndex.indexByString('D5')).value = TextCellValue('DENDA');

    sheet.merge(CellIndex.indexByString('X5'), CellIndex.indexByString('X7'));
    sheet.cell(CellIndex.indexByString('X5')).value =
        TextCellValue('Jumlah\n(Rp)');

    final kolomDenda = [
      {'kode': 'BM', 'sat': 'Jjg', 'tarif': 10000, 'c1': 'D', 'c2': 'E'},
      {'kode': 'BTP', 'sat': 'Jjg', 'tarif': 10000, 'c1': 'F', 'c2': 'G'},
      {'kode': 'BTC', 'sat': 'Jjg', 'tarif': 10000, 'c1': 'H', 'c2': 'I'},
      {'kode': 'BPM', 'sat': 'Jjg', 'tarif': 10000, 'c1': 'J', 'c2': 'K'},
      {'kode': 'TP', 'sat': 'Jjg', 'tarif': 500, 'c1': 'L', 'c2': 'M'},
      {'kode': 'SP', 'sat': 'pkk', 'tarif': 2000, 'c1': 'N', 'c2': 'O'},
      {'kode': 'OP', 'sat': 'pkk', 'tarif': 5000, 'c1': 'P', 'c2': 'Q'},
      {'kode': 'PS', 'sat': 'Pkk', 'tarif': 5000, 'c1': 'R', 'c2': 'S'},
      {'kode': 'BRDT', 'sat': 'Butir', 'tarif': 200, 'c1': 'T', 'c2': 'U'},
      {'kode': 'ALT', 'sat': 'TPH', 'tarif': 1000, 'c1': 'V', 'c2': 'W'},
    ];

    for (final kd in kolomDenda) {
      final c1 = kd['c1'].toString();
      final c2 = kd['c2'].toString();
      sheet.merge(
        CellIndex.indexByString('${c1}6'),
        CellIndex.indexByString('${c2}6'),
      );
      sheet.cell(CellIndex.indexByString('${c1}6')).value =
          TextCellValue(kd['kode'].toString());
      sheet.cell(CellIndex.indexByString('${c1}7')).value =
          TextCellValue(kd['sat'].toString());
      sheet.cell(CellIndex.indexByString('${c2}7')).value =
          TextCellValue('Rp');
      sheet.cell(CellIndex.indexByString('${c2}8')).value =
          IntCellValue(kd['tarif'] as int);
    }

    const allCols = [
      'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L',
      'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X'
    ];
    for (int r = 5; r <= 7; r++) {
      for (final col in allCols) {
        sheet.cell(CellIndex.indexByString('$col$r')).cellStyle = headerStyle;
      }
    }
    for (final col in allCols) {
      sheet.cell(CellIndex.indexByString('${col}8')).cellStyle = tarifStyle;
    }
       final dataCenterStyle = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );
    final dataLeftStyle = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );
    final dataRightStyle = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );
    final dataRightBoldStyle = CellStyle(
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );

    final int totalBarisForm = items.length > 25 ? items.length : 25;
    for (int i = 0; i < totalBarisForm; i++) {
      final int r = 9 + i;
      sheet.cell(CellIndex.indexByString('A$r')).value = IntCellValue(i + 1);
      sheet.cell(CellIndex.indexByString('A$r')).cellStyle = dataCenterStyle;

      if (i < items.length) {
        final it = items[i];
        sheet.cell(CellIndex.indexByString('B$r')).value =
            TextCellValue(it.pemanen);
        sheet.cell(CellIndex.indexByString('C$r')).value = IntCellValue(0);

        final daftarQty = [
          _qtyByKode(it, ['buah_mentah', 'bm']),
          _qtyByKode(it, ['buah_tinggal_pokok', 'btp']),
          _qtyByKode(it, ['buah_tinggal_piringan', 'btc']),
          _qtyByKode(it, ['buah_peram', 'bpm']),
          _qtyByKode(it, ['tangkai_panjang', 'tp']),
          _qtyByKode(it, ['pelepah_tidak_susun', 'sp']),
          _qtyByKode(it, ['over_pruning', 'op']),
          _qtyByKode(it, ['pelepah_sengkleh', 'ps']),
          _qtyByKode(it, ['brondolan', 'brdt']),
          _qtyByKode(it, ['alas_tph', 'alt']),
        ];

        for (int k = 0; k < kolomDenda.length; k++) {
          final c1 = kolomDenda[k]['c1'].toString();
          final c2 = kolomDenda[k]['c2'].toString();
          final qty = daftarQty[k];
          if (qty > 0) {
            sheet.cell(CellIndex.indexByString('$c1$r')).value =
                IntCellValue(qty);
          }
          sheet.cell(CellIndex.indexByString('$c2$r')).value =
              FormulaCellValue('=$c1$r*\$${c2}\$8');
        }
      } else {
        sheet.cell(CellIndex.indexByString('B$r')).value = TextCellValue('');
        for (final kd in kolomDenda) {
          final c2 = kd['c2'].toString();
          sheet.cell(CellIndex.indexByString('$c2$r')).value = IntCellValue(0);
        }
      }

      sheet.cell(CellIndex.indexByString('B$r')).cellStyle = dataLeftStyle;
      sheet.cell(CellIndex.indexByString('C$r')).cellStyle = dataRightStyle;

      for (final kd in kolomDenda) {
        final c1 = kd['c1'].toString();
        final c2 = kd['c2'].toString();
        sheet.cell(CellIndex.indexByString('$c1$r')).cellStyle =
            dataCenterStyle;
        sheet.cell(CellIndex.indexByString('$c2$r')).cellStyle = dataRightStyle;
      }

      sheet.cell(CellIndex.indexByString('X$r')).value = FormulaCellValue(
        '=E$r+G$r+I$r+K$r+M$r+O$r+Q$r+S$r+U$r+W$r',
      );
      sheet.cell(CellIndex.indexByString('X$r')).cellStyle =
          dataRightBoldStyle;
    }

    final int rowJumlah = 9 + totalBarisForm;
    final int rowAkhirData = rowJumlah - 1;
    final jumlahYellowStyle = CellStyle(
      bold: true,
      fontSize: 9,
      backgroundColorHex: ExcelColor.fromHexString('#FFF59D'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Medium),
      bottomBorder: Border(borderStyle: BorderStyle.Medium),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );
    final jumlahRightStyle = CellStyle(
      bold: true,
      fontSize: 9,
      backgroundColorHex: ExcelColor.fromHexString('#FFF59D'),
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Medium),
      bottomBorder: Border(borderStyle: BorderStyle.Medium),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );

    sheet.merge(
      CellIndex.indexByString('A$rowJumlah'),
      CellIndex.indexByString('B$rowJumlah'),
    );
    sheet.cell(CellIndex.indexByString('A$rowJumlah')).value =
        TextCellValue('JUMLAH');
    sheet.cell(CellIndex.indexByString('A$rowJumlah')).cellStyle =
        jumlahYellowStyle;
    sheet.cell(CellIndex.indexByString('B$rowJumlah')).cellStyle =
        jumlahYellowStyle;

    for (final col in [
      'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N',
      'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X'
    ]) {
      sheet.cell(CellIndex.indexByString('$col$rowJumlah')).value =
          FormulaCellValue('=SUM(${col}9:$col$rowAkhirData)');
      sheet.cell(CellIndex.indexByString('$col$rowJumlah')).cellStyle =
          jumlahRightStyle;
    }

    final int rKet = rowJumlah + 2;
    sheet.cell(CellIndex.indexByString('A$rKet')).value = TextCellValue(
      'Rata - rata hasil panen per orang = ____ Jjg = ____ Kg',
    );
    sheet.cell(CellIndex.indexByString('A${rKet + 1}')).value =
        TextCellValue('Keterangan :');

    final daftarKet = [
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

    for (int j = 0; j < daftarKet.length; j++) {
      final rr = rKet + 2 + j;
      sheet.cell(CellIndex.indexByString('A$rr')).value =
          TextCellValue(daftarKet[j][0]);
      sheet.cell(CellIndex.indexByString('B$rr')).value =
          TextCellValue(daftarKet[j][1]);
    }

    final sigHeaderStyle = CellStyle(
      bold: true,
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );
    final sigBoxStyle = CellStyle(
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );

    final int rSigStart = rKet + 2;
    final int rSigEnd = rSigStart + 4;
    final int rSigRole = rSigEnd + 1;

    final blokTtd = [
      {'c1': 'P', 'c2': 'R', 'judul': 'Disetujui Oleh', 'jabatan': 'Asisten Afdeling'},
      {'c1': 'S', 'c2': 'U', 'judul': 'Diperiksa Oleh', 'jabatan': 'Mandor 1'},
      {'c1': 'V', 'c2': 'X', 'judul': 'Dibuat Oleh', 'jabatan': 'Mandor Panen'},
    ];

    for (final b in blokTtd) {
      final c1 = b['c1'].toString();
      final c2 = b['c2'].toString();
      sheet.merge(
        CellIndex.indexByString('$c1$rSigStart'),
        CellIndex.indexByString('$c2$rSigStart'),
      );
      sheet.cell(CellIndex.indexByString('$c1$rSigStart')).value =
          TextCellValue(b['judul'].toString());
      sheet.cell(CellIndex.indexByString('$c1$rSigStart')).cellStyle =
          sigHeaderStyle;
      sheet.cell(CellIndex.indexByString('$c2$rSigStart')).cellStyle =
          sigHeaderStyle;

      sheet.merge(
        CellIndex.indexByString('$c1${rSigStart + 1}'),
        CellIndex.indexByString('$c2$rSigEnd'),
      );
      for (int rr = rSigStart + 1; rr <= rSigEnd; rr++) {
        sheet.cell(CellIndex.indexByString('$c1$rr')).cellStyle = sigBoxStyle;
        sheet.cell(CellIndex.indexByString('$c2$rr')).cellStyle = sigBoxStyle;
      }

      sheet.merge(
        CellIndex.indexByString('$c1$rSigRole'),
        CellIndex.indexByString('$c2$rSigRole'),
      );
      sheet.cell(CellIndex.indexByString('$c1$rSigRole')).value =
          TextCellValue(b['jabatan'].toString());
      sheet.cell(CellIndex.indexByString('$c1$rSigRole')).cellStyle =
          sigHeaderStyle;
      sheet.cell(CellIndex.indexByString('$c2$rSigRole')).cellStyle =
          sigHeaderStyle;
    }

    sheet.setColumnWidth(0, 6);
    sheet.setColumnWidth(1, 20);
    sheet.setColumnWidth(2, 9);
    for (int colIdx = 3; colIdx <= 22; colIdx++) {
      sheet.setColumnWidth(colIdx, colIdx.isOdd ? 6.5 : 9.5);
    }
    sheet.setColumnWidth(23, 12);

    // Sheet 2: Log Dokumentasi Foto Temuan
    final fotoSheet = excel['Foto Temuan'];
    fotoSheet.cell(CellIndex.indexByString('A1')).value = TextCellValue('No');
    fotoSheet.cell(CellIndex.indexByString('B1')).value =
        TextCellValue('Pemanen & Blok');
    fotoSheet.cell(CellIndex.indexByString('C1')).value =
        TextCellValue('Koordinat GPS');
    fotoSheet.cell(CellIndex.indexByString('D1')).value =
        TextCellValue('Lampiran Foto');

    final List<XFile> filesToShare = [];
    int fotoRow = 2;
    int fotoNo = 1;
    for (final it in items) {
      for (final path in it.fotoPaths) {
        final f = File(path);
        if (await f.exists()) {
          fotoSheet.cell(CellIndex.indexByString('A$fotoRow')).value =
              IntCellValue(fotoNo++);
          fotoSheet.cell(CellIndex.indexByString('B$fotoRow')).value =
              TextCellValue('${it.pemanen} (Blok ${it.blok})');
          fotoSheet.cell(CellIndex.indexByString('C$fotoRow')).value =
              TextCellValue(
                  '${(it.lat ?? 0).toStringAsFixed(6)}, ${(it.lng ?? 0).toStringAsFixed(6)}');
          fotoSheet.cell(CellIndex.indexByString('D$fotoRow')).value =
              TextCellValue(f.uri.pathSegments.last);
          filesToShare.add(XFile(f.path));
          fotoRow++;
        }
      }
    }

    // Sheet 3: Log Screenshot Peta Plotting
    final mapSheet = excel['Screenshot Peta'];
    mapSheet.cell(CellIndex.indexByString('A1')).value =
        TextCellValue('PETA PLOTTING TEMUAN IPD - $afdeling ($tanggal)');
    if (mapScreenshotPath != null && mapScreenshotPath.isNotEmpty) {
      final mapFile = File(mapScreenshotPath);
      if (await mapFile.exists()) {
        mapSheet.cell(CellIndex.indexByString('A3')).value =
            TextCellValue('Lampiran Peta: ${mapFile.uri.pathSegments.last}');
        filesToShare.add(XFile(mapFile.path));
      }
    }

    final bytes = excel.encode();
    if (bytes == null) return;

    final dir = await getTemporaryDirectory();
    final safeAfd = afdeling.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final file = File('${dir.path}/DENDA_PANEN_${safeAfd}_$tanggal.xlsx');
    await file.writeAsBytes(bytes, flush: true);

    await Share.shareXFiles(
      [XFile(file.path), ...filesToShare],
      text: 'Laporan DENDA PANEN & IPD - $afdeling ($tanggal)',
    );
  }
}
