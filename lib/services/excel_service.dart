import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/ipd_models.dart';

class ExcelService {
  static Future<void> exportDanShareExcel({
    required MasterDatabase master,
    required List<InspeksiItem> items,
    String? mapScreenshotPath,
  }) async {
    final excel = Excel.createExcel();

    // =========================================================================
    // SHEET 1: REKAPAN IPD (FORMAT PORTRAIT SELULER + KOP PERUSAHAAN)
    // =========================================================================
    final Sheet sheet1 = excel['REKAPAN_IPD'];
    excel.setDefaultSheet('REKAPAN_IPD');
    if (excel.sheets.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    sheet1.setColumnWidth(0, 26);
    sheet1.setColumnWidth(1, 14);
    sheet1.setColumnWidth(2, 16);
    sheet1.setColumnWidth(3, 18);

    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: ExcelColor.fromHexString('#1B5E20'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final subHeaderStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#1B5E20'),
      backgroundColorHex: ExcelColor.fromHexString('#E8F5E9'),
      horizontalAlign: HorizontalAlign.Left,
    );

    final totalStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#B71C1C'),
      backgroundColorHex: ExcelColor.fromHexString('#FFEBEE'),
    );

    sheet1.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('D1'));
    final c1 = sheet1.cell(CellIndex.indexByString('A1'));
    c1.value = TextCellValue(master.namaPt.toUpperCase());
    c1.cellStyle = headerStyle;

    sheet1.merge(CellIndex.indexByString('A2'), CellIndex.indexByString('D2'));
    final c2 = sheet1.cell(CellIndex.indexByString('A2'));
    c2.value = TextCellValue('REKAPITULASI INSPEKSI MUTU PANEN & LOSSES (IPD)');
    c2.cellStyle = subHeaderStyle;

    sheet1.appendRow([
      TextCellValue('Afdeling: ${master.afdeling}'),
      TextCellValue('Asisten: ${master.asisten}'),
      TextCellValue('Tanggal: ${DateTime.now().toString().substring(0, 10)}'),
      TextCellValue('Sampel: ${items.length}'),
    ]);

    sheet1.appendRow([TextCellValue('')]);

    int grandDenda = 0;
    double grandLosses = 0;
    for (var it in items) {
      grandDenda += it.totalDenda;
      grandLosses += it.estimasiLossesKg;
    }

    sheet1.merge(CellIndex.indexByString('A5'), CellIndex.indexByString('D5'));
    final c5 = sheet1.cell(CellIndex.indexByString('A5'));
    c5.value = TextCellValue('A. RINGKASAN TOTAL & RANKING MUTU ANCAK');
    c5.cellStyle = headerStyle;

    sheet1.appendRow([
      TextCellValue('Nama Pemanen (Blok)'),
      TextCellValue('Losses (Kg)'),
      TextCellValue('Total Denda'),
      TextCellValue('Status Mutu'),
    ]);

    final sortedItems = List<InspeksiItem>.from(items)
      ..sort((a, b) => b.estimasiLossesKg.compareTo(a.estimasiLossesKg));

    for (int i = 0; i < sortedItems.length; i++) {
      final it = sortedItems[i];
      sheet1.appendRow([
        TextCellValue('#${i + 1} ${it.pemanen} (${it.blok})'),
        DoubleCellValue(double.parse(it.estimasiLossesKg.toStringAsFixed(2))),
        IntCellValue(it.totalDenda),
        TextCellValue(it.kategoriMutu),
      ]);
    }

    final rowTotalIdx = sheet1.maxRows;
    sheet1.appendRow([
      TextCellValue('TOTAL KESELURUHAN'),
      DoubleCellValue(double.parse(grandLosses.toStringAsFixed(2))),
      IntCellValue(grandDenda),
      TextCellValue('${items.length} Ancak'),
    ]);
    for (int col = 0; col < 4; col++) {
      sheet1
          .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: rowTotalIdx))
          .cellStyle = totalStyle;
    }

    sheet1.appendRow([TextCellValue('')]);

    final detailHeaderRow = sheet1.maxRows;
    sheet1.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: detailHeaderRow),
      CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: detailHeaderRow),
    );
    final cDet = sheet1.cell(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: detailHeaderRow),
    );
    cDet.value = TextCellValue('B. RINCIAN TEMUAN PER PEMANEN');
    cDet.cellStyle = headerStyle;

    for (var it in items) {
      sheet1.appendRow([
        TextCellValue('Pemanen: ${it.pemanen} | Blok: ${it.blok}'),
        TextCellValue('Mandor: ${it.mandor} | Kerani: ${it.kerani}'),
        TextCellValue('BJR: ${it.bjr} Kg'),
        TextCellValue('Pokok: ${it.pokokSampel}'),
      ]);
      sheet1.appendRow([
        TextCellValue('Parameter Temuan'),
        TextCellValue('Jumlah'),
        TextCellValue('Tarif (Rp)'),
        TextCellValue('Subtotal (Rp)'),
      ]);

      for (var k in kDaftarKriteria) {
        final qty = it.temuan[k.kode] ?? 0;
        if (qty > 0) {
          sheet1.appendRow([
            TextCellValue(k.nama),
            IntCellValue(qty),
            IntCellValue(k.denda),
            IntCellValue(qty * k.denda),
          ]);
        }
      }
      sheet1.appendRow([
        TextCellValue('Subtotal Denda ${it.pemanen}'),
        TextCellValue(''),
        TextCellValue(''),
        IntCellValue(it.totalDenda),
      ]);
      sheet1.appendRow([TextCellValue('')]);
    }

    // =========================================================================
    // SHEET 2: FOTO TEMUAN LAPANGAN
    // =========================================================================
    final Sheet sheet2 = excel['FOTO_TEMUAN'];
    sheet2.setColumnWidth(0, 8);
    sheet2.setColumnWidth(1, 22);
    sheet2.setColumnWidth(2, 24);
    sheet2.setColumnWidth(3, 32);

    sheet2.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('D1'));
    final s2h = sheet2.cell(CellIndex.indexByString('A1'));
    s2h.value = TextCellValue('DOKUMENTASI FOTO TEMUAN IPD - ${master.namaPt}');
    s2h.cellStyle = headerStyle;

    sheet2.appendRow([
      TextCellValue('No'),
      TextCellValue('Blok / Pemanen'),
      TextCellValue('Koordinat GPS'),
      TextCellValue('File Foto / Status Bukti'),
    ]);

    final filesToShare = <XFile>[];
    int noFoto = 1;
    for (var it in items) {
      final latStr = (it.lat ?? 0.0).toStringAsFixed(6);
      final lngStr = (it.lng ?? 0.0).toStringAsFixed(6);
      if (it.fotoPaths.isEmpty) {
        sheet2.appendRow([
          IntCellValue(noFoto++),
          TextCellValue('${it.blok} - ${it.pemanen}'),
          TextCellValue('$latStr, $lngStr'),
          TextCellValue('Tidak ada lampiran foto'),
        ]);
      } else {
        for (var path in it.fotoPaths) {
          final fileName = path.split('/').last;
          sheet2.appendRow([
            IntCellValue(noFoto++),
            TextCellValue('${it.blok} - ${it.pemanen}'),
            TextCellValue('$latStr, $lngStr'),
            TextCellValue('Terlampir: $fileName'),
          ]);
          if (File(path).existsSync()) {
            filesToShare.add(XFile(path));
          }
        }
      }
    }

    // =========================================================================
    // SHEET 3: SS MAP TEMUAN
    // =========================================================================
    final Sheet sheet3 = excel['SS_MAP_TEMUAN'];
    sheet3.setColumnWidth(0, 14);
    sheet3.setColumnWidth(1, 22);
    sheet3.setColumnWidth(2, 26);
    sheet3.setColumnWidth(3, 24);

    sheet3.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('D1'));
    final s3h = sheet3.cell(CellIndex.indexByString('A1'));
    s3h.value = TextCellValue('PETA SEBARAN TITIK TEMUAN & TRACKING - ${master.afdeling}');
    s3h.cellStyle = headerStyle;

    sheet3.appendRow([
      TextCellValue('Blok'),
      TextCellValue('Pemanen'),
      TextCellValue('Titik Koordinat (Lat, Lng)'),
      TextCellValue('Kategori Warna Pin'),
    ]);

    for (var it in items) {
      final latStr = (it.lat ?? 0.0).toStringAsFixed(6);
      final lngStr = (it.lng ?? 0.0).toStringAsFixed(6);
      final pinWarna = it.totalDenda >= 20000
          ? 'MERAH (Denda Tinggi)'
          : (it.totalDenda > 0 ? 'ORANYE (Ada Temuan)' : 'HIJAU (Bersih)');
      sheet3.appendRow([
        TextCellValue(it.blok),
        TextCellValue(it.pemanen),
        TextCellValue('$latStr, $lngStr'),
        TextCellValue(pinWarna),
      ]);
    }

    sheet3.appendRow([TextCellValue('')]);
    sheet3.appendRow([
      TextCellValue('Lampiran SS Peta PDF:'),
      TextCellValue(
        mapScreenshotPath != null && mapScreenshotPath.isNotEmpty
            ? mapScreenshotPath.split('/').last
            : 'Belum ada screenshot peta PDF diambil',
      ),
    ]);

    final dir = await getTemporaryDirectory();
    final tglFile = DateTime.now().toIso8601String().substring(0, 10);
    final filePath = '${dir.path}/Rekap_IPD_Plasma_$tglFile.xlsx';
    final fileBytes = excel.save();

    if (fileBytes != null) {
      final file = File(filePath)
        ..createSync(recursive: true)
        ..writeAsBytesSync(fileBytes);

      final allShare = <XFile>[XFile(file.path), ...filesToShare];
      if (mapScreenshotPath != null && File(mapScreenshotPath).existsSync()) {
        allShare.add(XFile(mapScreenshotPath));
      }

      await Share.shareXFiles(
        allShare,
        text: '*REKAPITULASI IPD PLASMA WANGGARASI*\n'
            'PT: ${master.namaPt}\n'
            'Afdeling: ${master.afdeling}\n'
            'Total Sampel: ${items.length} Ancak\n'
            'Total Losses: ${grandLosses.toStringAsFixed(2)} Kg\n'
            'Total Denda: Rp $grandDenda',
      );
    }
  }
}
