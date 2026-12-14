import 'dart:math';
import 'package:excel/excel.dart' hide Border, BorderStyle;
import 'package:excel/excel.dart' as xl show Border, BorderStyle;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/inventory_models.dart';
import '../services/inventory_service.dart';
import '../theme/inventory_theme.dart';
import '../theme/erp_confirm_popup.dart';

class InventoryReportsScreen extends StatefulWidget {
  final InventoryService service;

  const InventoryReportsScreen({super.key, required this.service});

  @override
  State<InventoryReportsScreen> createState() => _InventoryReportsScreenState();
}

class _InventoryReportsScreenState extends State<InventoryReportsScreen> {
  int _selectedYear = DateTime.now().year;
  String _selectedPeriod = 'Yearly';
  String _selectedWarehouse = 'All';
  String _selectedCategory = 'All';
  String _selectedSubCategory = 'All';
  int _activePreviewSheet = 0; // 0..4 matching the 5 Excel sheets
  bool _isExporting = false;

  static const List<String> _periods = [
    'Daily',
    'Weekly',
    'Monthly',
    'Quarterly',
    'Yearly',
    'All Time',
  ];

  InventoryService get _service => widget.service;

  List<int> _getYearOptions() {
    final currentYear = DateTime.now().year;
    final years = <int>{
      currentYear - 2,
      currentYear - 1,
      currentYear,
      currentYear + 1,
      currentYear + 2,
      ..._service.transactions.map((t) => t.timestamp.year),
    }.toList()
      ..sort();
    return years;
  }

  DateTime get _selectedYearStart => DateTime(_selectedYear, 1, 1);
  DateTime get _selectedYearEnd =>
      DateTime(_selectedYear, 12, 31, 23, 59, 59, 999);

  int _signedTxnQty(StockTransactionModel t) {
    final isInward = t.type == TxnType.inwardGrn || t.quantityChanged > 0;
    return isInward ? t.quantityChanged.abs() : -t.quantityChanged.abs();
  }

  bool _matchesProduct(StockTransactionModel t, ProductModel p) {
    return t.skuCode.toLowerCase() == p.skuCode.toLowerCase() ||
        t.productId == p.id;
  }

  /// Opening stock on 1 Jan of [_selectedYear] (Carried Forward from _selectedYear - 1)
  int _getOpeningStockForYear(ProductModel p) {
    final netFromYearStartOnwards = _service.transactions
        .where(
          (t) =>
      _matchesProduct(t, p) &&
          !t.timestamp.isBefore(_selectedYearStart),
    )
        .fold<int>(0, (sum, t) => sum + _signedTxnQty(t));

    final opening = p.currentStock - netFromYearStartOnwards;
    return opening < 0 ? 0 : opening;
  }

  /// Closing stock on 31 Dec of [_selectedYear]
  int _getClosingStockForYear(ProductModel p) {
    final opening = _getOpeningStockForYear(p);
    final netInSelectedYear = _service.transactions
        .where(
          (t) =>
      _matchesProduct(t, p) &&
          !t.timestamp.isBefore(_selectedYearStart) &&
          !t.timestamp.isAfter(_selectedYearEnd),
    )
        .fold<int>(0, (sum, t) => sum + _signedTxnQty(t));

    final closing = opening + netInSelectedYear;
    return closing < 0 ? 0 : closing;
  }

  DateTime? _getPeriodStartDate() {
    final now = DateTime.now();
    if (_selectedPeriod == 'All Time') return null;
    if (_selectedPeriod == 'Yearly') return _selectedYearStart;

    if (_selectedYear != now.year) {
      return _selectedYearStart;
    }

    final todayStart = DateTime(now.year, now.month, now.day);
    DateTime rawStart;
    switch (_selectedPeriod) {
      case 'Daily':
        rawStart = todayStart;
        break;
      case 'Weekly':
        rawStart = todayStart.subtract(const Duration(days: 6));
        break;
      case 'Monthly':
        rawStart = todayStart.subtract(const Duration(days: 29));
        break;
      case 'Quarterly':
        rawStart = todayStart.subtract(const Duration(days: 89));
        break;
      default:
        rawStart = _selectedYearStart;
    }
    return rawStart.isBefore(_selectedYearStart)
        ? _selectedYearStart
        : rawStart;
  }

  List<ProductModel> _getFilteredProducts() {
    return _service.products.where((p) {
      final matchesWh = _selectedWarehouse == 'All' ||
          p.warehouseName.toLowerCase() == _selectedWarehouse.toLowerCase();
      final matchesCat = _selectedCategory == 'All' ||
          p.category.toLowerCase() == _selectedCategory.toLowerCase();
      final pSub =
      p.subCategory.trim().isEmpty ? 'General' : p.subCategory.trim();
      final matchesSub = _selectedSubCategory == 'All' ||
          pSub.toLowerCase() == _selectedSubCategory.toLowerCase();
      return matchesWh && matchesCat && matchesSub;
    }).toList();
  }

  List<StockTransactionModel> _getFilteredTransactions(
      List<ProductModel> filteredProducts,
      ) {
    final startDate = _getPeriodStartDate();
    final allowedSkus = filteredProducts.map((p) => p.skuCode).toSet();

    return _service.transactions.where((t) {
      final matchesWh = _selectedWarehouse == 'All' ||
          t.warehouseName.toLowerCase() == _selectedWarehouse.toLowerCase();
      final matchesSku = (_selectedCategory == 'All' &&
          _selectedSubCategory == 'All') ||
          allowedSkus.contains(t.skuCode);

      if (!matchesWh || !matchesSku) return false;

      if (_selectedPeriod == 'All Time') {
        return !t.timestamp.isAfter(_selectedYearEnd);
      }

      final inSelectedYear = !t.timestamp.isBefore(_selectedYearStart) &&
          !t.timestamp.isAfter(_selectedYearEnd);
      final matchesStart =
          startDate == null || !t.timestamp.isBefore(startDate);
      return inSelectedYear && matchesStart;
    }).toList();
  }

  List<_PeriodBucket> _buildPeriodBuckets(List<StockTransactionModel> txns) {
    final Map<String, _PeriodBucket> map = {};
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    for (final t in txns) {
      String key;
      if (_selectedPeriod == 'Daily') {
        key = '${t.timestamp.hour.toString().padLeft(2, '0')}:00 hrs';
      } else if (_selectedPeriod == 'Weekly') {
        key =
        '${t.timestamp.day.toString().padLeft(2, '0')} ${months[t.timestamp.month - 1]}';
      } else if (_selectedPeriod == 'Monthly') {
        final weekNum = ((t.timestamp.day - 1) ~/ 7) + 1;
        key = 'Week $weekNum (${months[t.timestamp.month - 1]})';
      } else {
        key = '${months[t.timestamp.month - 1]} ${t.timestamp.year}';
      }

      map.putIfAbsent(key, () => _PeriodBucket(label: key));
      final b = map[key]!;
      if (t.type == TxnType.inwardGrn || t.quantityChanged > 0) {
        final qty = t.quantityChanged.abs();
        b.inwardCount += 1;
        b.inwardQty += qty;
        b.inwardValue += qty * t.unitCost;
      } else if (t.type == TxnType.materialIssue || t.quantityChanged < 0) {
        final qty = t.quantityChanged.abs();
        b.outwardCount += 1;
        b.outwardQty += qty;
        b.outwardValue += qty * t.unitCost;
      }
    }

    return map.values.toList();
  }

  String _formatShortDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final d = dt.day.toString().padLeft(2, '0');
    return '$d ${months[dt.month - 1]} ${dt.year}';
  }

  // ==========================================================================
  // EXCEL EXPORT HELPERS & ENGINE (100% UNCHANGED)
  // ==========================================================================
  void _setCell(
      Sheet sheet,
      int col,
      int row,
      CellValue value, {
        CellStyle? style,
      }) {
    final cell = sheet.cell(
      CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
    );
    cell.value = value;
    if (style != null) {
      cell.cellStyle = style;
    }
  }

  void _styleRange(
      Sheet sheet,
      int c1,
      int r1,
      int c2,
      int r2,
      CellStyle style,
      ) {
    for (int r = r1; r <= r2; r++) {
      for (int c = c1; c <= c2; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
            .cellStyle = style;
      }
    }
  }

  void _mergeAndStyle(
      Sheet sheet,
      int c1,
      int r1,
      int c2,
      int r2,
      CellValue value,
      CellStyle style,
      ) {
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: c1, rowIndex: r1),
      CellIndex.indexByColumnRow(columnIndex: c2, rowIndex: r2),
    );
    _styleRange(sheet, c1, r1, c2, r2, style);
    _setCell(sheet, c1, r1, value, style: style);
  }

  String _colLetter(int colIndexZeroBased) {
    int n = colIndexZeroBased + 1;
    String result = '';
    while (n > 0) {
      final rem = (n - 1) % 26;
      result = String.fromCharCode(65 + rem) + result;
      n = (n - 1) ~/ 26;
    }
    return result;
  }

  DateTimeCellValue _toExcelDateTime(DateTime dt) {
    return DateTimeCellValue(
      year: dt.year,
      month: dt.month,
      day: dt.day,
      hour: dt.hour,
      minute: dt.minute,
      second: dt.second,
    );
  }

  xl.Border get _thinBorder => xl.Border(
    borderStyle: xl.BorderStyle.Thin,
    borderColorHex: ExcelColor.fromHexString('#CBD5E1'),
  );

  CellStyle get _navyTitleStyle => CellStyle(
    bold: true,
    fontSize: 14,
    fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: ExcelColor.fromHexString('#17324D'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );

  CellStyle get _subtitleStyle => CellStyle(
    italic: true,
    fontSize: 9,
    fontColorHex: ExcelColor.fromHexString('#475569'),
    backgroundColorHex: ExcelColor.fromHexString('#F3F7FA'),
    horizontalAlign: HorizontalAlign.Left,
    verticalAlign: VerticalAlign.Center,
  );

  CellStyle get _tealSectionStyle => CellStyle(
    bold: true,
    fontSize: 11,
    fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: ExcelColor.fromHexString('#0F766E'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );

  CellStyle get _tableHeaderStyle => CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: ExcelColor.fromHexString('#245B85'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
    textWrapping: TextWrapping.WrapText,
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle get _filterLabelStyle => CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#17324D'),
    backgroundColorHex: ExcelColor.fromHexString('#EAF2F8'),
    horizontalAlign: HorizontalAlign.Left,
    verticalAlign: VerticalAlign.Center,
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle get _creamInputStyle => CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#17324D'),
    backgroundColorHex: ExcelColor.fromHexString('#FFF4D6'),
    horizontalAlign: HorizontalAlign.Left,
    verticalAlign: VerticalAlign.Center,
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle get _creamInputRightStyle => CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#17324D'),
    backgroundColorHex: ExcelColor.fromHexString('#FFF4D6'),
    horizontalAlign: HorizontalAlign.Right,
    verticalAlign: VerticalAlign.Center,
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle get _kpiValIntStyle => CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#17324D'),
    backgroundColorHex: ExcelColor.fromHexString('#E6F4F1'),
    horizontalAlign: HorizontalAlign.Right,
    verticalAlign: VerticalAlign.Center,
    numberFormat: NumFormat.custom(formatCode: '#,##0'),
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle get _kpiValInrStyle => CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#17324D'),
    backgroundColorHex: ExcelColor.fromHexString('#E6F4F1'),
    horizontalAlign: HorizontalAlign.Right,
    verticalAlign: VerticalAlign.Center,
    numberFormat: NumFormat.custom(formatCode: '₹#,##0.00'),
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle _cellText({bool bold = false, String? bgHex}) => CellStyle(
    bold: bold,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#0F172A'),
    backgroundColorHex: bgHex != null
        ? ExcelColor.fromHexString(bgHex)
        : ExcelColor.none,
    horizontalAlign: HorizontalAlign.Left,
    verticalAlign: VerticalAlign.Center,
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle _cellInt({bool bold = false, String? bgHex}) => CellStyle(
    bold: bold,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#0F172A'),
    backgroundColorHex: bgHex != null
        ? ExcelColor.fromHexString(bgHex)
        : ExcelColor.none,
    horizontalAlign: HorizontalAlign.Right,
    verticalAlign: VerticalAlign.Center,
    numberFormat: NumFormat.custom(formatCode: '#,##0'),
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle _cellInr({bool bold = false, String? bgHex}) => CellStyle(
    bold: bold,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#0F172A'),
    backgroundColorHex: bgHex != null
        ? ExcelColor.fromHexString(bgHex)
        : ExcelColor.none,
    horizontalAlign: HorizontalAlign.Right,
    verticalAlign: VerticalAlign.Center,
    numberFormat: NumFormat.custom(formatCode: '₹#,##0.00'),
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle _cellPct({bool bold = false, String? bgHex}) => CellStyle(
    bold: bold,
    fontSize: 10,
    fontColorHex: ExcelColor.fromHexString('#0F172A'),
    backgroundColorHex: bgHex != null
        ? ExcelColor.fromHexString(bgHex)
        : ExcelColor.none,
    horizontalAlign: HorizontalAlign.Right,
    verticalAlign: VerticalAlign.Center,
    numberFormat: NumFormat.custom(formatCode: '0.00"%"'),
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
  );

  CellStyle _cellDate({String formatCode = 'dd-mmm-yyyy', String? bgHex}) =>
      CellStyle(
        fontSize: 10,
        fontColorHex: ExcelColor.fromHexString('#0F172A'),
        backgroundColorHex: bgHex != null
            ? ExcelColor.fromHexString(bgHex)
            : ExcelColor.none,
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
        numberFormat: NumFormat.custom(formatCode: formatCode),
        leftBorder: _thinBorder,
        rightBorder: _thinBorder,
        topBorder: _thinBorder,
        bottomBorder: _thinBorder,
      );

  Future<void> _exportStyledTemplateExcel(
      BuildContext context, {
        required List<ProductModel> products,
        required List<StockTransactionModel> txns,
      }) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      final now = DateTime.now();
      final excel = Excel.createExcel();
      excel.rename('Sheet1', 'Executive Summary');

      final execSheet = excel['Executive Summary'];
      final prodSheet = excel['Product Master'];
      final ledgerSheet = excel['Stock Ledger & Issues'];
      final whSheet = excel['Warehouses & Bins'];
      final catSheet = excel['Categories'];

      final List<ProductModel> orderedProducts = List<ProductModel>.from(
        products,
      )..sort((a, b) {
        final c = a.category.toLowerCase().compareTo(
          b.category.toLowerCase(),
        );
        if (c != 0) return c;
        final s = a.subCategory.toLowerCase().compareTo(
          b.subCategory.toLowerCase(),
        );
        if (s != 0) return s;
        return a.productName.toLowerCase().compareTo(
          b.productName.toLowerCase(),
        );
      });

      final List<StockTransactionModel> orderedTxns =
      List<StockTransactionModel>.from(txns)
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

      final List<WarehouseModel> whList = _selectedWarehouse == 'All'
          ? _service.warehouses
          : _service.warehouses
          .where(
            (w) =>
        w.name.toLowerCase() == _selectedWarehouse.toLowerCase(),
      )
          .toList();

      final List<CategoryModel> catsToShow = _selectedCategory == 'All'
          ? _service.categories
          : _service.categories
          .where(
            (c) =>
        c.name.toLowerCase() == _selectedCategory.toLowerCase(),
      )
          .toList();

      // SHEET 1: EXECUTIVE SUMMARY
      execSheet.setRowHeight(0, 28);
      execSheet.setRowHeight(1, 22);
      execSheet.setRowHeight(3, 24);
      execSheet.setRowHeight(4, 24);
      execSheet.setRowHeight(21, 24);
      execSheet.setRowHeight(22, 24);

      const execColWidths = <int, double>{
        0: 34,
        1: 18,
        2: 3,
        3: 16,
        4: 13,
        5: 13,
        6: 20,
        7: 13,
        8: 14,
        9: 20,
        10: 24,
        11: 10,
        12: 14,
        13: 20,
        14: 20,
        15: 18,
        16: 12,
      };
      execColWidths.forEach(execSheet.setColumnWidth);

      _mergeAndStyle(
        execSheet,
        0,
        0,
        16,
        0,
        TextCellValue(
          'INVENTORY & STOCK CONSOLIDATED REPORT ($_selectedYear)',
        ),
        _navyTitleStyle,
      );

      _setCell(
        execSheet,
        0,
        1,
        TextCellValue('Report Year'),
        style: _filterLabelStyle,
      );
      _setCell(
        execSheet,
        1,
        1,
        IntCellValue(_selectedYear),
        style: _creamInputRightStyle,
      );
      _setCell(
        execSheet,
        3,
        1,
        TextCellValue('Report Period'),
        style: _filterLabelStyle,
      );
      _setCell(
        execSheet,
        4,
        1,
        TextCellValue(_selectedPeriod),
        style: _creamInputStyle,
      );
      _setCell(
        execSheet,
        6,
        1,
        TextCellValue('Warehouse Filter'),
        style: _filterLabelStyle,
      );
      _setCell(
        execSheet,
        7,
        1,
        TextCellValue(_selectedWarehouse),
        style: _creamInputStyle,
      );
      _setCell(
        execSheet,
        8,
        1,
        TextCellValue('Category Filter'),
        style: _filterLabelStyle,
      );
      _setCell(
        execSheet,
        9,
        1,
        TextCellValue(_selectedCategory),
        style: _creamInputStyle,
      );

      _mergeAndStyle(
        execSheet,
        0,
        3,
        1,
        3,
        TextCellValue('INVENTORY KPIs ($_selectedYear)'),
        _tealSectionStyle,
      );
      _mergeAndStyle(
        execSheet,
        3,
        3,
        10,
        3,
        TextCellValue('MONTH-WISE STOCK MOVEMENT ($_selectedYear)'),
        _tealSectionStyle,
      );

      _setCell(
        execSheet,
        0,
        4,
        TextCellValue('Metric'),
        style: _tableHeaderStyle,
      );
      _setCell(
        execSheet,
        1,
        4,
        TextCellValue('Value'),
        style: _tableHeaderStyle,
      );

      const monthHeaders = [
        'Period',
        'Inward Txns',
        'Inward Qty',
        'Inward Value (INR)',
        'Issue Txns',
        'Outward Qty',
        'Outward Value (INR)',
        'Net Qty',
      ];
      for (int c = 0; c < monthHeaders.length; c++) {
        _setCell(
          execSheet,
          3 + c,
          4,
          TextCellValue(monthHeaders[c]),
          style: _tableHeaderStyle,
        );
      }

      const kpiRows = [
        (5, 'Total Active SKUs', "COUNTA('Product Master'!\$B\$5:\$B\$204)", false),
        (
        6,
        'Closing Stock Units On-Hand',
        "SUM('Product Master'!\$G\$5:\$G\$204)",
        false
        ),
        (
        7,
        'Closing Stock Purchase Valuation (INR)',
        "SUM('Product Master'!\$M\$5:\$M\$204)",
        true
        ),
        (
        8,
        'Total Potential Selling Value (INR)',
        "SUMPRODUCT('Product Master'!\$G\$5:\$G\$204,'Product Master'!\$K\$5:\$K\$204)",
        true
        ),
        (9, 'Estimated Gross Profit (INR)', 'B9-B8', true),
        (
        10,
        'Low Stock SKUs',
        "COUNTIF('Product Master'!\$N\$5:\$N\$204,\"lowStock\")",
        false
        ),
        (
        11,
        'Out of Stock SKUs',
        "COUNTIF('Product Master'!\$N\$5:\$N\$204,\"outOfStock\")",
        false
        ),
        (
        12,
        'GRN Inward Entries',
        "COUNTIF('Stock Ledger & Issues'!\$C\$5:\$C\$504,\"INWARD (GRN)\")",
        false
        ),
        (
        13,
        'GRN Inward Quantity',
        "SUMIFS('Stock Ledger & Issues'!\$H\$5:\$H\$504,'Stock Ledger & Issues'!\$C\$5:\$C\$504,\"INWARD (GRN)\")",
        false
        ),
        (
        14,
        'GRN Inward Value (INR)',
        "SUMIFS('Stock Ledger & Issues'!\$L\$5:\$L\$504,'Stock Ledger & Issues'!\$C\$5:\$C\$504,\"INWARD (GRN)\")",
        true
        ),
        (
        15,
        'Material Issue Entries',
        "COUNTIF('Stock Ledger & Issues'!\$C\$5:\$C\$504,\"ISSUE (OUT)\")",
        false
        ),
        (
        16,
        'Material Issue Quantity',
        "-SUMIFS('Stock Ledger & Issues'!\$H\$5:\$H\$504,'Stock Ledger & Issues'!\$C\$5:\$C\$504,\"ISSUE (OUT)\")",
        false
        ),
        (
        17,
        'Material Issue Value (INR)',
        "SUMIFS('Stock Ledger & Issues'!\$L\$5:\$L\$504,'Stock Ledger & Issues'!\$C\$5:\$C\$504,\"ISSUE (OUT)\")",
        true
        ),
        (18, 'Net Stock Flow Qty (In - Out)', 'B14-B17', false),
      ];

      for (final (rIdx, label, formula, isInr) in kpiRows) {
        _setCell(execSheet, 0, rIdx, TextCellValue(label), style: _cellText());
        _setCell(
          execSheet,
          1,
          rIdx,
          FormulaCellValue(formula),
          style: isInr ? _kpiValInrStyle : _kpiValIntStyle,
        );
      }

      for (int m = 0; m < 12; m++) {
        final rIdx = 5 + m;
        final excelRow = rIdx + 1;
        final bg = m.isEven ? null : '#F8FAFC';
        final dateFormula =
        m == 0 ? 'DATE(\$B\$2,1,1)' : 'EDATE(D${excelRow - 1},1)';

        _setCell(
          execSheet,
          3,
          rIdx,
          FormulaCellValue(dateFormula),
          style: _cellDate(formatCode: 'mmm', bgHex: bg),
        );
        _setCell(
          execSheet,
          4,
          rIdx,
          FormulaCellValue(
            "COUNTIFS('Stock Ledger & Issues'!\$C\$5:\$C\$504,\"INWARD (GRN)\",'Stock Ledger & Issues'!\$B\$5:\$B\$504,\">=\"&D$excelRow,'Stock Ledger & Issues'!\$B\$5:\$B\$504,\"<\"&EDATE(D$excelRow,1))",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          execSheet,
          5,
          rIdx,
          FormulaCellValue(
            "SUMIFS('Stock Ledger & Issues'!\$H\$5:\$H\$504,'Stock Ledger & Issues'!\$C\$5:\$C\$504,\"INWARD (GRN)\",'Stock Ledger & Issues'!\$B\$5:\$B\$504,\">=\"&D$excelRow,'Stock Ledger & Issues'!\$B\$5:\$B\$504,\"<\"&EDATE(D$excelRow,1))",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          execSheet,
          6,
          rIdx,
          FormulaCellValue(
            "SUMIFS('Stock Ledger & Issues'!\$L\$5:\$L\$504,'Stock Ledger & Issues'!\$C\$5:\$C\$504,\"INWARD (GRN)\",'Stock Ledger & Issues'!\$B\$5:\$B\$504,\">=\"&D$excelRow,'Stock Ledger & Issues'!\$B\$5:\$B\$504,\"<\"&EDATE(D$excelRow,1))",
          ),
          style: _cellInr(bgHex: bg),
        );
        _setCell(
          execSheet,
          7,
          rIdx,
          FormulaCellValue(
            "COUNTIFS('Stock Ledger & Issues'!\$C\$5:\$C\$504,\"ISSUE (OUT)\",'Stock Ledger & Issues'!\$B\$5:\$B\$504,\">=\"&D$excelRow,'Stock Ledger & Issues'!\$B\$5:\$B\$504,\"<\"&EDATE(D$excelRow,1))",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          execSheet,
          8,
          rIdx,
          FormulaCellValue(
            "-SUMIFS('Stock Ledger & Issues'!\$H\$5:\$H\$504,'Stock Ledger & Issues'!\$C\$5:\$C\$504,\"ISSUE (OUT)\",'Stock Ledger & Issues'!\$B\$5:\$B\$504,\">=\"&D$excelRow,'Stock Ledger & Issues'!\$B\$5:\$B\$504,\"<\"&EDATE(D$excelRow,1))",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          execSheet,
          9,
          rIdx,
          FormulaCellValue(
            "SUMIFS('Stock Ledger & Issues'!\$L\$5:\$L\$504,'Stock Ledger & Issues'!\$C\$5:\$C\$504,\"ISSUE (OUT)\",'Stock Ledger & Issues'!\$B\$5:\$B\$504,\">=\"&D$excelRow,'Stock Ledger & Issues'!\$B\$5:\$B\$504,\"<\"&EDATE(D$excelRow,1))",
          ),
          style: _cellInr(bgHex: bg),
        );
        _setCell(
          execSheet,
          10,
          rIdx,
          FormulaCellValue('F$excelRow-I$excelRow'),
          style: _cellInt(bold: true, bgHex: bg),
        );
      }

      _mergeAndStyle(
        execSheet,
        0,
        21,
        8,
        21,
        TextCellValue('WAREHOUSE-WISE STOCK SUMMARY'),
        _tealSectionStyle,
      );
      _mergeAndStyle(
        execSheet,
        9,
        21,
        16,
        21,
        TextCellValue('CATEGORY VALUATION & GROSS MARGIN'),
        _tealSectionStyle,
      );

      const whSummaryCols = [
        (0, 'Warehouse Code'),
        (1, 'Warehouse Name'),
        (3, 'Manager'),
        (4, 'Rack Bins'),
        (5, 'Total SKUs'),
        (6, 'Total Qty'),
        (7, 'Total Valuation (INR)'),
        (8, 'Type'),
      ];
      _setCell(execSheet, 2, 22, TextCellValue(''), style: _tableHeaderStyle);
      for (final (cIdx, h) in whSummaryCols) {
        _setCell(
          execSheet,
          cIdx,
          22,
          TextCellValue(h),
          style: _tableHeaderStyle,
        );
      }

      const catSummaryCols = [
        (9, 'Category'),
        (10, 'Sub-Categories'),
        (11, 'SKUs'),
        (12, 'Total Units'),
        (13, 'Purchase Value (INR)'),
        (14, 'Selling Value (INR)'),
        (15, 'Est. Profit (INR)'),
        (16, 'Margin %'),
      ];
      for (final (cIdx, h) in catSummaryCols) {
        _setCell(
          execSheet,
          cIdx,
          22,
          TextCellValue(h),
          style: _tableHeaderStyle,
        );
      }

      for (int i = 0; i < 12; i++) {
        final rIdx = 23 + i;
        final excelRow = rIdx + 1;
        final bg = i.isEven ? null : '#F8FAFC';

        if (i < 10) {
          final whRow = 5 + i;
          _setCell(
            execSheet,
            0,
            rIdx,
            FormulaCellValue(
              "IF('Warehouses & Bins'!B$whRow=\"\",\"\",'Warehouses & Bins'!A$whRow)",
            ),
            style: _cellText(bold: true, bgHex: bg),
          );
          _setCell(
            execSheet,
            1,
            rIdx,
            FormulaCellValue(
              "IF('Warehouses & Bins'!B$whRow=\"\",\"\",'Warehouses & Bins'!B$whRow)",
            ),
            style: _cellText(bgHex: bg),
          );
          _setCell(
            execSheet,
            3,
            rIdx,
            FormulaCellValue(
              "IF('Warehouses & Bins'!B$whRow=\"\",\"\",'Warehouses & Bins'!D$whRow)",
            ),
            style: _cellText(bgHex: bg),
          );
          _setCell(
            execSheet,
            4,
            rIdx,
            FormulaCellValue(
              "IF('Warehouses & Bins'!B$whRow=\"\",\"\",'Warehouses & Bins'!E$whRow)",
            ),
            style: _cellInt(bgHex: bg),
          );
          _setCell(
            execSheet,
            5,
            rIdx,
            FormulaCellValue(
              "IF('Warehouses & Bins'!B$whRow=\"\",\"\",'Warehouses & Bins'!G$whRow)",
            ),
            style: _cellInt(bgHex: bg),
          );
          _setCell(
            execSheet,
            6,
            rIdx,
            FormulaCellValue(
              "IF('Warehouses & Bins'!B$whRow=\"\",\"\",'Warehouses & Bins'!H$whRow)",
            ),
            style: _cellInt(bgHex: bg),
          );
          _setCell(
            execSheet,
            7,
            rIdx,
            FormulaCellValue(
              "IF('Warehouses & Bins'!B$whRow=\"\",\"\",'Warehouses & Bins'!I$whRow)",
            ),
            style: _cellInr(bold: true, bgHex: bg),
          );
          _setCell(
            execSheet,
            8,
            rIdx,
            FormulaCellValue(
              "IF('Warehouses & Bins'!B$whRow=\"\",\"\",'Warehouses & Bins'!C$whRow)",
            ),
            style: _cellText(bgHex: bg),
          );
        }

        final catName = i < catsToShow.length ? catsToShow[i].name : '';
        final catSubs = i < catsToShow.length
            ? _service.getSubCategories(catsToShow[i].name).join(', ')
            : '';

        _setCell(
          execSheet,
          9,
          rIdx,
          TextCellValue(catName),
          style: _creamInputStyle,
        );
        _setCell(
          execSheet,
          10,
          rIdx,
          TextCellValue(catSubs),
          style: _creamInputStyle,
        );
        _setCell(
          execSheet,
          11,
          rIdx,
          FormulaCellValue(
            "IF(J$excelRow=\"\",\"\",COUNTIF('Product Master'!\$C\$5:\$C\$204,J$excelRow))",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          execSheet,
          12,
          rIdx,
          FormulaCellValue(
            "IF(J$excelRow=\"\",\"\",SUMIF('Product Master'!\$C\$5:\$C\$204,J$excelRow,'Product Master'!\$G\$5:\$G\$204))",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          execSheet,
          13,
          rIdx,
          FormulaCellValue(
            "IF(J$excelRow=\"\",\"\",SUMIF('Product Master'!\$C\$5:\$C\$204,J$excelRow,'Product Master'!\$M\$5:\$M\$204))",
          ),
          style: _cellInr(bgHex: bg),
        );
        _setCell(
          execSheet,
          14,
          rIdx,
          FormulaCellValue(
            "IF(J$excelRow=\"\",\"\",SUMPRODUCT(('Product Master'!\$C\$5:\$C\$204=J$excelRow)*('Product Master'!\$G\$5:\$G\$204)*('Product Master'!\$K\$5:\$K\$204)))",
          ),
          style: _cellInr(bgHex: bg),
        );
        _setCell(
          execSheet,
          15,
          rIdx,
          FormulaCellValue('IF(J$excelRow="","",O$excelRow-N$excelRow)'),
          style: _cellInr(bold: true, bgHex: bg),
        );
        _setCell(
          execSheet,
          16,
          rIdx,
          FormulaCellValue(
            'IF(J$excelRow="","",IFERROR(P$excelRow/O$excelRow*100,0))',
          ),
          style: _cellPct(bold: true, bgHex: bg),
        );
      }

      _mergeAndStyle(
        execSheet,
        0,
        35,
        16,
        35,
        TextCellValue(
          'Calendar Year $_selectedYear (01-Jan-$_selectedYear to 31-Dec-$_selectedYear) — Opening Balances carried forward automatically from ${_selectedYear - 1}.',
        ),
        _subtitleStyle,
      );

      // SHEET 2: PRODUCT MASTER
      prodSheet.setRowHeight(0, 26);
      prodSheet.setRowHeight(1, 20);
      prodSheet.setRowHeight(3, 24);

      const prodWidths = <int, double>{
        0: 16,
        1: 30,
        2: 18,
        3: 18,
        4: 22,
        5: 15,
        6: 16,
        7: 8,
        8: 16,
        9: 18,
        10: 18,
        11: 12,
        12: 20,
        13: 14,
      };
      prodWidths.forEach(prodSheet.setColumnWidth);

      _mergeAndStyle(
        prodSheet,
        0,
        0,
        13,
        0,
        TextCellValue(
          'PRODUCT MASTER | INVENTORY ITEM REGISTER ($_selectedYear)',
        ),
        _navyTitleStyle,
      );
      _mergeAndStyle(
        prodSheet,
        0,
        1,
        13,
        1,
        TextCellValue(
          'Closing stock as of 31-Dec-$_selectedYear (carries forward as Opening Balance for ${_selectedYear + 1}).',
        ),
        _subtitleStyle,
      );

      const prodHeaders = [
        'SKU Code',
        'Product Name',
        'Category',
        'Sub-Category',
        'Warehouse',
        'Rack Bin',
        'Closing Stock',
        'UoM',
        'Min Reorder Level',
        'Purchase Price (INR)',
        'Selling Price (INR)',
        'Margin (%)',
        'Stock Valuation (INR)',
        'Status',
      ];
      for (int c = 0; c < prodHeaders.length; c++) {
        _setCell(
          prodSheet,
          c,
          3,
          TextCellValue(prodHeaders[c]),
          style: _tableHeaderStyle,
        );
      }

      final int maxProducts = orderedProducts.length.clamp(0, 200);
      for (int i = 0; i < maxProducts; i++) {
        final p = orderedProducts[i];
        final rIdx = 4 + i;
        final excelRow = rIdx + 1;
        final bg = i.isEven ? null : '#F8FAFC';
        final sub =
        p.subCategory.trim().isEmpty ? 'General' : p.subCategory.trim();
        final closingQty = _getClosingStockForYear(p);

        _setCell(
          prodSheet,
          0,
          rIdx,
          TextCellValue(p.skuCode),
          style: _cellText(bold: true, bgHex: bg),
        );
        _setCell(
          prodSheet,
          1,
          rIdx,
          TextCellValue(p.productName),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          prodSheet,
          2,
          rIdx,
          TextCellValue(p.category),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          prodSheet,
          3,
          rIdx,
          TextCellValue(sub),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          prodSheet,
          4,
          rIdx,
          TextCellValue(p.warehouseName),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          prodSheet,
          5,
          rIdx,
          TextCellValue(p.binCode),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          prodSheet,
          6,
          rIdx,
          IntCellValue(closingQty),
          style: _cellInt(bold: true, bgHex: bg),
        );
        _setCell(
          prodSheet,
          7,
          rIdx,
          TextCellValue(p.uom),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          prodSheet,
          8,
          rIdx,
          IntCellValue(p.minReorderLevel),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          prodSheet,
          9,
          rIdx,
          DoubleCellValue(p.purchasePrice),
          style: _cellInr(bgHex: bg),
        );
        _setCell(
          prodSheet,
          10,
          rIdx,
          DoubleCellValue(p.sellingPrice),
          style: _cellInr(bgHex: bg),
        );
        _setCell(
          prodSheet,
          11,
          rIdx,
          FormulaCellValue(
            'IF(B$excelRow="","",IFERROR((K$excelRow-J$excelRow)/J$excelRow*100,0))',
          ),
          style: _cellPct(bgHex: bg),
        );
        _setCell(
          prodSheet,
          12,
          rIdx,
          FormulaCellValue('IF(B$excelRow="","",G$excelRow*J$excelRow)'),
          style: _cellInr(bold: true, bgHex: bg),
        );
        _setCell(
          prodSheet,
          13,
          rIdx,
          FormulaCellValue(
            'IF(B$excelRow="","",IF(G$excelRow<=0,"outOfStock",IF(G$excelRow<=I$excelRow,"lowStock","inStock")))',
          ),
          style: _cellText(bold: true, bgHex: bg),
        );
      }

      // SHEET 3: STOCK LEDGER & ISSUES
      ledgerSheet.setRowHeight(0, 26);
      ledgerSheet.setRowHeight(1, 20);
      ledgerSheet.setRowHeight(3, 24);

      const ledgerWidths = <int, double>{
        0: 15,
        1: 20,
        2: 16,
        3: 15,
        4: 28,
        5: 20,
        6: 14,
        7: 13,
        8: 8,
        9: 15,
        10: 16,
        11: 18,
        12: 16,
        13: 22,
        14: 18,
        15: 24,
      };
      ledgerWidths.forEach(ledgerSheet.setColumnWidth);

      _mergeAndStyle(
        ledgerSheet,
        0,
        0,
        15,
        0,
        TextCellValue('STOCK LEDGER & MATERIAL ISSUES ($_selectedYear)'),
        _navyTitleStyle,
      );
      _mergeAndStyle(
        ledgerSheet,
        0,
        1,
        15,
        1,
        TextCellValue(
          'Inward quantity is positive; issue quantity is negative. Transaction Value = ABS(Qty Changed) × Unit Cost.',
        ),
        _subtitleStyle,
      );

      const ledgerHeaders = [
        'Txn Code',
        'Date & Time',
        'Movement Type',
        'SKU Code',
        'Product Name',
        'Warehouse',
        'Rack Bin',
        'Qty Changed',
        'UoM',
        'Closing Balance',
        'Unit Cost (INR)',
        'Txn Value (INR)',
        'Ref Doc No',
        'Supplier / Issue Name',
        'Handled By',
        'Remarks',
      ];
      for (int c = 0; c < ledgerHeaders.length; c++) {
        _setCell(
          ledgerSheet,
          c,
          3,
          TextCellValue(ledgerHeaders[c]),
          style: _tableHeaderStyle,
        );
      }

      final int maxTxns = orderedTxns.length.clamp(0, 500);
      for (int i = 0; i < maxTxns; i++) {
        final t = orderedTxns[i];
        final rIdx = 4 + i;
        final excelRow = rIdx + 1;
        final bg = i.isEven ? null : '#F8FAFC';
        final bool isInward =
            t.type == TxnType.inwardGrn || t.quantityChanged > 0;
        final int signedQty = _signedTxnQty(t);

        _setCell(
          ledgerSheet,
          0,
          rIdx,
          TextCellValue(t.txnCode),
          style: _cellText(bold: true, bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          1,
          rIdx,
          _toExcelDateTime(t.timestamp),
          style: _cellDate(formatCode: 'dd-mmm-yyyy hh:mm', bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          2,
          rIdx,
          TextCellValue(isInward ? 'INWARD (GRN)' : 'ISSUE (OUT)'),
          style: _cellText(bold: true, bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          3,
          rIdx,
          TextCellValue(t.skuCode),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          4,
          rIdx,
          TextCellValue(t.productName),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          5,
          rIdx,
          TextCellValue(t.warehouseName),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          6,
          rIdx,
          TextCellValue(t.binCode),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          7,
          rIdx,
          IntCellValue(signedQty),
          style: _cellInt(bold: true, bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          8,
          rIdx,
          TextCellValue(t.uom),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          9,
          rIdx,
          IntCellValue(t.runningBalance),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          10,
          rIdx,
          DoubleCellValue(t.unitCost),
          style: _cellInr(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          11,
          rIdx,
          FormulaCellValue('IF(A$excelRow="","",ABS(H$excelRow)*K$excelRow)'),
          style: _cellInr(bold: true, bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          12,
          rIdx,
          TextCellValue(t.referenceDocNo),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          13,
          rIdx,
          TextCellValue(t.supplierOrDept),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          14,
          rIdx,
          TextCellValue(t.requestedBy),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          ledgerSheet,
          15,
          rIdx,
          TextCellValue(t.remarks),
          style: _cellText(bgHex: bg),
        );
      }

      // SHEET 4: WAREHOUSES & BINS
      whSheet.setRowHeight(0, 26);
      whSheet.setRowHeight(1, 20);
      whSheet.setRowHeight(3, 24);

      const whWidths = <int, double>{
        0: 16,
        1: 24,
        2: 26,
        3: 18,
        4: 16,
        5: 34,
        6: 12,
        7: 16,
        8: 22,
      };
      whWidths.forEach(whSheet.setColumnWidth);

      _mergeAndStyle(
        whSheet,
        0,
        0,
        8,
        0,
        TextCellValue('WAREHOUSES & BINS REGISTER ($_selectedYear)'),
        _navyTitleStyle,
      );
      _mergeAndStyle(
        whSheet,
        0,
        1,
        8,
        1,
        TextCellValue(
          'SKU count, closing stock quantity and valuation auto-link to Product Master.',
        ),
        _subtitleStyle,
      );

      const whHeaders = [
        'Warehouse Code',
        'Warehouse Name',
        'Type',
        'Manager',
        'Active Rack Bins',
        'Bin Codes',
        'Total SKUs',
        'Total Stock Qty',
        'Total Valuation (INR)',
      ];
      for (int c = 0; c < whHeaders.length; c++) {
        _setCell(
          whSheet,
          c,
          3,
          TextCellValue(whHeaders[c]),
          style: _tableHeaderStyle,
        );
      }

      final int maxWh = whList.length.clamp(0, 100);
      for (int i = 0; i < maxWh; i++) {
        final wh = whList[i];
        final rIdx = 4 + i;
        final excelRow = rIdx + 1;
        final bg = i.isEven ? null : '#F8FAFC';
        final String binCodes = wh.bins.map((b) => b.fullBinCode).join(', ');

        _setCell(
          whSheet,
          0,
          rIdx,
          TextCellValue(wh.warehouseCode),
          style: _cellText(bold: true, bgHex: bg),
        );
        _setCell(
          whSheet,
          1,
          rIdx,
          TextCellValue(wh.name),
          style: _cellText(bold: true, bgHex: bg),
        );
        _setCell(
          whSheet,
          2,
          rIdx,
          TextCellValue(wh.type),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          whSheet,
          3,
          rIdx,
          TextCellValue(wh.managerName),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          whSheet,
          4,
          rIdx,
          FormulaCellValue(
            'IF(B$excelRow="","",IF(F$excelRow="",0,LEN(F$excelRow)-LEN(SUBSTITUTE(F$excelRow,",",""))+1))',
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          whSheet,
          5,
          rIdx,
          TextCellValue(binCodes),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          whSheet,
          6,
          rIdx,
          FormulaCellValue(
            "IF(B$excelRow=\"\",\"\",COUNTIF('Product Master'!\$E\$5:\$E\$204,B$excelRow))",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          whSheet,
          7,
          rIdx,
          FormulaCellValue(
            "IF(B$excelRow=\"\",\"\",SUMIF('Product Master'!\$E\$5:\$E\$204,B$excelRow,'Product Master'!\$G\$5:\$G\$204))",
          ),
          style: _cellInt(bold: true, bgHex: bg),
        );
        _setCell(
          whSheet,
          8,
          rIdx,
          FormulaCellValue(
            "IF(B$excelRow=\"\",\"\",SUMIF('Product Master'!\$E\$5:\$E\$204,B$excelRow,'Product Master'!\$M\$5:\$M\$204))",
          ),
          style: _cellInr(bold: true, bgHex: bg),
        );
      }

      // SHEET 5: CATEGORIES
      catSheet.setRowHeight(0, 26);
      catSheet.setRowHeight(1, 22);
      catSheet.setRowHeight(2, 22);
      catSheet.setRowHeight(3, 24);

      catSheet.setColumnWidth(0, 8);
      catSheet.setColumnWidth(1, 18);
      catSheet.setColumnWidth(2, 18);
      catSheet.setColumnWidth(3, 30);
      catSheet.setColumnWidth(4, 10);
      catSheet.setColumnWidth(5, 3);

      _mergeAndStyle(
        catSheet,
        0,
        0,
        4,
        0,
        TextCellValue('LIFE PRO CATEGORY STOCK REGISTER ($_selectedYear)'),
        _navyTitleStyle,
      );
      _mergeAndStyle(
        catSheet,
        0,
        1,
        4,
        1,
        TextCellValue(
          'Opening carried forward from ${_selectedYear - 1}. Closing carries forward to ${_selectedYear + 1}.',
        ),
        _subtitleStyle,
      );

      const idxHeaders = [
        'Sr.#',
        'Category',
        'Sub-Category',
        'Description',
        'Page #',
      ];
      for (int c = 0; c < idxHeaders.length; c++) {
        _setCell(
          catSheet,
          c,
          2,
          TextCellValue(idxHeaders[c]),
          style: _tableHeaderStyle,
        );
      }

      for (int i = 0; i < maxProducts; i++) {
        final rIdx = 3 + i;
        final prodRow = 5 + i;
        final sr = i + 1;
        final bg = i.isEven ? null : '#F8FAFC';

        _setCell(
          catSheet,
          0,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",$sr)",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          catSheet,
          1,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",'Product Master'!\$C\$$prodRow)",
          ),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          catSheet,
          2,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",'Product Master'!\$D\$$prodRow)",
          ),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          catSheet,
          3,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",'Product Master'!\$B\$$prodRow)",
          ),
          style: _cellText(bold: true, bgHex: bg),
        );
        _setCell(
          catSheet,
          4,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",$sr)",
          ),
          style: _cellInt(bold: true, bgHex: bg),
        );
      }

      final int closeTitleRow = 3 + maxProducts + 2;
      final int closeHeaderRow = closeTitleRow + 1;
      final int closeDataStart = closeHeaderRow + 1;

      _mergeAndStyle(
        catSheet,
        0,
        closeTitleRow,
        4,
        closeTitleRow,
        TextCellValue('CLOSING STOCK VALUE ($_selectedYear)'),
        _tealSectionStyle,
      );

      const closeHeaders = [
        'Sr.#',
        'Category',
        'Sub-Category',
        'Closing Value (INR)',
        'Page #',
      ];
      for (int c = 0; c < closeHeaders.length; c++) {
        _setCell(
          catSheet,
          c,
          closeHeaderRow,
          TextCellValue(closeHeaders[c]),
          style: _tableHeaderStyle,
        );
      }

      for (int i = 0; i < maxProducts; i++) {
        final rIdx = closeDataStart + i;
        final prodRow = 5 + i;
        final sr = i + 1;
        final bg = i.isEven ? null : '#F8FAFC';

        _setCell(
          catSheet,
          0,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",$sr)",
          ),
          style: _cellInt(bgHex: bg),
        );
        _setCell(
          catSheet,
          1,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",'Product Master'!\$C\$$prodRow)",
          ),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          catSheet,
          2,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",'Product Master'!\$D\$$prodRow)",
          ),
          style: _cellText(bgHex: bg),
        );
        _setCell(
          catSheet,
          3,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",'Product Master'!\$M\$$prodRow)",
          ),
          style: _cellInr(bold: true, bgHex: bg),
        );
        _setCell(
          catSheet,
          4,
          rIdx,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",$sr)",
          ),
          style: _cellInt(bgHex: bg),
        );
      }

      final int totalRowIdx = closeDataStart + maxProducts;
      final int sumStartExcel = closeDataStart + 1;
      final int sumEndExcel = closeDataStart + maxProducts;
      _setCell(
        catSheet,
        0,
        totalRowIdx,
        TextCellValue('TOTAL'),
        style: _filterLabelStyle,
      );
      _styleRange(catSheet, 1, totalRowIdx, 2, totalRowIdx, _filterLabelStyle);
      _setCell(
        catSheet,
        3,
        totalRowIdx,
        maxProducts > 0
            ? FormulaCellValue('SUM(D$sumStartExcel:D$sumEndExcel)')
            : DoubleCellValue(0),
        style: _kpiValInrStyle,
      );
      _setCell(
        catSheet,
        4,
        totalRowIdx,
        TextCellValue(''),
        style: _filterLabelStyle,
      );

      final int maxPages = maxProducts.clamp(0, 26);
      for (int pIdx = 0; pIdx < maxPages; pIdx++) {
        final item = orderedProducts[pIdx];
        final int baseCol = 6 + (pIdx * 9);
        final int pageNo = pIdx + 1;
        final int prodRow = 5 + pIdx;

        catSheet.setColumnWidth(baseCol + 0, 14);
        catSheet.setColumnWidth(baseCol + 1, 26);
        catSheet.setColumnWidth(baseCol + 2, 16);
        catSheet.setColumnWidth(baseCol + 3, 13);
        catSheet.setColumnWidth(baseCol + 4, 11);
        catSheet.setColumnWidth(baseCol + 5, 11);
        catSheet.setColumnWidth(baseCol + 6, 12);
        catSheet.setColumnWidth(baseCol + 7, 16);
        catSheet.setColumnWidth(baseCol + 8, 3);

        _mergeAndStyle(
          catSheet,
          baseCol,
          0,
          baseCol + 7,
          0,
          TextCellValue('Page-$pageNo ($_selectedYear)'),
          _tealSectionStyle,
        );

        _mergeAndStyle(
          catSheet,
          baseCol,
          1,
          baseCol + 1,
          1,
          TextCellValue('Name of Article'),
          _filterLabelStyle,
        );
        _mergeAndStyle(
          catSheet,
          baseCol + 2,
          1,
          baseCol + 7,
          1,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",'Product Master'!\$B\$$prodRow)",
          ),
          _creamInputStyle,
        );

        _mergeAndStyle(
          catSheet,
          baseCol,
          2,
          baseCol + 1,
          2,
          TextCellValue('Location'),
          _filterLabelStyle,
        );
        _mergeAndStyle(
          catSheet,
          baseCol + 2,
          2,
          baseCol + 7,
          2,
          FormulaCellValue(
            "IF('Product Master'!\$B\$$prodRow=\"\",\"\",'Product Master'!\$E\$$prodRow&\" / \"&'Product Master'!\$F\$$prodRow)",
          ),
          _creamInputStyle,
        );

        const pageHeaders = [
          'Date',
          'Particulars',
          'Voucher/Bill No.',
          'Rate',
          'Receipt',
          'Issued',
          'Balance',
          'Value',
        ];
        for (int c = 0; c < pageHeaders.length; c++) {
          _setCell(
            catSheet,
            baseCol + c,
            3,
            TextCellValue(pageHeaders[c]),
            style: _tableHeaderStyle,
          );
        }

        final String rateCol = _colLetter(baseCol + 3);
        final String recCol = _colLetter(baseCol + 4);
        final String issCol = _colLetter(baseCol + 5);
        final String balCol = _colLetter(baseCol + 6);

        final int openingQty = _getOpeningStockForYear(item);

        const int openRowIdx = 4;
        const int openExcelRow = 5;
        _setCell(
          catSheet,
          baseCol + 0,
          openRowIdx,
          _toExcelDateTime(_selectedYearStart),
          style: _cellDate(bgHex: '#E6F4F1'),
        );
        _setCell(
          catSheet,
          baseCol + 1,
          openRowIdx,
          TextCellValue('Opening Balance (B/F ${_selectedYear - 1})'),
          style: _cellText(bold: true, bgHex: '#E6F4F1'),
        );
        _setCell(
          catSheet,
          baseCol + 2,
          openRowIdx,
          TextCellValue('B/F-${_selectedYear - 1}'),
          style: _cellText(bgHex: '#E6F4F1'),
        );
        _setCell(
          catSheet,
          baseCol + 3,
          openRowIdx,
          DoubleCellValue(item.purchasePrice),
          style: _cellInr(bgHex: '#E6F4F1'),
        );
        _setCell(
          catSheet,
          baseCol + 4,
          openRowIdx,
          IntCellValue(openingQty),
          style: _cellInt(bold: true, bgHex: '#E6F4F1'),
        );
        _setCell(
          catSheet,
          baseCol + 5,
          openRowIdx,
          IntCellValue(0),
          style: _cellInt(bgHex: '#E6F4F1'),
        );
        _setCell(
          catSheet,
          baseCol + 6,
          openRowIdx,
          FormulaCellValue('$recCol$openExcelRow-$issCol$openExcelRow'),
          style: _cellInt(bold: true, bgHex: '#E6F4F1'),
        );
        _setCell(
          catSheet,
          baseCol + 7,
          openRowIdx,
          FormulaCellValue('$balCol$openExcelRow*$rateCol$openExcelRow'),
          style: _cellInr(bold: true, bgHex: '#E6F4F1'),
        );

        final itemTxns =
        orderedTxns.where((t) => _matchesProduct(t, item)).toList();

        final int maxRows = itemTxns.length.clamp(0, 40);
        for (int r = 0; r < maxRows; r++) {
          final t = itemTxns[r];
          final int rowIdx = 5 + r;
          final int excelRow = rowIdx + 1;
          final bg = r.isEven ? null : '#F8FAFC';
          final bool isInward =
              t.type == TxnType.inwardGrn || t.quantityChanged > 0;
          final int qtyAbs = t.quantityChanged.abs();

          _setCell(
            catSheet,
            baseCol + 0,
            rowIdx,
            _toExcelDateTime(t.timestamp),
            style: _cellDate(bgHex: bg),
          );
          _setCell(
            catSheet,
            baseCol + 1,
            rowIdx,
            TextCellValue(
              t.supplierOrDept.isNotEmpty
                  ? t.supplierOrDept
                  : (isInward ? 'Purchase' : 'Material Issue'),
            ),
            style: _cellText(bgHex: bg),
          );
          _setCell(
            catSheet,
            baseCol + 2,
            rowIdx,
            TextCellValue(
              t.referenceDocNo.isNotEmpty ? t.referenceDocNo : '-',
            ),
            style: _cellText(bgHex: bg),
          );
          _setCell(
            catSheet,
            baseCol + 3,
            rowIdx,
            DoubleCellValue(t.unitCost),
            style: _cellInr(bgHex: bg),
          );
          _setCell(
            catSheet,
            baseCol + 4,
            rowIdx,
            IntCellValue(isInward ? qtyAbs : 0),
            style: _cellInt(bgHex: bg),
          );
          _setCell(
            catSheet,
            baseCol + 5,
            rowIdx,
            IntCellValue(isInward ? 0 : qtyAbs),
            style: _cellInt(bgHex: bg),
          );
          _setCell(
            catSheet,
            baseCol + 6,
            rowIdx,
            FormulaCellValue(
              '$balCol${excelRow - 1}+$recCol$excelRow-$issCol$excelRow',
            ),
            style: _cellInt(bold: true, bgHex: bg),
          );
          _setCell(
            catSheet,
            baseCol + 7,
            rowIdx,
            FormulaCellValue('$balCol$excelRow*$rateCol$excelRow'),
            style: _cellInr(bold: true, bgHex: bg),
          );
        }
      }

      final dateTag =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final fileName =
          'ERP_Inventory_Report_${_selectedYear}_${_selectedPeriod.replaceAll(' ', '_')}_$dateTag.xlsx';

      final bytes = excel.save(fileName: fileName);

      if (mounted) {
        setState(() => _isExporting = false);
      }

      if (!context.mounted) return;
      await ErpConfirmPopup.show(
        context,
        title: 'Excel Exported Successfully!',
        message: kIsWeb
            ? 'Your $_selectedYear consolidated inventory workbook has been downloaded (Carry-Forward Active).'
            : 'Excel generated (${bytes?.length ?? 0} bytes). Run in Chrome Web for instant browser download.',
        isSuccess: true,
        details: {
          'File Name': fileName,
          'Report Year': '$_selectedYear',
          'Period': _selectedPeriod,
          'Warehouse': _selectedWarehouse,
          'Category': _selectedCategory,
          'Included': '${products.length} SKUs • ${txns.length} Txns',
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isExporting = false);
      }
      if (!context.mounted) return;
      await ErpConfirmPopup.show(
        context,
        title: 'Excel Export Failed',
        message: e.toString().replaceFirst('Exception: ', ''),
        isSuccess: false,
      );
    } finally {
      if (mounted && _isExporting) {
        setState(() => _isExporting = false);
      }
    }
  }

  // ==========================================================================
  // RESPONSIVE REPORT BUILDER & LIVE 5-SHEET WORKBOOK PREVIEW UI
  // ==========================================================================
  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;
    final products = _getFilteredProducts();
    final txns = _getFilteredTransactions(products);
    final periodBuckets = _buildPeriodBuckets(txns);
    final yearOptions = _getYearOptions();

    final orderedProducts = List<ProductModel>.from(products)
      ..sort((a, b) {
        final c = a.category.toLowerCase().compareTo(b.category.toLowerCase());
        if (c != 0) return c;
        return a.productName.toLowerCase().compareTo(
          b.productName.toLowerCase(),
        );
      });

    final orderedTxns = List<StockTransactionModel>.from(txns)
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    final double totalOpeningVal = products.fold(
      0.0,
          (s, p) => s + (_getOpeningStockForYear(p) * p.purchasePrice),
    );
    final double totalClosingVal = products.fold(
      0.0,
          (s, p) => s + (_getClosingStockForYear(p) * p.purchasePrice),
    );
    final int totalOpeningUnits = products.fold(
      0,
          (s, p) => s + _getOpeningStockForYear(p),
    );
    final int totalClosingUnits = products.fold(
      0,
          (s, p) => s + _getClosingStockForYear(p),
    );

    final inwardTxns =
    txns.where((t) => t.type == TxnType.inwardGrn).toList();
    final outwardTxns =
    txns.where((t) => t.type == TxnType.materialIssue).toList();

    final int inQty =
    inwardTxns.fold(0, (s, t) => s + t.quantityChanged.abs());
    final double inVal = inwardTxns.fold(
      0.0,
          (s, t) => s + (t.quantityChanged.abs() * t.unitCost),
    );
    final int outQty =
    outwardTxns.fold(0, (s, t) => s + t.quantityChanged.abs());
    final double outVal = outwardTxns.fold(
      0.0,
          (s, t) => s + (t.quantityChanged.abs() * t.unitCost),
    );

    final warehouseOptions = <String>{
      'All',
      ..._service.warehouses.map((w) => w.name),
    }.toList();

    final categoryOptions = <String>{
      'All',
      ..._service.categoryNames,
    }.toList();

    final subCategoryOptions = <String>{
      'All',
      if (_selectedCategory != 'All')
        ..._service.getSubCategories(_selectedCategory),
    }.toList();

    if (!subCategoryOptions.contains(_selectedSubCategory)) {
      _selectedSubCategory = 'All';
    }

    final now = DateTime.now();
    final dateTag =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final previewFileName =
        'ERP_Inventory_Report_${_selectedYear}_${_selectedPeriod.replaceAll(' ', '_')}_$dateTag.xlsx';

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isDesktopSplit = constraints.maxWidth >= 1040;
        final bool isMobile = constraints.maxWidth < 680;

        final Widget leftConfigColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildReportConfigCard(
              palette: palette,
              yearOptions: yearOptions,
              categoryOptions: categoryOptions,
              subCategoryOptions: subCategoryOptions,
              warehouseOptions: warehouseOptions,
              isMobile: isMobile,
            ),
            const SizedBox(height: 14),
            _buildExportPackageCard(
              context: context,
              palette: palette,
              fileName: previewFileName,
              products: products,
              txns: txns,
              isMobile: isMobile,
            ),
          ],
        );

        final Widget rightPreviewColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildReconciliationStrip(
              palette: palette,
              openingUnits: totalOpeningUnits,
              openingVal: totalOpeningVal,
              inQty: inQty,
              inVal: inVal,
              outQty: outQty,
              outVal: outVal,
              closingUnits: totalClosingUnits,
              closingVal: totalClosingVal,
              isMobile: isMobile,
            ),
            const SizedBox(height: 14),
            _buildLiveWorkbookPreviewCard(
              palette: palette,
              orderedProducts: orderedProducts,
              orderedTxns: orderedTxns,
              periodBuckets: periodBuckets,
              totalClosingVal: totalClosingVal,
              isMobile: isMobile,
            ),
          ],
        );

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 12 : 22),
          child: isDesktopSplit
              ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 345, child: leftConfigColumn),
              const SizedBox(width: 20),
              Expanded(child: rightPreviewColumn),
            ],
          )
              : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              leftConfigColumn,
              const SizedBox(height: 14),
              rightPreviewColumn,
            ],
          ),
        );
      },
    );
  }

  // ==========================================================================
  // LEFT PANEL 1: REPORT PARAMETERS & SCOPE BUILDER
  // ==========================================================================
  Widget _buildReportConfigCard({
    required InvPalette palette,
    required List<int> yearOptions,
    required List<String> categoryOptions,
    required List<String> subCategoryOptions,
    required List<String> warehouseOptions,
    required bool isMobile,
  }) {
    final bool hasCustomFilters = _selectedCategory != 'All' ||
        _selectedSubCategory != 'All' ||
        _selectedWarehouse != 'All' ||
        _selectedPeriod != 'Yearly' ||
        _selectedYear != DateTime.now().year;

    return BentoCard(
      palette: palette,
      padding: EdgeInsets.all(isMobile ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: InvPalette.primaryIndigo.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: InvPalette.primaryIndigo,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Report Configuration',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      'Calendar Year 01 Jan – 31 Dec',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasCustomFilters)
                TextButton(
                  onPressed: () => setState(() {
                    _selectedYear = DateTime.now().year;
                    _selectedPeriod = 'Yearly';
                    _selectedCategory = 'All';
                    _selectedSubCategory = 'All';
                    _selectedWarehouse = 'All';
                  }),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 30),
                  ),
                  child: const Text(
                    'Reset',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _buildFieldLabel(palette, 'REPORT YEAR (CALENDAR)'),
          const SizedBox(height: 6),
          _buildFullWidthDropdown(
            palette: palette,
            icon: Icons.calendar_today_outlined,
            value: '$_selectedYear',
            options: yearOptions.map((y) => '$y').toList(),
            displayBuilder: (val) => isMobile
                ? 'Year $val (Jan – Dec)'
                : 'Year $val  (01 Jan $val – 31 Dec $val)',
            onChanged: (val) {
              final parsed = int.tryParse(val ?? '');
              if (parsed != null) {
                setState(() {
                  _selectedYear = parsed;
                  if (parsed != DateTime.now().year &&
                      _selectedPeriod != 'Yearly' &&
                      _selectedPeriod != 'All Time') {
                    _selectedPeriod = 'Yearly';
                  }
                });
              }
            },
          ),
          const SizedBox(height: 12),
          _buildFieldLabel(palette, 'REPORTING PERIOD'),
          const SizedBox(height: 7),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: _periods.map((period) {
              final isSelected = _selectedPeriod == period;
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _selectedPeriod = period),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? InvPalette.primaryIndigo
                        : palette.cardElevated,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? InvPalette.primaryIndigo
                          : palette.border,
                    ),
                  ),
                  child: Text(
                    period,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? Colors.white : palette.textSecondary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          _buildFieldLabel(palette, 'CATEGORY FILTER'),
          const SizedBox(height: 6),
          _buildFullWidthDropdown(
            palette: palette,
            icon: Icons.category_outlined,
            value: categoryOptions.contains(_selectedCategory)
                ? _selectedCategory
                : 'All',
            options: categoryOptions,
            displayBuilder: (v) => v == 'All' ? 'All Categories' : v,
            onChanged: (val) => setState(() {
              _selectedCategory = val ?? 'All';
              _selectedSubCategory = 'All';
            }),
          ),
          if (_selectedCategory != 'All') ...[
            const SizedBox(height: 10),
            _buildFieldLabel(palette, 'SUB-CATEGORY'),
            const SizedBox(height: 6),
            _buildFullWidthDropdown(
              palette: palette,
              icon: Icons.subdirectory_arrow_right_rounded,
              value: _selectedSubCategory,
              options: subCategoryOptions,
              displayBuilder: (v) => v == 'All' ? 'All Sub-Categories' : v,
              onChanged: (val) =>
                  setState(() => _selectedSubCategory = val ?? 'All'),
            ),
          ],
          const SizedBox(height: 10),
          _buildFieldLabel(palette, 'WAREHOUSE / GODOWN'),
          const SizedBox(height: 6),
          _buildFullWidthDropdown(
            palette: palette,
            icon: Icons.warehouse_outlined,
            value: warehouseOptions.contains(_selectedWarehouse)
                ? _selectedWarehouse
                : 'All',
            options: warehouseOptions,
            displayBuilder: (v) => v == 'All' ? 'All Warehouses' : v,
            onChanged: (val) =>
                setState(() => _selectedWarehouse = val ?? 'All'),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // LEFT PANEL 2: EXCEL WORKBOOK EXPORT PACKAGE & 5-SHEET CHECKLIST
  // ==========================================================================
  Widget _buildExportPackageCard({
    required BuildContext context,
    required InvPalette palette,
    required String fileName,
    required List<ProductModel> products,
    required List<StockTransactionModel> txns,
    required bool isMobile,
  }) {
    final whCount = _selectedWarehouse == 'All'
        ? _service.warehouses.length
        : _service.warehouses
        .where(
          (w) => w.name.toLowerCase() == _selectedWarehouse.toLowerCase(),
    )
        .length;

    final sheetItems = [
      ('Executive Summary', 'KPIs & Jan–Dec'),
      ('Product Master', '${products.length} SKUs'),
      ('Stock Ledger & Issues', '${txns.length} Txns'),
      ('Warehouses & Bins', '$whCount Stores'),
      (
      'Categories Register',
      'B/F ${_selectedYear - 1} • P1–${products.length.clamp(0, 26)}'
      ),
    ];

    return BentoCard(
      palette: palette,
      topStripeColor: InvPalette.emeraldText,
      padding: EdgeInsets.all(isMobile ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: palette.emeraldPillBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.table_view_rounded,
                  size: 19,
                  color: palette.emeraldPillText,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Excel Workbook Export',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      '5-Sheet Styled Template (.xlsx)',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.insert_drive_file_outlined,
                  size: 15,
                  color: palette.emeraldPillText,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    fileName,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildFieldLabel(
            palette,
            'INCLUDED WORKBOOK SHEETS (TAP TO PREVIEW)',
          ),
          const SizedBox(height: 8),
          ...List.generate(sheetItems.length, (idx) {
            final (title, meta) = sheetItems[idx];
            final isSelected = _activePreviewSheet == idx;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _activePreviewSheet = idx),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? InvPalette.primaryIndigo.withValues(alpha: 0.08)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? InvPalette.primaryIndigo.withValues(alpha: 0.35)
                          : palette.border.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 15,
                        color: isSelected
                            ? InvPalette.primaryIndigo
                            : palette.emeraldPillText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? InvPalette.primaryIndigo
                                : palette.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        meta,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _isExporting
                ? null
                : () => _exportStyledTemplateExcel(
              context,
              products: products,
              txns: txns,
            ),
            icon: _isExporting
                ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : const Icon(Icons.download_rounded, size: 19),
            label: Text(
              _isExporting
                  ? 'Building Excel Workbook...'
                  : 'Download $_selectedYear Excel (.xlsx)',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: InvPalette.emeraldText,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // RIGHT PANEL 1: ACCOUNTING-STYLE YEAR CARRY-FORWARD RECONCILIATION STRIP
  // ==========================================================================
  Widget _buildReconciliationStrip({
    required InvPalette palette,
    required int openingUnits,
    required double openingVal,
    required int inQty,
    required double inVal,
    required int outQty,
    required double outVal,
    required int closingUnits,
    required double closingVal,
    required bool isMobile,
  }) {
    return BentoCard(
      palette: palette,
      padding: EdgeInsets.all(isMobile ? 14 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    size: 17,
                    color: InvPalette.primaryIndigo,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      '$_selectedYear Reconciliation Statement',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: palette.emeraldPillBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'B/F ${_selectedYear - 1} → C/F ${_selectedYear + 1}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: palette.emeraldPillText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              final int cols = box.maxWidth < 560 ? 2 : 4;
              const double gap = 10.0;
              final double itemW = (box.maxWidth - (gap * (cols - 1))) / cols;

              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  SizedBox(
                    width: itemW,
                    child: _buildStatementBox(
                      palette: palette,
                      stepLabel: 'OPENING B/F (${_selectedYear - 1})',
                      amount: InvFormatters.formatInrFull(openingVal),
                      units: '$openingUnits Units',
                      accentColor: palette.textSecondary,
                    ),
                  ),
                  SizedBox(
                    width: itemW,
                    child: _buildStatementBox(
                      palette: palette,
                      stepLabel: '+ GRN INWARD',
                      amount: '+${InvFormatters.formatInrFull(inVal)}',
                      units: '+$inQty Units',
                      accentColor: palette.emeraldPillText,
                    ),
                  ),
                  SizedBox(
                    width: itemW,
                    child: _buildStatementBox(
                      palette: palette,
                      stepLabel: '- MATERIAL ISSUE',
                      amount: '-${InvFormatters.formatInrFull(outVal)}',
                      units: '-$outQty Units',
                      accentColor: palette.rosePillText,
                    ),
                  ),
                  SizedBox(
                    width: itemW,
                    child: _buildStatementBox(
                      palette: palette,
                      stepLabel: '= CLOSING ($_selectedYear)',
                      amount: InvFormatters.formatInrFull(closingVal),
                      units: '$closingUnits Units',
                      accentColor: InvPalette.primaryIndigo,
                      highlight: true,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatementBox({
    required InvPalette palette,
    required String stepLabel,
    required String amount,
    required String units,
    required Color accentColor,
    bool highlight = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: highlight
            ? InvPalette.primaryIndigo.withValues(alpha: 0.07)
            : palette.cardElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? InvPalette.primaryIndigo.withValues(alpha: 0.35)
              : palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            stepLabel,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
              color: palette.textMuted,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              amount,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: accentColor,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            units,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // RIGHT PANEL 2: LIVE 5-SHEET WORKBOOK PREVIEWER (FIXED 10-ROW SCROLL VIEW)
  // ==========================================================================
  Widget _buildLiveWorkbookPreviewCard({
    required InvPalette palette,
    required List<ProductModel> orderedProducts,
    required List<StockTransactionModel> orderedTxns,
    required List<_PeriodBucket> periodBuckets,
    required double totalClosingVal,
    required bool isMobile,
  }) {
    const sheetTabs = [
      (0, 'Executive Summary', Icons.summarize_outlined),
      (1, 'Product Master', Icons.inventory_2_outlined),
      (2, 'Stock Ledger', Icons.swap_horiz_rounded),
      (3, 'Warehouses', Icons.warehouse_outlined),
      (4, 'Categories B/F', Icons.menu_book_outlined),
    ];

    return BentoCard(
      palette: palette,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(
              isMobile ? 14 : 16,
              14,
              isMobile ? 14 : 16,
              12,
            ),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(13),
              ),
              border: Border(bottom: BorderSide(color: palette.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Live Workbook Sheet Preview',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      'Matches exported .xlsx exactly',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: sheetTabs.map((tab) {
                      final (idx, label, icon) = tab;
                      final isSelected = _activePreviewSheet == idx;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () =>
                              setState(() => _activePreviewSheet = idx),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7.5,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? InvPalette.primaryIndigo
                                  : palette.cardBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? InvPalette.primaryIndigo
                                    : palette.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  icon,
                                  size: 14,
                                  color: isSelected
                                      ? Colors.white
                                      : palette.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : palette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 16),
            child: switch (_activePreviewSheet) {
              0 => _buildSheet1ExecutivePreview(
                palette,
                periodBuckets,
                isMobile,
              ),
              1 => _buildSheet2ProductPreview(
                palette,
                orderedProducts,
                isMobile,
              ),
              2 => _buildSheet3LedgerPreview(
                palette,
                orderedTxns,
                isMobile,
              ),
              3 => _buildSheet4WarehousePreview(
                palette,
                orderedProducts,
                isMobile,
              ),
              _ => _buildSheet5CategoriesPreview(
                palette,
                orderedProducts,
                orderedTxns,
                totalClosingVal,
                isMobile,
              ),
            },
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // SHEET 1 PREVIEW: EXECUTIVE SUMMARY (10-ROW FIXED SCROLL + STICKY HEADER)
  // ==========================================================================
  Widget _buildSheet1ExecutivePreview(
      InvPalette palette,
      List<_PeriodBucket> buckets,
      bool isMobile,
      ) {
    if (buckets.isEmpty) {
      return _buildEmptyPreviewState(
        palette,
        'No stock movements in $_selectedYear ($_selectedPeriod).',
        'Opening balances from ${_selectedYear - 1} will still carry forward into your exported Excel workbook.',
      );
    }

    if (isMobile) {
      return _ScrollableMobileCardList(
        key: const ValueKey('mobile_sheet_0'),
        palette: palette,
        itemCount: buckets.length,
        itemBuilder: (context, index) {
          final b = buckets[index];
          final net = b.inwardQty - b.outwardQty;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      b.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: net >= 0
                            ? palette.emeraldPillBg
                            : palette.rosePillBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Net ${net >= 0 ? '+' : ''}$net',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: net >= 0
                              ? palette.emeraldPillText
                              : palette.rosePillText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _buildMobileMetricPair(
                        palette: palette,
                        label: 'GRN Inward (${b.inwardCount})',
                        primary: '+${b.inwardQty} Units',
                        secondary: InvFormatters.formatInrFull(b.inwardValue),
                        valueColor: palette.emeraldPillText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildMobileMetricPair(
                        palette: palette,
                        label: 'Issue Out (${b.outwardCount})',
                        primary: '-${b.outwardQty} Units',
                        secondary: InvFormatters.formatInrFull(b.outwardValue),
                        valueColor: palette.rosePillText,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    }

    return _ScrollablePreviewTable(
      key: const ValueKey('preview_sheet_0'),
      palette: palette,
      minWidth: 720,
      maxVisibleRows: 10,
      rowHeight: 48,
      itemCount: buckets.length,
      itemUnitLabel: 'periods',
      columns: const [
        _PreviewColumn('PERIOD', flex: 14),
        _PreviewColumn('INWARD TXNS', flex: 11),
        _PreviewColumn('INWARD QTY', flex: 11),
        _PreviewColumn('INWARD VALUE', flex: 15),
        _PreviewColumn('ISSUE TXNS', flex: 11),
        _PreviewColumn('OUTWARD QTY', flex: 12),
        _PreviewColumn('OUTWARD VALUE', flex: 15),
        _PreviewColumn('NET FLOW', flex: 11),
      ],
      rowBuilder: (context, index) {
        final b = buckets[index];
        final net = b.inwardQty - b.outwardQty;
        return [
          Text(
            b.label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${b.inwardCount}',
            style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
          ),
          Text(
            '+${b.inwardQty}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.emeraldPillText,
            ),
          ),
          Text(
            InvFormatters.formatInrFull(b.inwardValue),
            style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${b.outwardCount}',
            style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
          ),
          Text(
            '-${b.outwardQty}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.rosePillText,
            ),
          ),
          Text(
            InvFormatters.formatInrFull(b.outwardValue),
            style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${net >= 0 ? '+' : ''}$net',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: net >= 0 ? palette.emeraldPillText : palette.rosePillText,
            ),
          ),
        ];
      },
    );
  }

  // ==========================================================================
  // SHEET 2 PREVIEW: PRODUCT MASTER (10-ROW FIXED SCROLL + STICKY HEADER)
  // ==========================================================================
  Widget _buildSheet2ProductPreview(
      InvPalette palette,
      List<ProductModel> products,
      bool isMobile,
      ) {
    if (products.isEmpty) {
      return _buildEmptyPreviewState(
        palette,
        'No SKUs match the selected filters.',
        'Try resetting Category or Warehouse filters to view all products.',
      );
    }

    if (isMobile) {
      return _ScrollableMobileCardList(
        key: const ValueKey('mobile_sheet_1'),
        palette: palette,
        itemCount: products.length,
        itemBuilder: (context, index) {
          final p = products[index];
          final closingQty = _getClosingStockForYear(p);
          final val = closingQty * p.purchasePrice;
          final qtyColor = closingQty <= 0
              ? palette.rosePillText
              : (closingQty <= p.minReorderLevel
              ? palette.amberPillText
              : palette.textPrimary);

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: InvPalette.primaryIndigo.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        p.skuCode,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: InvPalette.primaryIndigo,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      InvFormatters.formatInrFull(val),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: palette.emeraldPillText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  p.productName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${p.category} • ${p.warehouseName} (${p.binCode})',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                Divider(height: 1, color: palette.border),
                const SizedBox(height: 7),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Closing: $closingQty ${p.uom}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: qtyColor,
                      ),
                    ),
                    Text(
                      'Rate: ${InvFormatters.formatInrFull(p.purchasePrice)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    }

    return _ScrollablePreviewTable(
      key: const ValueKey('preview_sheet_1'),
      palette: palette,
      minWidth: 760,
      maxVisibleRows: 10,
      rowHeight: 48,
      itemCount: products.length,
      itemUnitLabel: 'products',
      columns: const [
        _PreviewColumn('SKU CODE', flex: 13),
        _PreviewColumn('PRODUCT NAME', flex: 26),
        _PreviewColumn('CATEGORY', flex: 12),
        _PreviewColumn('WAREHOUSE / BIN', flex: 19),
        _PreviewColumn('CLOSING QTY', flex: 10),
        _PreviewColumn('RATE', flex: 9),
        _PreviewColumn('VALUATION', flex: 11),
      ],
      rowBuilder: (context, index) {
        final p = products[index];
        final closingQty = _getClosingStockForYear(p);
        final val = closingQty * p.purchasePrice;
        return [
          Text(
            p.skuCode,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: InvPalette.primaryIndigo,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            p.productName,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            p.category,
            style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${p.warehouseName} (${p.binCode})',
            style: TextStyle(fontSize: 12, color: palette.textSecondary),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '$closingQty ${p.uom}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: closingQty <= 0
                  ? palette.rosePillText
                  : (closingQty <= p.minReorderLevel
                  ? palette.amberPillText
                  : palette.textPrimary),
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            InvFormatters.formatInrFull(p.purchasePrice),
            style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            InvFormatters.formatInrFull(val),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: palette.emeraldPillText,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ];
      },
    );
  }

  // ==========================================================================
  // SHEET 3 PREVIEW: STOCK LEDGER & ISSUES (10-ROW FIXED SCROLL + STICKY HEADER)
  // ==========================================================================
  Widget _buildSheet3LedgerPreview(
      InvPalette palette,
      List<StockTransactionModel> txns,
      bool isMobile,
      ) {
    if (txns.isEmpty) {
      return _buildEmptyPreviewState(
        palette,
        'No ledger transactions recorded for $_selectedYear ($_selectedPeriod).',
        'Switch Year or Period to inspect historical GRN & Material Issue logs.',
      );
    }

    if (isMobile) {
      return _ScrollableMobileCardList(
        key: const ValueKey('mobile_sheet_2'),
        palette: palette,
        itemCount: txns.length,
        itemBuilder: (context, index) {
          final t = txns[index];
          final isInward =
              t.type == TxnType.inwardGrn || t.quantityChanged > 0;
          final qty = t.quantityChanged.abs();
          final val = qty * t.unitCost;

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: isInward
                            ? palette.emeraldPillBg
                            : palette.rosePillBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        isInward ? 'INWARD' : 'ISSUE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: isInward
                              ? palette.emeraldPillText
                              : palette.rosePillText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.txnCode,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: InvPalette.primaryIndigo,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      _formatShortDate(t.timestamp),
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  t.productName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${isInward ? '+' : '-'}$qty ${t.uom}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isInward
                            ? palette.emeraldPillText
                            : palette.rosePillText,
                      ),
                    ),
                    Text(
                      InvFormatters.formatInrFull(val),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
                if (t.referenceDocNo.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Ref: ${t.referenceDocNo}',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      );
    }

    return _ScrollablePreviewTable(
      key: const ValueKey('preview_sheet_2'),
      palette: palette,
      minWidth: 760,
      maxVisibleRows: 10,
      rowHeight: 48,
      itemCount: txns.length,
      itemUnitLabel: 'transactions',
      columns: const [
        _PreviewColumn('DATE', flex: 12),
        _PreviewColumn('TXN CODE', flex: 15),
        _PreviewColumn('TYPE', flex: 11),
        _PreviewColumn('PRODUCT', flex: 25),
        _PreviewColumn('QTY', flex: 11),
        _PreviewColumn('VALUE', flex: 12),
        _PreviewColumn('REF DOC', flex: 14),
      ],
      rowBuilder: (context, index) {
        final t = txns[index];
        final isInward = t.type == TxnType.inwardGrn || t.quantityChanged > 0;
        final qty = t.quantityChanged.abs();
        final val = qty * t.unitCost;
        return [
          Text(
            _formatShortDate(t.timestamp),
            style: TextStyle(fontSize: 12, color: palette.textSecondary),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            t.txnCode,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: InvPalette.primaryIndigo,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isInward ? palette.emeraldPillBg : palette.rosePillBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isInward ? 'INWARD' : 'ISSUE',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: isInward
                      ? palette.emeraldPillText
                      : palette.rosePillText,
                ),
              ),
            ),
          ),
          Text(
            t.productName,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${isInward ? '+' : '-'}$qty ${t.uom}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color:
              isInward ? palette.emeraldPillText : palette.rosePillText,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            InvFormatters.formatInrFull(val),
            style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            t.referenceDocNo,
            style: TextStyle(fontSize: 12, color: palette.textSecondary),
            overflow: TextOverflow.ellipsis,
          ),
        ];
      },
    );
  }

  // ==========================================================================
  // SHEET 4 PREVIEW: WAREHOUSES & BINS (10-ROW FIXED SCROLL + STICKY HEADER)
  // ==========================================================================
  Widget _buildSheet4WarehousePreview(
      InvPalette palette,
      List<ProductModel> products,
      bool isMobile,
      ) {
    final whList = _selectedWarehouse == 'All'
        ? _service.warehouses
        : _service.warehouses
        .where(
          (w) => w.name.toLowerCase() == _selectedWarehouse.toLowerCase(),
    )
        .toList();

    if (whList.isEmpty) {
      return _buildEmptyPreviewState(
        palette,
        'No warehouses found for the selected filter.',
        'Add a warehouse or clear filters to inspect warehouse stock summary.',
      );
    }

    if (isMobile) {
      return _ScrollableMobileCardList(
        key: const ValueKey('mobile_sheet_3'),
        palette: palette,
        itemCount: whList.length,
        itemBuilder: (context, index) {
          final wh = whList[index];
          final whProds = products
              .where(
                (p) =>
            p.warehouseId == wh.id ||
                p.warehouseName.toLowerCase() == wh.name.toLowerCase(),
          )
              .toList();
          final qty = whProds.fold(
            0,
                (s, p) => s + _getClosingStockForYear(p),
          );
          final val = whProds.fold(
            0.0,
                (s, p) => s + (_getClosingStockForYear(p) * p.purchasePrice),
          );

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: InvPalette.primaryIndigo.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        wh.warehouseCode,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: InvPalette.primaryIndigo,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      InvFormatters.formatInrFull(val),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: palette.emeraldPillText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  wh.name,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  'Manager: ${wh.managerName}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: palette.textMuted,
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(
                      child: _buildMiniStatChip(
                        palette,
                        'Bins',
                        '${wh.bins.length}',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildMiniStatChip(
                        palette,
                        'SKUs',
                        '${whProds.length}',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _buildMiniStatChip(
                        palette,
                        'Closing Qty',
                        '$qty',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    }

    return _ScrollablePreviewTable(
      key: const ValueKey('preview_sheet_3'),
      palette: palette,
      minWidth: 700,
      maxVisibleRows: 10,
      rowHeight: 48,
      itemCount: whList.length,
      itemUnitLabel: 'warehouses',
      columns: const [
        _PreviewColumn('CODE', flex: 12),
        _PreviewColumn('WAREHOUSE', flex: 20),
        _PreviewColumn('MANAGER', flex: 18),
        _PreviewColumn('BINS', flex: 10),
        _PreviewColumn('SKUs', flex: 10),
        _PreviewColumn('CLOSING QTY', flex: 14),
        _PreviewColumn('VALUATION', flex: 16),
      ],
      rowBuilder: (context, index) {
        final wh = whList[index];
        final whProds = products
            .where(
              (p) =>
          p.warehouseId == wh.id ||
              p.warehouseName.toLowerCase() == wh.name.toLowerCase(),
        )
            .toList();
        final qty = whProds.fold(
          0,
              (s, p) => s + _getClosingStockForYear(p),
        );
        final val = whProds.fold(
          0.0,
              (s, p) => s + (_getClosingStockForYear(p) * p.purchasePrice),
        );
        return [
          Text(
            wh.warehouseCode,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: InvPalette.primaryIndigo,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            wh.name,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            wh.managerName,
            style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${wh.bins.length}',
            style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
          ),
          Text(
            '${whProds.length}',
            style: TextStyle(fontSize: 12.5, color: palette.textPrimary),
          ),
          Text(
            '$qty',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          Text(
            InvFormatters.formatInrFull(val),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: palette.emeraldPillText,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ];
      },
    );
  }

  // ==========================================================================
  // SHEET 5 PREVIEW: CATEGORY REGISTER B/F (10-ROW FIXED SCROLL + STICKY HEADER)
  // ==========================================================================
  Widget _buildSheet5CategoriesPreview(
      InvPalette palette,
      List<ProductModel> products,
      List<StockTransactionModel> txns,
      double totalClosingVal,
      bool isMobile,
      ) {
    if (products.isEmpty) {
      return _buildEmptyPreviewState(
        palette,
        'No category register entries for current filter.',
        'Clear filters to inspect the full Page-1..N category stock register.',
      );
    }

    final Widget totalFooter = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: palette.emeraldPillBg,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            'TOTAL CLOSING ($_selectedYear) → B/F ${_selectedYear + 1}',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: palette.emeraldPillText,
            ),
          ),
          Text(
            InvFormatters.formatInrFull(totalClosingVal),
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: palette.emeraldPillText,
            ),
          ),
        ],
      ),
    );

    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ScrollableMobileCardList(
            key: const ValueKey('mobile_sheet_4'),
            palette: palette,
            itemCount: products.length,
            itemBuilder: (context, idx) {
              final p = products[idx];
              final opening = _getOpeningStockForYear(p);
              final closing = _getClosingStockForYear(p);
              final itemTxns =
              txns.where((t) => _matchesProduct(t, p)).toList();
              final rec = itemTxns
                  .where((t) =>
              t.type == TxnType.inwardGrn || t.quantityChanged > 0)
                  .fold(0, (s, t) => s + t.quantityChanged.abs());
              final iss = itemTxns
                  .where((t) =>
              t.type == TxnType.materialIssue || t.quantityChanged < 0)
                  .fold(0, (s, t) => s + t.quantityChanged.abs());
              final closeVal = closing * p.purchasePrice;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.cardElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color:
                            InvPalette.primaryIndigo.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            'Page-${idx + 1}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: InvPalette.primaryIndigo,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          InvFormatters.formatInrFull(closeVal),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: palette.emeraldPillText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      p.productName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      '${p.category} • ${p.subCategory.trim().isEmpty ? 'General' : p.subCategory}',
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textMuted,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMiniStatChip(palette, 'B/F', '$opening'),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: _buildMiniStatChip(
                            palette,
                            'Rec',
                            '+$rec',
                            valueColor: palette.emeraldPillText,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: _buildMiniStatChip(
                            palette,
                            'Iss',
                            '-$iss',
                            valueColor: palette.rosePillText,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: _buildMiniStatChip(
                            palette,
                            'Bal',
                            '$closing',
                            valueColor: InvPalette.primaryIndigo,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          totalFooter,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ScrollablePreviewTable(
          key: const ValueKey('preview_sheet_4'),
          palette: palette,
          minWidth: 760,
          maxVisibleRows: 10,
          rowHeight: 54,
          itemCount: products.length,
          itemUnitLabel: 'pages',
          columns: const [
            _PreviewColumn('PAGE #', flex: 10),
            _PreviewColumn('CATEGORY / ITEM', flex: 28),
            _PreviewColumn('OPENING B/F', flex: 12),
            _PreviewColumn('RECEIPT', flex: 11),
            _PreviewColumn('ISSUED', flex: 11),
            _PreviewColumn('CLOSING BAL', flex: 13),
            _PreviewColumn('CLOSING VALUE', flex: 15),
          ],
          rowBuilder: (context, idx) {
            final p = products[idx];
            final opening = _getOpeningStockForYear(p);
            final closing = _getClosingStockForYear(p);
            final itemTxns = txns.where((t) => _matchesProduct(t, p)).toList();
            final rec = itemTxns
                .where((t) =>
            t.type == TxnType.inwardGrn || t.quantityChanged > 0)
                .fold(0, (s, t) => s + t.quantityChanged.abs());
            final iss = itemTxns
                .where((t) =>
            t.type == TxnType.materialIssue || t.quantityChanged < 0)
                .fold(0, (s, t) => s + t.quantityChanged.abs());
            final closeVal = closing * p.purchasePrice;

            return [
              Text(
                'Page-${idx + 1}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: InvPalette.primaryIndigo,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.productName,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: palette.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${p.category} • ${p.subCategory.trim().isEmpty ? 'General' : p.subCategory}',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
              Text(
                '$opening',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
              Text(
                '+$rec',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.emeraldPillText,
                ),
              ),
              Text(
                '-$iss',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.rosePillText,
                ),
              ),
              Text(
                '$closing ${p.uom}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                InvFormatters.formatInrFull(closeVal),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: palette.emeraldPillText,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ];
          },
        ),
        const SizedBox(height: 12),
        totalFooter,
      ],
    );
  }

  Widget _buildMobileMetricPair({
    required InvPalette palette,
    required String label,
    required String primary,
    required String secondary,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: palette.textMuted,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          Text(
            primary,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          Text(
            secondary,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStatChip(
      InvPalette palette,
      String label,
      String value, {
        Color? valueColor,
      }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: palette.border.withValues(alpha: 0.7)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: palette.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: valueColor ?? palette.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyPreviewState(
      InvPalette palette,
      String title,
      String subtitle,
      ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 16),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.description_outlined,
              size: 36,
              color: palette.textMuted.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldLabel(InvPalette palette, String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.4,
        color: palette.textMuted,
      ),
    );
  }

  Widget _buildFullWidthDropdown({
    required InvPalette palette,
    required IconData icon,
    required String value,
    required List<String> options,
    required String Function(String) displayBuilder,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: palette.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: options.contains(value) ? value : options.first,
                dropdownColor: palette.cardBg,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
                items: options
                    .map(
                      (o) => DropdownMenuItem(
                    value: o,
                    child: Text(
                      displayBuilder(o),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                    .toList(),
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// FIXED 10-ROW FULL-WIDTH TABLE WITH STICKY HEADER & VERTICAL SCROLLBAR
// ============================================================================
class _PreviewColumn {
  final String label;
  final int flex;

  const _PreviewColumn(this.label, {this.flex = 1});
}

class _ScrollablePreviewTable extends StatefulWidget {
  final InvPalette palette;
  final double minWidth;
  final int maxVisibleRows;
  final double rowHeight;
  final int itemCount;
  final String itemUnitLabel;
  final List<_PreviewColumn> columns;
  final List<Widget> Function(BuildContext context, int index) rowBuilder;

  const _ScrollablePreviewTable({
    super.key,
    required this.palette,
    required this.minWidth,
    required this.maxVisibleRows,
    required this.rowHeight,
    required this.itemCount,
    required this.itemUnitLabel,
    required this.columns,
    required this.rowBuilder,
  });

  @override
  State<_ScrollablePreviewTable> createState() =>
      _ScrollablePreviewTableState();
}

class _ScrollablePreviewTableState extends State<_ScrollablePreviewTable> {
  final ScrollController _verticalCtrl = ScrollController();
  final ScrollController _horizontalCtrl = ScrollController();

  @override
  void dispose() {
    _verticalCtrl.dispose();
    _horizontalCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final int visibleRows = min(widget.itemCount, widget.maxVisibleRows);
    final double bodyHeight = visibleRows * widget.rowHeight;
    final bool isScrollable = widget.itemCount > widget.maxVisibleRows;

    return Container(
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, tableBox) {
              final double tableWidth = max(widget.minWidth, tableBox.maxWidth);

              return Scrollbar(
                controller: _horizontalCtrl,
                thumbVisibility: tableWidth > tableBox.maxWidth + 1,
                child: SingleChildScrollView(
                  controller: _horizontalCtrl,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // STICKY HEADER ROW
                        Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: palette.cardElevated,
                            border: Border(
                              bottom: BorderSide(color: palette.border),
                            ),
                          ),
                          child: Row(
                            children: widget.columns.map((col) {
                              return Expanded(
                                flex: col.flex,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: Text(
                                    col.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.3,
                                      color: palette.textSecondary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),

                        // FIXED 10-ROW SCROLLABLE BODY
                        SizedBox(
                          height: bodyHeight,
                          child: Scrollbar(
                            controller: _verticalCtrl,
                            thumbVisibility: isScrollable,
                            child: ListView.builder(
                              controller: _verticalCtrl,
                              itemCount: widget.itemCount,
                              itemExtent: widget.rowHeight,
                              itemBuilder: (context, index) {
                                final cells = widget.rowBuilder(context, index);
                                final bool isLast =
                                    index == widget.itemCount - 1;
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: index.isOdd
                                        ? palette.cardElevated
                                        .withValues(alpha: 0.35)
                                        : palette.cardBg,
                                    border: isLast
                                        ? null
                                        : Border(
                                      bottom: BorderSide(
                                        color: palette.border,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: List.generate(
                                      widget.columns.length,
                                          (cIdx) => Expanded(
                                        flex: widget.columns[cIdx].flex,
                                        child: Padding(
                                          padding:
                                          const EdgeInsets.only(right: 10),
                                          child: cells[cIdx],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),

          // SUBTLE FOOTER INDICATOR FOR SCROLLABLE VIEW
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: palette.cardElevated.withValues(alpha: 0.6),
              border: Border(top: BorderSide(color: palette.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isScrollable
                      ? 'Showing ${widget.maxVisibleRows} rows at a time • Scroll inside table to view all ${widget.itemCount} ${widget.itemUnitLabel}'
                      : 'Total: ${widget.itemCount} ${widget.itemUnitLabel}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
                if (isScrollable)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_vert_rounded,
                        size: 14,
                        color: palette.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Scrollable',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// MOBILE BOUNDED SCROLLABLE LIST (PREVENTS INFINITE PAGE GROWTH ON MOBILE)
// ============================================================================
class _ScrollableMobileCardList extends StatefulWidget {
  final InvPalette palette;
  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;

  const _ScrollableMobileCardList({
    super.key,
    required this.palette,
    required this.itemCount,
    required this.itemBuilder,
  });

  @override
  State<_ScrollableMobileCardList> createState() =>
      _ScrollableMobileCardListState();
}

class _ScrollableMobileCardListState extends State<_ScrollableMobileCardList> {
  final ScrollController _ctrl = ScrollController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount <= 10) {
      return Column(
        children: List.generate(
          widget.itemCount,
              (i) => widget.itemBuilder(context, i),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 560),
      child: Scrollbar(
        controller: _ctrl,
        thumbVisibility: true,
        child: ListView.builder(
          controller: _ctrl,
          itemCount: widget.itemCount,
          padding: const EdgeInsets.only(right: 6),
          itemBuilder: widget.itemBuilder,
        ),
      ),
    );
  }
}

class _PeriodBucket {
  final String label;
  int inwardCount = 0;
  int inwardQty = 0;
  double inwardValue = 0.0;
  int outwardCount = 0;
  int outwardQty = 0;
  double outwardValue = 0.0;

  _PeriodBucket({required this.label});
}