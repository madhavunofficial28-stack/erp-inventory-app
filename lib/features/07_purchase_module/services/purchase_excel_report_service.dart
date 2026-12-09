import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import '../../06_inventory_module/models/inventory_models.dart';
import '../models/purchase_models.dart';
import 'purchase_service.dart';

class PurchaseExcelReportService {
  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  // ==========================================================================
  // COLOR PALETTE & SHARED CELL STYLES
  // ==========================================================================
  static final ExcelColor _cBannerBg = ExcelColor.fromHexString('#1E1B4B');
  static final ExcelColor _cSubBannerBg = ExcelColor.fromHexString('#EEF2FF');
  static final ExcelColor _cSubBannerText = ExcelColor.fromHexString('#3730A3');
  static final ExcelColor _cHeaderBg = ExcelColor.fromHexString('#1E293B');
  static final ExcelColor _cWhite = ExcelColor.fromHexString('#FFFFFF');
  static final ExcelColor _cZebraBg = ExcelColor.fromHexString('#F8FAFC');
  static final ExcelColor _cTotalBg = ExcelColor.fromHexString('#E0E7FF');
  static final ExcelColor _cTotalText = ExcelColor.fromHexString('#1E1B4B');
  static final ExcelColor _cTextDark = ExcelColor.fromHexString('#0F172A');
  static final ExcelColor _cTextMuted = ExcelColor.fromHexString('#64748B');
  static final ExcelColor _cBorder = ExcelColor.fromHexString('#CBD5E1');
  static final ExcelColor _cBorderDark = ExcelColor.fromHexString('#4F46E5');

  // Status / Priority pill colors
  static final ExcelColor _cGreenBg = ExcelColor.fromHexString('#DCFCE7');
  static final ExcelColor _cGreenText = ExcelColor.fromHexString('#166534');
  static final ExcelColor _cAmberBg = ExcelColor.fromHexString('#FEF3C7');
  static final ExcelColor _cAmberText = ExcelColor.fromHexString('#92400E');
  static final ExcelColor _cRoseBg = ExcelColor.fromHexString('#FFE4E6');
  static final ExcelColor _cRoseText = ExcelColor.fromHexString('#9F1239');
  static final ExcelColor _cBlueBg = ExcelColor.fromHexString('#DBEAFE');
  static final ExcelColor _cBlueText = ExcelColor.fromHexString('#1D4ED8');

  static final Border _thinBorder = Border(
    borderStyle: BorderStyle.Thin,
    borderColorHex: _cBorder,
  );
  static final Border _totalTopBorder = Border(
    borderStyle: BorderStyle.Thin,
    borderColorHex: _cBorderDark,
  );
  static final Border _totalBottomBorder = Border(
    borderStyle: BorderStyle.Double,
    borderColorHex: _cBorderDark,
  );

  static final NumFormat _inrFormat = NumFormat.custom(formatCode: '₹#,##0.00');
  static final NumFormat _intFormat = NumFormat.custom(formatCode: '#,##0');
  static final NumFormat _pctFormat = NumFormat.custom(formatCode: '0.0%');

  static CellStyle _bannerStyle() => CellStyle(
    bold: true,
    fontSize: 14,
    fontFamily: 'Calibri',
    fontColorHex: _cWhite,
    backgroundColorHex: _cBannerBg,
    horizontalAlign: HorizontalAlign.Left,
    verticalAlign: VerticalAlign.Center,
  );

  static CellStyle _subBannerStyle() => CellStyle(
    italic: true,
    fontSize: 10,
    fontFamily: 'Calibri',
    fontColorHex: _cSubBannerText,
    backgroundColorHex: _cSubBannerBg,
    horizontalAlign: HorizontalAlign.Left,
    verticalAlign: VerticalAlign.Center,
  );

  static CellStyle _headerStyle({
    HorizontalAlign align = HorizontalAlign.Center,
  }) =>
      CellStyle(
        bold: true,
        fontSize: 10,
        fontFamily: 'Calibri',
        fontColorHex: _cWhite,
        backgroundColorHex: _cHeaderBg,
        horizontalAlign: align,
        verticalAlign: VerticalAlign.Center,
        textWrapping: TextWrapping.WrapText,
        topBorder: _thinBorder,
        bottomBorder: _thinBorder,
        leftBorder: _thinBorder,
        rightBorder: _thinBorder,
      );

  static CellStyle _dataStyle({
    required bool isZebra,
    HorizontalAlign align = HorizontalAlign.Left,
    bool bold = false,
    ExcelColor? textColor,
    ExcelColor? bgColor,
    NumFormat? numFormat,
  }) =>
      CellStyle(
        bold: bold,
        fontSize: 10,
        fontFamily: 'Calibri',
        fontColorHex: textColor ?? _cTextDark,
        backgroundColorHex: bgColor ?? (isZebra ? _cZebraBg : _cWhite),
        horizontalAlign: align,
        verticalAlign: VerticalAlign.Center,
        textWrapping: TextWrapping.WrapText,
        numberFormat: numFormat ?? NumFormat.standard_0,
        topBorder: _thinBorder,
        bottomBorder: _thinBorder,
        leftBorder: _thinBorder,
        rightBorder: _thinBorder,
      );

  static CellStyle _totalStyle({
    HorizontalAlign align = HorizontalAlign.Left,
    NumFormat? numFormat,
  }) =>
      CellStyle(
        bold: true,
        fontSize: 10,
        fontFamily: 'Calibri',
        fontColorHex: _cTotalText,
        backgroundColorHex: _cTotalBg,
        horizontalAlign: align,
        verticalAlign: VerticalAlign.Center,
        numberFormat: numFormat ?? NumFormat.standard_0,
        topBorder: _totalTopBorder,
        bottomBorder: _totalBottomBorder,
        leftBorder: _thinBorder,
        rightBorder: _thinBorder,
      );

  static CellStyle _emptyNoticeStyle() => CellStyle(
    italic: true,
    fontSize: 11,
    fontFamily: 'Calibri',
    fontColorHex: _cTextMuted,
    backgroundColorHex: _cZebraBg,
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
    topBorder: _thinBorder,
    bottomBorder: _thinBorder,
    leftBorder: _thinBorder,
    rightBorder: _thinBorder,
  );

  static ({ExcelColor bg, ExcelColor text}) _badgeColors(String status) {
    final s = status.toUpperCase();
    if (s.contains('RECEIVED') || s.contains('APPROVED')) {
      return (bg: _cGreenBg, text: _cGreenText);
    }
    if (s.contains('REJECTED') || s.contains('CRITICAL')) {
      return (bg: _cRoseBg, text: _cRoseText);
    }
    if (s.contains('PENDING') || s.contains('URGENT')) {
      return (bg: _cAmberBg, text: _cAmberText);
    }
    return (bg: _cBlueBg, text: _cBlueText);
  }

  static void _setCell(
      Sheet sheet,
      int col,
      int row,
      CellValue value,
      CellStyle style,
      ) {
    final cell = sheet.cell(
      CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
    );
    cell.value = value;
    cell.cellStyle = style;
  }

  static void _writeSheetBanner(
      Sheet sheet, {
        required String title,
        required String subtitle,
        required int totalCols,
      }) {
    final lastCol = totalCols - 1;
    sheet.setRowHeight(0, 32);
    sheet.setRowHeight(1, 22);
    sheet.setRowHeight(2, 10);

    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: lastCol, rowIndex: 0),
    );
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: lastCol, rowIndex: 1),
    );

    for (int c = 0; c <= lastCol; c++) {
      _setCell(
        sheet,
        c,
        0,
        c == 0 ? TextCellValue(title) : TextCellValue(''),
        _bannerStyle(),
      );
      _setCell(
        sheet,
        c,
        1,
        c == 0 ? TextCellValue(subtitle) : TextCellValue(''),
        _subBannerStyle(),
      );
    }
  }

  static void _writeHeaderRow(
      Sheet sheet,
      List<String> headers,
      List<double> widths,
      ) {
    sheet.setRowHeight(3, 28);
    for (int c = 0; c < headers.length; c++) {
      _setCell(sheet, c, 3, TextCellValue(headers[c]), _headerStyle());
      if (c < widths.length) {
        sheet.setColumnWidth(c, widths[c]);
      }
    }
  }

  static void _writeEmptyRow(Sheet sheet, int row, int totalCols, String msg) {
    sheet.setRowHeight(row, 30);
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
      CellIndex.indexByColumnRow(columnIndex: totalCols - 1, rowIndex: row),
    );
    for (int c = 0; c < totalCols; c++) {
      _setCell(
        sheet,
        c,
        row,
        c == 0 ? TextCellValue(msg) : TextCellValue(''),
        _emptyNoticeStyle(),
      );
    }
  }

  // ==========================================================================
  // DATE & PERIOD HELPERS
  // ==========================================================================
  static String _fmtDate(DateTime? dt) {
    if (dt == null) return '—';
    return '${dt.day.toString().padLeft(2, '0')} ${_months[dt.month - 1]} ${dt.year}';
  }

  static bool matchesPeriod(
      DateTime dt, {
        required String period, // Weekly | Monthly | Yearly
        required int month,
        required int year,
      }) {
    final now = DateTime.now();
    if (period == 'Weekly') {
      final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
      final weekStart = DateTime(now.year, now.month, now.day)
          .subtract(const Duration(days: 6));
      return !dt.isBefore(weekStart) && !dt.isAfter(todayEnd);
    }
    if (period == 'Monthly') {
      return dt.year == year && dt.month == month;
    }
    if (period == 'Yearly') {
      return dt.year == year;
    }
    return true;
  }

  static List<ProductRequestModel> getFilteredRequisitions(
      PurchaseService service, {
        required String period,
        required int month,
        required int year,
      }) {
    return service.inventoryRequests
        .where(
          (r) => matchesPeriod(
        r.createdAt,
        period: period,
        month: month,
        year: year,
      ),
    )
        .toList();
  }

  static List<PurchaseOrderModel> getFilteredOrders(
      PurchaseService service, {
        required String period,
        required int month,
        required int year,
      }) {
    return service.purchaseOrders
        .where(
          (o) => matchesPeriod(
        o.createdAt,
        period: period,
        month: month,
        year: year,
      ),
    )
        .toList();
  }

  // ==========================================================================
  // MAIN EXPORT ENTRYPOINT
  // ==========================================================================
  static Future<({bool success, String message})> exportPurchaseReport({
    required PurchaseService service,
    required String period,
    required int month,
    required int year,
    required String scope,
  }) async {
    try {
      final reqs = getFilteredRequisitions(
        service,
        period: period,
        month: month,
        year: year,
      );
      final orders = getFilteredOrders(
        service,
        period: period,
        month: month,
        year: year,
      );

      final Excel workbook = Excel.createExcel();
      final String periodLabel = period == 'Weekly'
          ? 'Last 7 Days (Till ${_fmtDate(DateTime.now())})'
          : period == 'Monthly'
          ? '${_months[month - 1]} $year'
          : 'Year $year';

      final String subtitle =
          'Period: $period ($periodLabel)   |   Section: $scope   |   Generated On: ${_fmtDate(DateTime.now())}';

      final String filePeriodTag = period == 'Weekly'
          ? 'Weekly_${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}'
          : period == 'Monthly'
          ? 'Monthly_${_months[month - 1]}_$year'
          : 'Yearly_$year';

      final String scopeTag =
      scope == 'All' ? 'Full_Report' : scope.replaceAll(' ', '_');
      final String fileName = 'Purchase_${scopeTag}_$filePeriodTag.xlsx';

      // Build sheets
      _buildExecutiveSummarySheet(
        workbook,
        reqs: reqs,
        orders: orders,
        subtitle: subtitle,
        includeReqSheet: scope == 'All' || scope == 'Purchase Requisition',
        includePoSheet: scope == 'All' || scope == 'Purchase Orders',
      );

      if (scope == 'All' || scope == 'Purchase Requisition') {
        _buildRequisitionSheet(
          workbook,
          service: service,
          reqs: reqs,
          subtitle: subtitle,
        );
      }

      if (scope == 'All' || scope == 'Purchase Orders') {
        _buildPurchaseOrdersSheet(
          workbook,
          orders: orders,
          subtitle: subtitle,
        );
      }

      if (scope == 'All' || scope == 'Action Screen') {
        _buildActionTrackingSheet(
          workbook,
          orders: orders,
          subtitle: subtitle,
        );
      }

      // Remove default Sheet1
      if (workbook.tables.containsKey('Sheet1')) {
        workbook.delete('Sheet1');
      }

      // Trigger download on Web or Save Dialog on Desktop/Mobile
      if (kIsWeb) {
        workbook.save(fileName: fileName);
      } else {
        final List<int>? bytes = workbook.encode();
        if (bytes == null) {
          return (success: false, message: 'Failed to encode Excel file.');
        }
        final String? savedPath = await FilePicker.platform.saveFile(
          dialogTitle: 'Save Purchase Excel Report',
          fileName: fileName,
          bytes: Uint8List.fromList(bytes),
        );
        if (savedPath == null) {
          return (success: false, message: 'Export cancelled.');
        }
      }

      return (
      success: true,
      message: 'Downloaded $fileName ($period — $scope).',
      );
    } catch (e) {
      return (success: false, message: 'Excel export failed: $e');
    }
  }

  // ==========================================================================
  // SHEET 1: EXECUTIVE SUMMARY (LIVE FORMULAS + KPIs)
  // ==========================================================================
  static void _buildExecutiveSummarySheet(
      Excel workbook, {
        required List<ProductRequestModel> reqs,
        required List<PurchaseOrderModel> orders,
        required String subtitle,
        required bool includeReqSheet,
        required bool includePoSheet,
      }) {
    final Sheet sheet = workbook['Executive Summary'];
    _writeSheetBanner(
      sheet,
      title: '  ERP PURCHASE MODULE — EXECUTIVE MIS SUMMARY',
      subtitle: '  $subtitle',
      totalCols: 4,
    );

    _writeHeaderRow(
      sheet,
      ['KPI / METRIC', 'VALUE', 'CALCULATION / SOURCE', 'STATUS'],
      [34, 22, 38, 18],
    );

    final double totalPoValue = orders.fold(0.0, (s, o) => s + o.totalPrice);
    final double approvedSpend = orders
        .where((o) =>
    o.approvalStatus == AccountsApprovalStatus.approved &&
        !o.isRejectedByInventory)
        .fold(0.0, (s, o) => s + o.totalPrice);
    final double pendingSpend = orders
        .where((o) => o.approvalStatus == AccountsApprovalStatus.pending)
        .fold(0.0, (s, o) => s + o.totalPrice);
    final double rejectedSpend = orders
        .where((o) =>
    o.approvalStatus == AccountsApprovalStatus.rejected ||
        o.isRejectedByInventory)
        .fold(0.0, (s, o) => s + o.totalPrice);
    final int receivedCount =
        orders.where((o) => o.isReceivedInInventory).length;
    final int rejectedCount = orders
        .where((o) =>
    o.approvalStatus == AccountsApprovalStatus.rejected ||
        o.isRejectedByInventory)
        .length;

    final int lastReqRow = 4 + reqs.length;
    final int lastPoRow = 4 + orders.length;

    final List<
        ({
        String label,
        CellValue value,
        NumFormat format,
        String note,
        String tag,
        bool highlight,
        })> rows = [
      (
      label: 'Total Purchase Requisitions',
      value: (includeReqSheet && reqs.isNotEmpty)
          ? FormulaCellValue("COUNTA('Purchase Requisition'!A5:A$lastReqRow)")
          : IntCellValue(reqs.length),
      format: _intFormat,
      note: 'Auto-counted from Purchase Requisition sheet',
      tag: reqs.isEmpty ? 'NO DATA' : 'ACTIVE',
      highlight: false,
      ),
      (
      label: 'Total Purchase Orders Created',
      value: (includePoSheet && orders.isNotEmpty)
          ? FormulaCellValue("COUNTA('Purchase Orders'!A5:A$lastPoRow)")
          : IntCellValue(orders.length),
      format: _intFormat,
      note: 'Auto-counted from Purchase Orders sheet',
      tag: orders.isEmpty ? 'NO DATA' : 'ACTIVE',
      highlight: false,
      ),
      (
      label: 'Total Purchase Order Value (All POs)',
      value: (includePoSheet && orders.isNotEmpty)
          ? FormulaCellValue("SUM('Purchase Orders'!O5:O$lastPoRow)")
          : DoubleCellValue(totalPoValue),
      format: _inrFormat,
      note: 'Live SUM of Total Price across all POs',
      tag: 'GROSS',
      highlight: true,
      ),
      (
      label: 'Approved Spend (INR)',
      value: DoubleCellValue(approvedSpend),
      format: _inrFormat,
      note: 'Accounts-approved & non-rejected orders',
      tag: 'APPROVED',
      highlight: false,
      ),
      (
      label: 'Pending Approval Value (INR)',
      value: DoubleCellValue(pendingSpend),
      format: _inrFormat,
      note: 'Orders awaiting Accounts decision',
      tag: pendingSpend > 0 ? 'PENDING' : 'CLEAR',
      highlight: false,
      ),
      (
      label: 'Rejected Order Value (INR)',
      value: DoubleCellValue(rejectedSpend),
      format: _inrFormat,
      note: 'Rejected by Accounts or Inventory Team',
      tag: rejectedSpend > 0 ? 'REJECTED' : 'CLEAR',
      highlight: false,
      ),
      (
      label: 'Orders Received in Inventory',
      value: IntCellValue(receivedCount),
      format: _intFormat,
      note: 'Accepted by Inventory & stocked via GRN',
      tag: 'RECEIVED',
      highlight: false,
      ),
      (
      label: 'Rejected Orders Count',
      value: IntCellValue(rejectedCount),
      format: _intFormat,
      note: 'Combined Accounts + Inventory rejections',
      tag: rejectedCount > 0 ? 'REJECTED' : 'CLEAR',
      highlight: false,
      ),
      (
      label: 'Approved Spend Share (%)',
      value: FormulaCellValue('IF(B7>0, B8/B7, 0)'),
      format: _pctFormat,
      note: 'Formula: Approved Spend / Total PO Value',
      tag: 'RATIO',
      highlight: false,
      ),
      (
      label: 'Inventory Fulfillment Rate (%)',
      value: FormulaCellValue('IF(B6>0, B11/B6, 0)'),
      format: _pctFormat,
      note: 'Formula: Received Orders / Total POs',
      tag: 'RATIO',
      highlight: false,
      ),
    ];

    for (int i = 0; i < rows.length; i++) {
      final r = 4 + i;
      final item = rows[i];
      final bool isZebra = i.isOdd;
      sheet.setRowHeight(r, 24);

      final badge = _badgeColors(item.tag);

      _setCell(
        sheet,
        0,
        r,
        TextCellValue(item.label),
        _dataStyle(
          isZebra: isZebra,
          bold: item.highlight || i >= 8,
          bgColor: item.highlight ? _cTotalBg : null,
        ),
      );
      _setCell(
        sheet,
        1,
        r,
        item.value,
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          bold: true,
          numFormat: item.format,
          bgColor: item.highlight ? _cTotalBg : null,
          textColor: item.highlight ? _cTotalText : _cTextDark,
        ),
      );
      _setCell(
        sheet,
        2,
        r,
        TextCellValue(item.note),
        _dataStyle(
          isZebra: isZebra,
          textColor: _cTextMuted,
          bgColor: item.highlight ? _cTotalBg : null,
        ),
      );
      _setCell(
        sheet,
        3,
        r,
        TextCellValue(item.tag),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Center,
          bold: true,
          bgColor: badge.bg,
          textColor: badge.text,
        ),
      );
    }
  }

  // ==========================================================================
  // SHEET 2: PURCHASE REQUISITION (LIVE ROW + GRAND TOTAL FORMULAS)
  // ==========================================================================
  static void _buildRequisitionSheet(
      Excel workbook, {
        required PurchaseService service,
        required List<ProductRequestModel> reqs,
        required String subtitle,
      }) {
    final Sheet sheet = workbook['Purchase Requisition'];
    const headers = [
      'Req No.',
      'Created Date',
      'SKU Code',
      'Product Name',
      'Warehouse',
      'Bin',
      'Priority',
      'Req. Qty',
      'UoM',
      'Est. Unit Price (₹)',
      'Est. Total (₹)',
      'Requester',
      'Required By',
      'Status',
      'Purpose / Remarks',
      'Rejected By',
      'Rejection Reason',
    ];
    const widths = <double>[
      16, 15, 14, 28, 16, 12, 13, 12, 10, 18, 18, 18, 15, 16, 26, 18, 26,
    ];

    _writeSheetBanner(
      sheet,
      title: '  PURCHASE REQUISITION REGISTER',
      subtitle: '  $subtitle',
      totalCols: headers.length,
    );
    _writeHeaderRow(sheet, headers, widths);

    if (reqs.isEmpty) {
      _writeEmptyRow(
        sheet,
        4,
        headers.length,
        'No purchase requisitions recorded for the selected period.',
      );
      return;
    }

    for (int i = 0; i < reqs.length; i++) {
      final r = 4 + i;
      final excelRow = r + 1; // 1-indexed Excel row
      final req = reqs[i];
      final rej = service.getRejectionDetails(req.id);
      final bool isZebra = i.isOdd;
      sheet.setRowHeight(r, 24);

      final prioColors = _badgeColors(req.priority.name);
      final statusColors = _badgeColors(req.status.name);

      _setCell(sheet, 0, r, TextCellValue(req.requestNo),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center, bold: true));
      _setCell(sheet, 1, r, TextCellValue(_fmtDate(req.createdAt)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 2, r, TextCellValue(req.skuCode),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 3, r, TextCellValue(req.productName),
          _dataStyle(isZebra: isZebra, bold: true));
      _setCell(sheet, 4, r, TextCellValue(req.warehouseName),
          _dataStyle(isZebra: isZebra));
      _setCell(sheet, 5, r, TextCellValue(req.binCode),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(
        sheet,
        6,
        r,
        TextCellValue(req.priority.name.toUpperCase()),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Center,
          bold: true,
          bgColor: prioColors.bg,
          textColor: prioColors.text,
        ),
      );
      _setCell(
        sheet,
        7,
        r,
        IntCellValue(req.requestedQty),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          numFormat: _intFormat,
        ),
      );
      _setCell(sheet, 8, r, TextCellValue(req.uom),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(
        sheet,
        9,
        r,
        DoubleCellValue(req.estimatedUnitPrice),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          numFormat: _inrFormat,
        ),
      );
      // Live Excel formula: Qty (H) * Est. Unit Price (J)
      _setCell(
        sheet,
        10,
        r,
        FormulaCellValue('H$excelRow*J$excelRow'),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          bold: true,
          numFormat: _inrFormat,
        ),
      );
      _setCell(sheet, 11, r, TextCellValue(req.requestedBy),
          _dataStyle(isZebra: isZebra));
      _setCell(sheet, 12, r, TextCellValue(_fmtDate(req.requiredByDate)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(
        sheet,
        13,
        r,
        TextCellValue(req.status.name.toUpperCase()),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Center,
          bold: true,
          bgColor: statusColors.bg,
          textColor: statusColors.text,
        ),
      );
      _setCell(sheet, 14, r, TextCellValue(req.remarks),
          _dataStyle(isZebra: isZebra));
      _setCell(sheet, 15, r, TextCellValue(rej?.rejectedBy ?? '—'),
          _dataStyle(isZebra: isZebra));
      _setCell(sheet, 16, r, TextCellValue(rej?.reason ?? '—'),
          _dataStyle(isZebra: isZebra));
    }

    // GRAND TOTAL ROW
    final int totalRow = 4 + reqs.length;
    final int lastExcelRow = 4 + reqs.length;
    sheet.setRowHeight(totalRow, 28);
    for (int c = 0; c < headers.length; c++) {
      _setCell(sheet, c, totalRow, TextCellValue(''), _totalStyle());
    }
    _setCell(sheet, 0, totalRow, TextCellValue('GRAND TOTAL'),
        _totalStyle(align: HorizontalAlign.Center));
    _setCell(sheet, 1, totalRow, TextCellValue('Total PRs:'),
        _totalStyle(align: HorizontalAlign.Right));
    _setCell(
      sheet,
      2,
      totalRow,
      FormulaCellValue('COUNTA(A5:A$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Center, numFormat: _intFormat),
    );
    _setCell(
      sheet,
      7,
      totalRow,
      FormulaCellValue('SUM(H5:H$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Right, numFormat: _intFormat),
    );
    _setCell(
      sheet,
      10,
      totalRow,
      FormulaCellValue('SUM(K5:K$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Right, numFormat: _inrFormat),
    );
  }

  // ==========================================================================
  // SHEET 3: PURCHASE ORDERS (LIVE ROW + GRAND TOTAL FORMULAS)
  // ==========================================================================
  static void _buildPurchaseOrdersSheet(
      Excel workbook, {
        required List<PurchaseOrderModel> orders,
        required String subtitle,
      }) {
    final Sheet sheet = workbook['Purchase Orders'];
    const headers = [
      'PO Number',
      'Linked Req No.',
      'Created Date',
      'SKU Code',
      'Product Name',
      'Warehouse',
      'Purchase Mode',
      'Vendor / Store',
      'Product Link',
      'POP Price (₹)',
      'Online Price (₹)',
      'Final Unit Cost (₹)',
      'Quantity',
      'UoM',
      'Total Price (₹)',
      'Expected Arrival',
      'Recipient',
      'Approval Status',
      'Remarks',
    ];
    const widths = <double>[
      16, 16, 15, 14, 28, 16, 15, 22, 28, 16, 16, 18, 12, 10, 19, 16, 18, 16, 26,
    ];

    _writeSheetBanner(
      sheet,
      title: '  PURCHASE ORDERS REGISTER',
      subtitle: '  $subtitle',
      totalCols: headers.length,
    );
    _writeHeaderRow(sheet, headers, widths);

    if (orders.isEmpty) {
      _writeEmptyRow(
        sheet,
        4,
        headers.length,
        'No purchase orders recorded for the selected period.',
      );
      return;
    }

    for (int i = 0; i < orders.length; i++) {
      final r = 4 + i;
      final excelRow = r + 1;
      final o = orders[i];
      final bool isZebra = i.isOdd;
      sheet.setRowHeight(r, 24);

      final statusColors = _badgeColors(o.approvalStatus.name);

      _setCell(sheet, 0, r, TextCellValue(o.poNumber),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center, bold: true));
      _setCell(sheet, 1, r, TextCellValue(o.linkedRequestNo ?? 'Direct'),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 2, r, TextCellValue(_fmtDate(o.createdAt)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 3, r, TextCellValue(o.skuCode),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 4, r, TextCellValue(o.productName),
          _dataStyle(isZebra: isZebra, bold: true));
      _setCell(sheet, 5, r, TextCellValue(o.warehouseName),
          _dataStyle(isZebra: isZebra));
      _setCell(
        sheet,
        6,
        r,
        TextCellValue(
          o.purchaseMode == PurchaseMode.online ? 'Online' : 'POP / Offline',
        ),
        _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center),
      );
      _setCell(sheet, 7, r, TextCellValue(o.companyOrStoreName),
          _dataStyle(isZebra: isZebra));
      _setCell(
        sheet,
        8,
        r,
        TextCellValue(o.productLink.isEmpty ? '—' : o.productLink),
        _dataStyle(
          isZebra: isZebra,
          textColor: o.productLink.isEmpty ? _cTextMuted : _cBlueText,
        ),
      );
      _setCell(
        sheet,
        9,
        r,
        DoubleCellValue(o.popPrice),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          numFormat: _inrFormat,
        ),
      );
      _setCell(
        sheet,
        10,
        r,
        DoubleCellValue(o.onlinePrice),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          numFormat: _inrFormat,
        ),
      );
      _setCell(
        sheet,
        11,
        r,
        DoubleCellValue(o.finalUnitCost),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          bold: true,
          numFormat: _inrFormat,
        ),
      );
      _setCell(
        sheet,
        12,
        r,
        IntCellValue(o.quantity),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          numFormat: _intFormat,
        ),
      );
      _setCell(sheet, 13, r, TextCellValue(o.uom),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      // Live Excel Formula: Final Unit Cost (L) * Quantity (M)
      _setCell(
        sheet,
        14,
        r,
        FormulaCellValue('L$excelRow*M$excelRow'),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          bold: true,
          numFormat: _inrFormat,
        ),
      );
      _setCell(sheet, 15, r, TextCellValue(_fmtDate(o.expectedArrivalDate)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 16, r, TextCellValue(o.recipientName),
          _dataStyle(isZebra: isZebra));
      _setCell(
        sheet,
        17,
        r,
        TextCellValue(o.approvalStatus.name.toUpperCase()),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Center,
          bold: true,
          bgColor: statusColors.bg,
          textColor: statusColors.text,
        ),
      );
      _setCell(sheet, 18, r, TextCellValue(o.remarks),
          _dataStyle(isZebra: isZebra));
    }

    // GRAND TOTAL ROW
    final int totalRow = 4 + orders.length;
    final int lastExcelRow = 4 + orders.length;
    sheet.setRowHeight(totalRow, 28);
    for (int c = 0; c < headers.length; c++) {
      _setCell(sheet, c, totalRow, TextCellValue(''), _totalStyle());
    }
    _setCell(sheet, 0, totalRow, TextCellValue('GRAND TOTAL'),
        _totalStyle(align: HorizontalAlign.Center));
    _setCell(sheet, 1, totalRow, TextCellValue('Total POs:'),
        _totalStyle(align: HorizontalAlign.Right));
    _setCell(
      sheet,
      2,
      totalRow,
      FormulaCellValue('COUNTA(A5:A$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Center, numFormat: _intFormat),
    );
    _setCell(
      sheet,
      12,
      totalRow,
      FormulaCellValue('SUM(M5:M$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Right, numFormat: _intFormat),
    );
    _setCell(
      sheet,
      14,
      totalRow,
      FormulaCellValue('SUM(O5:O$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Right, numFormat: _inrFormat),
    );
  }

  // ==========================================================================
  // SHEET 4: ACTION TRACKING (APPROVAL, INVENTORY HANDOVER & REJECTIONS)
  // ==========================================================================
  static void _buildActionTrackingSheet(
      Excel workbook, {
        required List<PurchaseOrderModel> orders,
        required String subtitle,
      }) {
    final Sheet sheet = workbook['Action Tracking'];
    const headers = [
      'PO Number',
      'Ref Req No.',
      'Created Date',
      'SKU Code',
      'Product Name',
      'Mode',
      'Vendor / Online Store',
      'Product Link',
      'Quantity',
      'UoM',
      'Total Price (₹)',
      'Recipient',
      'Approval Date',
      'Expected Arrival',
      'Final Status',
      'Inv. Received Date',
      'Rejected From',
      'Rejected By',
      'Rejection Date',
      'Rejection Reason',
    ];
    const widths = <double>[
      16, 16, 15, 14, 28, 12, 22, 26, 12, 10, 19, 18, 15, 16, 26, 17, 16, 18, 15, 28,
    ];

    _writeSheetBanner(
      sheet,
      title: '  ACTION & INVENTORY HANDOVER TRACKER',
      subtitle: '  $subtitle',
      totalCols: headers.length,
    );
    _writeHeaderRow(sheet, headers, widths);

    if (orders.isEmpty) {
      _writeEmptyRow(
        sheet,
        4,
        headers.length,
        'No action tracking records available for the selected period.',
      );
      return;
    }

    for (int i = 0; i < orders.length; i++) {
      final r = 4 + i;
      final o = orders[i];
      final bool isZebra = i.isOdd;
      sheet.setRowHeight(r, 24);

      final String finalStatus = o.isRejectedByInventory
          ? 'Rejected by Inventory'
          : o.isReceivedInInventory
          ? 'Received by Inventory'
          : o.approvalStatus == AccountsApprovalStatus.approved
          ? 'Approved (Waiting Inv.)'
          : o.approvalStatus == AccountsApprovalStatus.rejected
          ? 'Rejected by Accounts'
          : 'Pending Approval';

      final statusColors = _badgeColors(finalStatus);

      final String rejSource = o.isRejectedByInventory
          ? 'Inventory Team'
          : (o.approvalStatus == AccountsApprovalStatus.rejected
          ? 'Accounts'
          : '—');
      final String rejBy = o.isRejectedByInventory
          ? (o.inventoryRejectedBy.isNotEmpty
          ? o.inventoryRejectedBy
          : 'Inventory Staff')
          : (o.approvalStatus == AccountsApprovalStatus.rejected
          ? 'Accounts'
          : '—');
      final DateTime? rejDate = o.isRejectedByInventory
          ? o.inventoryRejectionDate
          : (o.approvalStatus == AccountsApprovalStatus.rejected
          ? o.approvalDate
          : null);
      final String rejReason = o.isRejectedByInventory
          ? o.inventoryRejectionReason
          : o.rejectionReason;

      _setCell(sheet, 0, r, TextCellValue(o.poNumber),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center, bold: true));
      _setCell(sheet, 1, r, TextCellValue(o.linkedRequestNo ?? 'Direct'),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 2, r, TextCellValue(_fmtDate(o.createdAt)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 3, r, TextCellValue(o.skuCode),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 4, r, TextCellValue(o.productName),
          _dataStyle(isZebra: isZebra, bold: true));
      _setCell(
        sheet,
        5,
        r,
        TextCellValue(
          o.purchaseMode == PurchaseMode.online ? 'Online' : 'Offline',
        ),
        _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center),
      );
      _setCell(sheet, 6, r, TextCellValue(o.companyOrStoreName),
          _dataStyle(isZebra: isZebra));
      _setCell(
        sheet,
        7,
        r,
        TextCellValue(o.productLink.isEmpty ? '—' : o.productLink),
        _dataStyle(
          isZebra: isZebra,
          textColor: o.productLink.isEmpty ? _cTextMuted : _cBlueText,
        ),
      );
      _setCell(
        sheet,
        8,
        r,
        IntCellValue(o.quantity),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          numFormat: _intFormat,
        ),
      );
      _setCell(sheet, 9, r, TextCellValue(o.uom),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(
        sheet,
        10,
        r,
        DoubleCellValue(o.totalPrice),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Right,
          bold: true,
          numFormat: _inrFormat,
        ),
      );
      _setCell(sheet, 11, r, TextCellValue(o.recipientName),
          _dataStyle(isZebra: isZebra));
      _setCell(sheet, 12, r, TextCellValue(_fmtDate(o.approvalDate)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 13, r, TextCellValue(_fmtDate(o.expectedArrivalDate)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(
        sheet,
        14,
        r,
        TextCellValue(finalStatus),
        _dataStyle(
          isZebra: isZebra,
          align: HorizontalAlign.Center,
          bold: true,
          bgColor: statusColors.bg,
          textColor: statusColors.text,
        ),
      );
      _setCell(sheet, 15, r, TextCellValue(_fmtDate(o.receivedDate)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 16, r, TextCellValue(rejSource),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(sheet, 17, r, TextCellValue(rejBy),
          _dataStyle(isZebra: isZebra));
      _setCell(sheet, 18, r, TextCellValue(_fmtDate(rejDate)),
          _dataStyle(isZebra: isZebra, align: HorizontalAlign.Center));
      _setCell(
        sheet,
        19,
        r,
        TextCellValue(rejReason.isEmpty ? '—' : rejReason),
        _dataStyle(
          isZebra: isZebra,
          textColor: rejReason.isEmpty ? _cTextMuted : _cRoseText,
        ),
      );
    }

    // ========================================================================
    // SUMMARY TOTAL ROWS (RECEIVED + REJECTED + GRAND TOTAL)
    // ========================================================================
    final int lastExcelRow = 4 + orders.length;
    final int recTotalRow = 4 + orders.length;
    final int rejTotalRow = recTotalRow + 1;
    final int grandTotalRow = recTotalRow + 2;

    CellStyle subtotalStyle({
      required ExcelColor bg,
      required ExcelColor text,
      HorizontalAlign align = HorizontalAlign.Left,
      NumFormat? numFormat,
    }) =>
        CellStyle(
          bold: true,
          fontSize: 10,
          fontFamily: 'Calibri',
          fontColorHex: text,
          backgroundColorHex: bg,
          horizontalAlign: align,
          verticalAlign: VerticalAlign.Center,
          numberFormat: numFormat ?? NumFormat.standard_0,
          topBorder: _thinBorder,
          bottomBorder: _thinBorder,
          leftBorder: _thinBorder,
          rightBorder: _thinBorder,
        );

    // 1. RECEIVED BY INVENTORY TOTAL (Green Row)
    sheet.setRowHeight(recTotalRow, 26);
    for (int c = 0; c < headers.length; c++) {
      _setCell(
        sheet,
        c,
        recTotalRow,
        TextCellValue(''),
        subtotalStyle(bg: _cGreenBg, text: _cGreenText),
      );
    }
    _setCell(
      sheet,
      0,
      recTotalRow,
      TextCellValue('RECEIVED TOTAL'),
      subtotalStyle(
        bg: _cGreenBg,
        text: _cGreenText,
        align: HorizontalAlign.Center,
      ),
    );
    _setCell(
      sheet,
      1,
      recTotalRow,
      TextCellValue('Received Orders:'),
      subtotalStyle(
        bg: _cGreenBg,
        text: _cGreenText,
        align: HorizontalAlign.Right,
      ),
    );
    _setCell(
      sheet,
      2,
      recTotalRow,
      FormulaCellValue('COUNTIF(O5:O$lastExcelRow,"Received by Inventory")'),
      subtotalStyle(
        bg: _cGreenBg,
        text: _cGreenText,
        align: HorizontalAlign.Center,
        numFormat: _intFormat,
      ),
    );
    _setCell(
      sheet,
      8,
      recTotalRow,
      FormulaCellValue(
        'SUMIF(O5:O$lastExcelRow,"Received by Inventory",I5:I$lastExcelRow)',
      ),
      subtotalStyle(
        bg: _cGreenBg,
        text: _cGreenText,
        align: HorizontalAlign.Right,
        numFormat: _intFormat,
      ),
    );
    _setCell(
      sheet,
      10,
      recTotalRow,
      FormulaCellValue(
        'SUMIF(O5:O$lastExcelRow,"Received by Inventory",K5:K$lastExcelRow)',
      ),
      subtotalStyle(
        bg: _cGreenBg,
        text: _cGreenText,
        align: HorizontalAlign.Right,
        numFormat: _inrFormat,
      ),
    );
    _setCell(
      sheet,
      14,
      recTotalRow,
      TextCellValue('Received by Inventory Total'),
      subtotalStyle(
        bg: _cGreenBg,
        text: _cGreenText,
        align: HorizontalAlign.Center,
      ),
    );

    // 2. REJECTED BY INVENTORY TOTAL (Red Row)
    sheet.setRowHeight(rejTotalRow, 26);
    for (int c = 0; c < headers.length; c++) {
      _setCell(
        sheet,
        c,
        rejTotalRow,
        TextCellValue(''),
        subtotalStyle(bg: _cRoseBg, text: _cRoseText),
      );
    }
    _setCell(
      sheet,
      0,
      rejTotalRow,
      TextCellValue('REJECTED TOTAL'),
      subtotalStyle(
        bg: _cRoseBg,
        text: _cRoseText,
        align: HorizontalAlign.Center,
      ),
    );
    _setCell(
      sheet,
      1,
      rejTotalRow,
      TextCellValue('Rejected Orders:'),
      subtotalStyle(
        bg: _cRoseBg,
        text: _cRoseText,
        align: HorizontalAlign.Right,
      ),
    );
    _setCell(
      sheet,
      2,
      rejTotalRow,
      FormulaCellValue('COUNTIF(O5:O$lastExcelRow,"Rejected by Inventory")'),
      subtotalStyle(
        bg: _cRoseBg,
        text: _cRoseText,
        align: HorizontalAlign.Center,
        numFormat: _intFormat,
      ),
    );
    _setCell(
      sheet,
      8,
      rejTotalRow,
      FormulaCellValue(
        'SUMIF(O5:O$lastExcelRow,"Rejected by Inventory",I5:I$lastExcelRow)',
      ),
      subtotalStyle(
        bg: _cRoseBg,
        text: _cRoseText,
        align: HorizontalAlign.Right,
        numFormat: _intFormat,
      ),
    );
    _setCell(
      sheet,
      10,
      rejTotalRow,
      FormulaCellValue(
        'SUMIF(O5:O$lastExcelRow,"Rejected by Inventory",K5:K$lastExcelRow)',
      ),
      subtotalStyle(
        bg: _cRoseBg,
        text: _cRoseText,
        align: HorizontalAlign.Right,
        numFormat: _inrFormat,
      ),
    );
    _setCell(
      sheet,
      14,
      rejTotalRow,
      TextCellValue('Rejected by Inventory Total'),
      subtotalStyle(
        bg: _cRoseBg,
        text: _cRoseText,
        align: HorizontalAlign.Center,
      ),
    );

    // 3. GRAND TOTAL ROW (Combined All Orders)
    sheet.setRowHeight(grandTotalRow, 28);
    for (int c = 0; c < headers.length; c++) {
      _setCell(sheet, c, grandTotalRow, TextCellValue(''), _totalStyle());
    }
    _setCell(
      sheet,
      0,
      grandTotalRow,
      TextCellValue('GRAND TOTAL'),
      _totalStyle(align: HorizontalAlign.Center),
    );
    _setCell(
      sheet,
      1,
      grandTotalRow,
      TextCellValue('Total Orders:'),
      _totalStyle(align: HorizontalAlign.Right),
    );
    _setCell(
      sheet,
      2,
      grandTotalRow,
      FormulaCellValue('COUNTA(A5:A$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Center, numFormat: _intFormat),
    );
    _setCell(
      sheet,
      8,
      grandTotalRow,
      FormulaCellValue('SUM(I5:I$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Right, numFormat: _intFormat),
    );
    _setCell(
      sheet,
      10,
      grandTotalRow,
      FormulaCellValue('SUM(K5:K$lastExcelRow)'),
      _totalStyle(align: HorizontalAlign.Right, numFormat: _inrFormat),
    );
    _setCell(
      sheet,
      14,
      grandTotalRow,
      TextCellValue('Grand Total (All Orders)'),
      _totalStyle(align: HorizontalAlign.Center),
    );
  }
}