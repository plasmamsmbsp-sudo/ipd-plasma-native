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
    const sheetName = 'DENDA_PANEN';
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
      fontSize: 13,
      horizontalAlign: HorizontalAlign.Left,
    );
    final metaStyle = CellStyle(
      bold: true,
      fontSize: 10,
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
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Medium),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );

    // Identitas Form DENDA PANEN (tanpa merge cell agar XML 100% valid di WPS/Excel HP)
    sheet.cell(CellIndex.indexByString('A1')).value =
        TextCellValue('PT KENCANA AGRI - DENDA PANEN');
    sheet.cell(CellIndex.indexByString('A1')).cellStyle = boldTitle;

    sheet.cell(CellIndex.indexByString('A2')).value = TextCellValue('Afdeling :');
    sheet.cell(CellIndex.indexByString('A2')).cellStyle = metaStyle;
    sheet.cell(CellIndex.indexByString('B2')).value = TextCellValue(afdeling);

    sheet.cell(CellIndex.indexByString('A3')).value = TextCellValue('Tanggal :');
    sheet.cell(CellIndex.indexByString('A3')).cellStyle = metaStyle;
    sheet.cell(CellIndex.indexByString('B3')).value = TextCellValue(tanggal);

    sheet.cell(CellIndex.indexByString('D2')).value =
        TextCellValue('Mandor / Kerani Panen : $mandor / $kerani');
    sheet.cell(CellIndex.indexByString('D2')).cellStyle = metaStyle;

    // Baris 5-7: Header Tabel DENDA PANEN
    sheet.cell(CellIndex.indexByString('A5')).value = TextCellValue('No');
    sheet.cell(CellIndex.indexByString('B5')).value = TextCellValue('Nama Pemanen');
    sheet.cell(CellIndex.indexByString('C5')).value = TextCellValue('Blok');
    sheet.cell(CellIndex.indexByString('D5')).value = TextCellValue('Bruto (Jjg)');

    final kolomDenda = [
      {'kode': 'BM', 'sat': 'Jjg', 'tarif': 10000, 'c1': 'E', 'c2': 'F'},
      {'kode': 'BTP', 'sat': 'Jjg', 'tarif': 10000, 'c1': 'G', 'c2': 'H'},
      {'kode': 'BTC', 'sat': 'Jjg', 'tarif': 10000, 'c1': 'I', 'c2': 'J'},
      {'kode': 'BPM', 'sat': 'Jjg', 'tarif': 10000, 'c1': 'K', 'c2': 'L'},
      {'kode': 'TP', 'sat': 'Jjg', 'tarif': 500, 'c1': 'M', 'c2': 'N'},
      {'kode': 'SP', 'sat': 'pkk', 'tarif': 2000, 'c1': 'O', 'c2': 'P'},
      {'kode': 'OP', 'sat': 'pkk', 'tarif': 5000, 'c1': 'Q', 'c2': 'R'},
      {'kode': 'PS', 'sat': 'pkk', 'tarif': 5000, 'c1': 'S', 'c2': 'T'},
      {'kode': 'BRDT', 'sat': 'Butir', 'tarif': 200, 'c1': 'U', 'c2': 'V'},
      {'kode': 'ALT', 'sat': 'TPH', 'tarif': 1000, 'c1': 'W', 'c2': 'X'},
    ];

    for (final kd in kolomDenda) {
      final c1 = kd['c1'].toString();
      final c2 = kd['c2'].toString();
      final kode = kd['kode'].toString();
      sheet.cell(CellIndex.indexByString('${c1}5')).value = TextCellValue(kode);
      sheet.cell(CellIndex.indexByString('${c2}5')).value =
          TextCellValue('Denda $kode');
      sheet.cell(CellIndex.indexByString('${c1}6')).value =
          TextCellValue(kd['sat'].toString());
      sheet.cell(CellIndex.indexByString('${c2}6')).value =
          TextCellValue('Rp');
      sheet.cell(CellIndex.indexByString('${c2}7')).value =
          IntCellValue(kd['tarif'] as int);
    }

    sheet.cell(CellIndex.indexByString('Y5')).value =
        TextCellValue('Jumlah (Rp)');
    sheet.cell(CellIndex.indexByString('Z5')).value =
        TextCellValue('Losses (Kg)');

    const allCols = [
      'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
      'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z'
    ];
    for (int r = 5; r <= 6; r++) {
      for (final col in allCols) {
        sheet.cell(CellIndex.indexByString('$col$r')).cellStyle = headerStyle;
      }
    }
    for (final col in allCols) {
      sheet.cell(CellIndex.indexByString('${col}7')).cellStyle = tarifStyle;
    }

    final dataCenter = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Center,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );
    final dataLeft = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Left,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );
    final dataRight = CellStyle(
      fontSize: 9,
      horizontalAlign: HorizontalAlign.Right,
      topBorder: Border(borderStyle: BorderStyle.Thin),
      bottomBorder: Border(borderStyle: BorderStyle.Thin),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );

    final int totalBaris = items.length > 25 ? items.length : 25;
    final List<int> totalQtyKolom = List.filled(kolomDenda.length, 0);
    final List<int> totalRpKolom = List.filled(kolomDenda.length, 0);
    int grandTotalRp = 0;
    double grandTotalLosses = 0;

    for (int i = 0; i < totalBaris; i++) {
      final int r = 8 + i;
      sheet.cell(CellIndex.indexByString('A$r')).value = IntCellValue(i + 1);
      sheet.cell(CellIndex.indexByString('A$r')).cellStyle = dataCenter;

      if (i < items.length) {
        final it = items[i];
        sheet.cell(CellIndex.indexByString('B$r')).value =
            TextCellValue(it.pemanen);
        sheet.cell(CellIndex.indexByString('C$r')).value =
            TextCellValue(it.blok);
        sheet.cell(CellIndex.indexByString('D$r')).value = IntCellValue(0);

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

        int rowTotalRp = 0;
        for (int k = 0; k < kolomDenda.length; k++) {
          final c1 = kolomDenda[k]['c1'].toString();
          final c2 = kolomDenda[k]['c2'].toString();
          final tarif = kolomDenda[k]['tarif'] as int;
          final qty = daftarQty[k];
          final rp = qty * tarif;

          totalQtyKolom[k] += qty;
          totalRpKolom[k] += rp;
          rowTotalRp += rp;

          sheet.cell(CellIndex.indexByString('$c1$r')).value =
              IntCellValue(qty);
          sheet.cell(CellIndex.indexByString('$c2$r')).value = IntCellValue(rp);
          sheet.cell(CellIndex.indexByString('$c1$r')).cellStyle = dataCenter;
          sheet.cell(CellIndex.indexByString('$c2$r')).cellStyle = dataRight;
        }

        final losses = ((daftarQty[1] + daftarQty[2]) * 15.0) + (daftarQty[8] * 0.015);
        
        grandTotalRp += rowTotalRp;
        grandTotalLosses += losses;

        sheet.cell(CellIndex.indexByString('Y$r')).value =
            IntCellValue(rowTotalRp);
        sheet.cell(CellIndex.indexByString('Z$r')).value =
            DoubleCellValue(double.parse(losses.toStringAsFixed(2)));
      } else {
        sheet.cell(CellIndex.indexByString('B$r')).value = TextCellValue('');
        sheet.cell(CellIndex.indexByString('C$r')).value = TextCellValue('');
        sheet.cell(CellIndex.indexByString('D$r')).value = IntCellValue(0);
        for (final kd in kolomDenda) {
          final c1 = kd['c1'].toString();
          final c2 = kd['c2'].toString();
          sheet.cell(CellIndex.indexByString('$c1$r')).value = IntCellValue(0);
          sheet.cell(CellIndex.indexByString('$c2$r')).value = IntCellValue(0);
          sheet.cell(CellIndex.indexByString('$c1$r')).cellStyle = dataCenter;
          sheet.cell(CellIndex.indexByString('$c2$r')).cellStyle = dataRight;
        }
        sheet.cell(CellIndex.indexByString('Y$r')).value = IntCellValue(0);
        sheet.cell(CellIndex.indexByString('Z$r')).value = DoubleCellValue(0);
      }

      sheet.cell(CellIndex.indexByString('B$r')).cellStyle = dataLeft;
      sheet.cell(CellIndex.indexByString('C$r')).cellStyle = dataCenter;
      sheet.cell(CellIndex.indexByString('D$r')).cellStyle = dataRight;
      sheet.cell(CellIndex.indexByString('Y$r')).cellStyle = dataRight;
      sheet.cell(CellIndex.indexByString('Z$r')).cellStyle = dataRight;
    }

    // Baris JUMLAH
    final int rJml = 8 + totalBaris;
    final jmlStyle = CellStyle(
      bold: true,
      fontSize: 9,
      backgroundColorHex: ExcelColor.fromHexString('#FFF59D'),
      horizontalAlign: HorizontalAlign.Right,
      topBorder: Border(borderStyle: BorderStyle.Medium),
      bottomBorder: Border(borderStyle: BorderStyle.Medium),
      leftBorder: Border(borderStyle: BorderStyle.Thin),
      rightBorder: Border(borderStyle: BorderStyle.Thin),
    );

    sheet.cell(CellIndex.indexByString('A$rJml')).value = TextCellValue('');
    sheet.cell(CellIndex.indexByString('B$rJml')).value =
        TextCellValue('JUMLAH');
    sheet.cell(CellIndex.indexByString('C$rJml')).value = TextCellValue('');
    sheet.cell(CellIndex.indexByString('D$rJml')).value = IntCellValue(0);

    for (final col in allCols) {
      sheet.cell(CellIndex.indexByString('$col$rJml')).cellStyle = jmlStyle;
    }

    for (int k = 0; k < kolomDenda.length; k++) {
      final c1 = kolomDenda[k]['c1'].toString();
      final c2 = kolomDenda[k]['c2'].toString();
      sheet.cell(CellIndex.indexByString('$c1$rJml')).value =
          IntCellValue(totalQtyKolom[k]);
      sheet.cell(CellIndex.indexByString('$c2$rJml')).value =
          IntCellValue(totalRpKolom[k]);
    }
    sheet.cell(CellIndex.indexByString('Y$rJml')).value =
        IntCellValue(grandTotalRp);
    sheet.cell(CellIndex.indexByString('Z$rJml')).value =
        DoubleCellValue(double.parse(grandTotalLosses.toStringAsFixed(2)));

    // Keterangan & Tanda Tangan
    final int rKet = rJml + 2;
    sheet.cell(CellIndex.indexByString('B$rKet')).value =
        TextCellValue('Keterangan :');
    final ketList = [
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
    for (int j = 0; j < ketList.length; j++) {
      sheet.cell(CellIndex.indexByString('B${rKet + 1 + j}')).value =
          TextCellValue('${ketList[j][0]} : ${ketList[j][1]}');
    }

    sheet.cell(CellIndex.indexByString('P${rKet + 1}')).value =
        TextCellValue('Disetujui Oleh (Asisten Afdeling)');
    sheet.cell(CellIndex.indexByString('T${rKet + 1}')).value =
        TextCellValue('Diperiksa Oleh (Mandor 1)');
    sheet.cell(CellIndex.indexByString('X${rKet + 1}')).value =
        TextCellValue('Dibuat Oleh (Mandor Panen)');

    // Sheet 2: Foto Temuan
    final fotoSheet = excel['Foto_Temuan'];
    fotoSheet.cell(CellIndex.indexByString('A1')).value = TextCellValue('No');
    fotoSheet.cell(CellIndex.indexByString('B1')).value =
        TextCellValue('Tanggal');
    fotoSheet.cell(CellIndex.indexByString('C1')).value =
        TextCellValue('Pemanen');
    fotoSheet.cell(CellIndex.indexByString('D1')).value = TextCellValue('Blok');
    fotoSheet.cell(CellIndex.indexByString('E1')).value =
        TextCellValue('Koordinat GPS');
    fotoSheet.cell(CellIndex.indexByString('F1')).value =
        TextCellValue('Nama File Foto');

    final List<XFile> filesToShare = [];
    int fRow = 2;
    int fNo = 1;
    for (final it in items) {
      for (final path in it.fotoPaths) {
        final f = File(path);
        if (await f.exists()) {
          fotoSheet.cell(CellIndex.indexByString('A$fRow')).value =
              IntCellValue(fNo++);
          fotoSheet.cell(CellIndex.indexByString('B$fRow')).value =
              TextCellValue(it.tanggal);
          fotoSheet.cell(CellIndex.indexByString('C$fRow')).value =
              TextCellValue(it.pemanen);
          fotoSheet.cell(CellIndex.indexByString('D$fRow')).value =
              TextCellValue(it.blok);
          fotoSheet.cell(CellIndex.indexByString('E$fRow')).value =
              TextCellValue(
                  '${(it.lat ?? 0).toStringAsFixed(6)}, ${(it.lng ?? 0).toStringAsFixed(6)}');
          fotoSheet.cell(CellIndex.indexByString('F$fRow')).value =
              TextCellValue(f.uri.pathSegments.last);
          filesToShare.add(XFile(f.path, mimeType: 'image/jpeg'));
          fRow++;
        }
      }
    }

    // Sheet 3: Peta Plotting
    final mapSheet = excel['Peta_Plotting'];
    mapSheet.cell(CellIndex.indexByString('A1')).value =
        TextCellValue('PETA PLOTTING TEMUAN IPD - $afdeling ($tanggal)');
    if (mapScreenshotPath != null && mapScreenshotPath.isNotEmpty) {
      final mapFile = File(mapScreenshotPath);
      if (await mapFile.exists()) {
        mapSheet.cell(CellIndex.indexByString('A3')).value =
            TextCellValue('File Screenshot Peta: ${mapFile.uri.pathSegments.last}');
        filesToShare.add(XFile(mapFile.path, mimeType: 'image/png'));
      }
    }

    final bytes = excel.save();
    if (bytes == null) return;

    final dir = await getTemporaryDirectory();
    final safeAfd = afdeling.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final file = File('${dir.path}/DENDA_PANEN_${safeAfd}_$tanggal.xlsx');
    await file.writeAsBytes(bytes, flush: true);

    await Share.shareXFiles(
      [
        XFile(
          file.path,
          name: 'DENDA_PANEN_${safeAfd}_$tanggal.xlsx',
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
        ...filesToShare,
      ],
      text: 'Laporan DENDA PANEN & IPD - $afdeling ($tanggal)',
    );
  }
}
