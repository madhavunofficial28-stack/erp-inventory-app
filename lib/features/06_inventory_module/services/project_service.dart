import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/inventory_models.dart';
import '../models/project_models.dart';
import 'inventory_service.dart';

class ProjectService extends ChangeNotifier {
  ProjectService._();
  static final ProjectService instance = ProjectService._();

  final List<ProjectModel> _projects = [];
  final List<ProjectMaterialLogModel> _logs = [];

  int _projectSeq = 101;

  List<ProjectModel> get projects => List.unmodifiable(_projects);
  List<ProjectMaterialLogModel> get logs => List.unmodifiable(_logs);

  String get _apiBaseUrl => '${InventoryService.instance.rootApiBaseUrl}/inventory';
  Map<String, String> get _headers => InventoryService.instance.authHeaders;

  int get activeProjectCount =>
      _projects.where((p) => p.status == ProjectStatus.active).length;

  /// Called automatically by InventoryService.syncFromBackend()
  void loadFromBackendJson(
      List<dynamic> projectsJson,
      List<dynamic> logsJson,
      ) {
    _projects
      ..clear()
      ..addAll(projectsJson.map((e) {
        final j = e as Map<String, dynamic>;
        final statStr = (j['status'] ?? 'active').toString();
        return ProjectModel(
          id: (j['id'] ?? '').toString(),
          projectCode: (j['project_code'] ?? '').toString(),
          name: (j['name'] ?? '').toString(),
          clientOrSite: (j['client_or_site'] ?? '').toString(),
          managerName: (j['manager_name'] ?? '').toString(),
          startDate: DateTime.tryParse('${j['start_date'] ?? ''}') ??
              DateTime.now(),
          status: ProjectStatus.values.firstWhere(
                (s) => s.name.toLowerCase() == statStr.toLowerCase(),
            orElse: () => ProjectStatus.active,
          ),
          remarks: (j['remarks'] ?? '').toString(),
        );
      }));

    _logs
      ..clear()
      ..addAll(logsJson.map((e) {
        final j = e as Map<String, dynamic>;
        final typeStr = (j['type'] ?? 'materialIssue').toString();
        return ProjectMaterialLogModel(
          id: (j['id'] ?? '').toString(),
          txnNo: (j['txn_no'] ?? '').toString(),
          projectId: (j['project_id'] ?? '').toString(),
          type: ProjectTxnType.values.firstWhere(
                (t) => t.name.toLowerCase() == typeStr.toLowerCase(),
            orElse: () => ProjectTxnType.materialIssue,
          ),
          productId: (j['product_id'] ?? '').toString(),
          skuCode: (j['sku_code'] ?? '').toString(),
          productName: (j['product_name'] ?? '').toString(),
          uom: (j['uom'] ?? 'Pcs').toString(),
          quantity: j['quantity'] is num
              ? (j['quantity'] as num).round()
              : int.tryParse('${j['quantity'] ?? 0}') ?? 0,
          unitCost: j['unit_cost'] is num
              ? (j['unit_cost'] as num).toDouble()
              : double.tryParse('${j['unit_cost'] ?? 0}') ?? 0.0,
          handledBy: (j['handled_by'] ?? '').toString(),
          date: DateTime.tryParse('${j['log_date'] ?? j['date'] ?? ''}') ??
              DateTime.now(),
          remarks: (j['remarks'] ?? '').toString(),
        );
      }));

    // Prevent code collisions for newly added projects
    for (final p in _projects) {
      final m = RegExp(r'(\d+)$').firstMatch(p.projectCode);
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 100;
        if (n >= _projectSeq) _projectSeq = n + 1;
      }
    }

    notifyListeners();
  }

  ProjectModel? findById(String? id) {
    if (id == null) return null;
    for (final p in _projects) {
      if (p.id == id) return p;
    }
    return null;
  }

  ({bool success, String message}) addProject({
    required String name,
    required String clientOrSite,
    required String managerName,
    required DateTime startDate,
    String remarks = '',
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      return (success: false, message: 'Project name is required.');
    }

    final year = DateTime.now().year;
    final code = 'PRJ-$year-${_projectSeq++}';
    final project = ProjectModel(
      id: 'prj_${DateTime.now().microsecondsSinceEpoch}',
      projectCode: code,
      name: cleanName,
      clientOrSite: clientOrSite.trim(),
      managerName: managerName.trim(),
      startDate: startDate,
      status: ProjectStatus.active,
      remarks: remarks.trim(),
    );

    _projects.insert(0, project);
    notifyListeners();
    _persistProject(project);

    return (success: true, message: 'Project "$cleanName" ($code) added.');
  }

  void updateProjectStatus(String projectId, ProjectStatus newStatus) {
    final idx = _projects.indexWhere((p) => p.id == projectId);
    if (idx == -1) return;
    _projects[idx] = _projects[idx].copyWith(status: newStatus);
    notifyListeners();
    _persistProject(_projects[idx]);
  }

  List<ProjectMaterialLogModel> getLogsForProject(String projectId) {
    return _logs.where((l) => l.projectId == projectId).toList();
  }

  ProjectMaterialSummary getProjectSummary(String projectId) {
    int issuedQty = 0;
    double issuedVal = 0;
    int retQty = 0;
    double retVal = 0;

    for (final log in _logs) {
      if (log.projectId != projectId) continue;
      if (log.type == ProjectTxnType.materialIssue) {
        issuedQty += log.quantity;
        issuedVal += log.totalValue;
      } else {
        retQty += log.quantity;
        retVal += log.totalValue;
      }
    }

    return ProjectMaterialSummary(
      totalIssuedQty: issuedQty,
      totalIssuedValue: issuedVal,
      totalReturnedQty: retQty,
      totalReturnedValue: retVal,
    );
  }

  void recordIssueFromMaterialScreen({
    required String projectId,
    required String slipNo,
    required ProductModel product,
    required int quantity,
    required String handledBy,
    String remarks = '',
  }) {
    final log = ProjectMaterialLogModel(
      id: 'plog_${DateTime.now().microsecondsSinceEpoch}',
      txnNo: slipNo.trim(),
      projectId: projectId,
      type: ProjectTxnType.materialIssue,
      productId: product.id,
      skuCode: product.skuCode,
      productName: product.productName,
      uom: product.uom,
      quantity: quantity,
      unitCost: product.purchasePrice,
      handledBy: handledBy.trim(),
      date: DateTime.now(),
      remarks: remarks.trim(),
    );

    _logs.insert(0, log);
    notifyListeners();
    _persistProjectLog(log);
  }

  void recordReturnFromMaterialScreen({
    required String projectId,
    required String voucherNo,
    required ProductModel product,
    required int goodQty,
    required int damagedQty,
    required String returnedBy,
    String remarks = '',
  }) {
    final String damageNote =
    damagedQty > 0 ? 'Damaged: $damagedQty ${product.uom}' : '';
    final String combinedRemarks = [
      if (damageNote.isNotEmpty) damageNote,
      if (remarks.trim().isNotEmpty) remarks.trim(),
    ].join(' | ');

    final log = ProjectMaterialLogModel(
      id: 'plog_${DateTime.now().microsecondsSinceEpoch}',
      txnNo: voucherNo.trim(),
      projectId: projectId,
      type: ProjectTxnType.projectReturn,
      productId: product.id,
      skuCode: product.skuCode,
      productName: product.productName,
      uom: product.uom,
      quantity: goodQty,
      unitCost: product.purchasePrice,
      handledBy: returnedBy.trim(),
      date: DateTime.now(),
      remarks: combinedRemarks,
    );

    _logs.insert(0, log);
    notifyListeners();
    _persistProjectLog(log);
  }

  // ==========================================================================
  // IMPORT PROJECTS & MATERIAL ISSUE DETAILS FROM EXCEL (.xlsx) + MYSQL SYNC
  // ==========================================================================
  Future<({int projectsCreated, int itemsLogged, String message})>
  importProjectsFromExcelBytes(
      Uint8List bytes, {
        required String fileName,
      }) async {
    await Future<void>.delayed(Duration.zero);
    final Excel workbook = Excel.decodeBytes(bytes);

    if (workbook.tables.isEmpty) {
      throw Exception('No sheets found in "$fileName".');
    }

    final Map<String, ProjectModel> projectByKey = {
      for (final p in _projects) p.name.trim().toLowerCase(): p,
    };

    final Set<String> existingSlipNos =
    _logs.map((l) => l.txnNo.trim().toLowerCase()).toSet();

    final existingProducts = InventoryService.instance.products;
    final int baseStamp = DateTime.now().microsecondsSinceEpoch;
    final int currentYear = DateTime.now().year;

    int projectsCreated = 0;
    int itemsLogged = 0;
    int rowSeq = 0;

    for (final entry in workbook.tables.entries) {
      final String sheetName = entry.key;
      final Sheet sheet = entry.value;
      final int safeRows = min(sheet.maxRows, 5000);
      if (safeRows <= 0) continue;

      final List<List<Data?>> rows = List.generate(
        safeRows,
            (r) => sheet.row(r),
      );

      int colSr = 0;
      int colEmp = 1;
      int colDesc = 2;
      int colProj = 3;
      int colDate = 4;
      int colQty = 5;
      int colRate = 6;
      int colVal = 7;

      void updateColumnMapping(List<String> cells) {
        for (int c = 0; c < cells.length; c++) {
          final h = cells[c].trim().toLowerCase();
          if (h == 'sr. no' || h == 'sr no' || h == 'sr.#') {
            colSr = c;
          } else if (h.contains('employee') || h == 'name') {
            colEmp = c;
          } else if (h.contains('description') ||
              h.contains('item') ||
              h.contains('material') ||
              h.contains('product')) {
            colDesc = c;
          } else if (h.contains('project')) {
            colProj = c;
          } else if (h.contains('date')) {
            colDate = c;
          } else if (h.contains('qty') || h.contains('quantity')) {
            colQty = c;
          } else if (h.contains('rate') || h.contains('price')) {
            colRate = c;
          } else if (h.contains('value') || h.contains('amount')) {
            colVal = c;
          }
        }
      }

      for (int r = 0; r < rows.length; r++) {
        if (r % 50 == 0) {
          await Future<void>.delayed(Duration.zero);
        }

        final row = rows[r];
        if (row.isEmpty) continue;

        final List<String> cells =
        row.map((cell) => _readCell(cell?.value).trim()).toList();
        if (cells.every((v) => v.isEmpty)) continue;

        final bool isHeaderRow = cells.any((c) {
          final l = c.toLowerCase();
          return l == 'sr. no' ||
              l == 'sr no' ||
              l == 'description' ||
              l == 'project name' ||
              l == 'employee name';
        });
        if (isHeaderRow) {
          updateColumnMapping(cells);
          continue;
        }

        final String srRaw = colSr < cells.length ? cells[colSr] : '';
        final String empRaw = colEmp < cells.length ? cells[colEmp] : '';
        final String descRaw = colDesc < cells.length ? cells[colDesc] : '';
        final String projRaw = colProj < cells.length ? cells[colProj] : '';
        final String dateRaw = colDate < cells.length ? cells[colDate] : '';
        final String qtyRaw = colQty < cells.length ? cells[colQty] : '';
        final String rateRaw = colRate < cells.length ? cells[colRate] : '';
        final String valRaw = colVal < cells.length ? cells[colVal] : '';

        if (descRaw.isEmpty) continue;
        final String descLower = descRaw.toLowerCase();
        final String rateLower = rateRaw.toLowerCase();
        if (descLower == 'total' ||
            descLower == 'grand total' ||
            rateLower == 'total' ||
            descLower.startsWith('material issue')) {
          continue;
        }

        rowSeq++;
        final String projectName =
        projRaw.isEmpty ? 'General Purpose' : projRaw;
        final String projectKey = projectName.toLowerCase();

        final DateTime issueDate = _parseDate(dateRaw);
        final String employeeName = empRaw.isEmpty ? 'Store Staff' : empRaw;

        final ({int qty, String uom}) parsedQty = _parseQtyAndUom(qtyRaw);
        final double rate = _parseDouble(rateRaw);
        final double explicitValue = _parseDouble(valRaw);
        final double totalValue =
        explicitValue > 0 ? explicitValue : (parsedQty.qty * rate);
        final double effectiveUnitCost =
        parsedQty.qty > 0 ? (totalValue / parsedQty.qty) : rate;

        ProjectModel project;
        if (projectByKey.containsKey(projectKey)) {
          project = projectByKey[projectKey]!;
          if (issueDate.isBefore(project.startDate)) {
            project = project.copyWith(startDate: issueDate);
            projectByKey[projectKey] = project;
            final pIdx = _projects.indexWhere((p) => p.id == project.id);
            if (pIdx != -1) _projects[pIdx] = project;
          }
        } else {
          final code = 'PRJ-$currentYear-${_projectSeq++}';
          project = ProjectModel(
            id: 'prj_${baseStamp}_$rowSeq',
            projectCode: code,
            name: projectName,
            clientOrSite: 'R&D / Production Lab',
            managerName: employeeName,
            startDate: issueDate,
            status: ProjectStatus.active,
            remarks: 'Imported from $fileName',
          );
          _projects.insert(0, project);
          projectByKey[projectKey] = project;
          projectsCreated++;
        }

        final String cleanSr = srRaw.replaceAll(RegExp(r'\.0+$'), '').trim();
        final String slipNo =
        cleanSr.isNotEmpty ? 'ISS-SR-$cleanSr' : 'ISS-IMP-$rowSeq';

        if (existingSlipNos.contains(slipNo.toLowerCase())) {
          continue;
        }

        ProductModel? matchedProduct;
        for (final p in existingProducts) {
          if (p.productName.trim().toLowerCase() == descLower) {
            matchedProduct = p;
            break;
          }
        }

        final String skuCode = matchedProduct?.skuCode ??
            (cleanSr.isNotEmpty
                ? 'SR-${cleanSr.padLeft(3, '0')}'
                : 'IMP-${rowSeq.toString().padLeft(3, '0')}');

        final String rateNote = rate > 0
            ? 'Rate: ₹${rate.toStringAsFixed(rate == rate.roundToDouble() ? 0 : 2)}'
            : '';
        final String remarks = [
          if (rateNote.isNotEmpty) rateNote,
          'Imported from $fileName ($sheetName)',
        ].join(' | ');

        final log = ProjectMaterialLogModel(
          id: 'plog_${baseStamp}_$rowSeq',
          txnNo: slipNo,
          projectId: project.id,
          type: ProjectTxnType.materialIssue,
          productId: matchedProduct?.id ?? 'imp_prod_$rowSeq',
          skuCode: skuCode,
          productName: descRaw,
          uom: parsedQty.uom,
          quantity: parsedQty.qty,
          unitCost: effectiveUnitCost,
          handledBy: employeeName,
          date: issueDate,
          remarks: remarks,
        );

        _logs.add(log);
        existingSlipNos.add(slipNo.toLowerCase());
        itemsLogged++;
      }
    }

    _logs.sort((a, b) => b.date.compareTo(a.date));
    notifyListeners();

    await _syncProjectsBulkToBackend();

    return (
    projectsCreated: projectsCreated,
    itemsLogged: itemsLogged,
    message:
    'Imported $projectsCreated project(s) with $itemsLogged issued item(s) from "$fileName".',
    );
  }

  // ==========================================================================
  // PRIVATE MYSQL PERSISTENCE HELPERS
  // ==========================================================================
  Map<String, dynamic> _projectToPayload(ProjectModel p) => {
    'id': p.id,
    'project_code': p.projectCode,
    'name': p.name,
    'client_or_site': p.clientOrSite,
    'manager_name': p.managerName,
    'start_date': p.startDate.toIso8601String(),
    'status': p.status.name,
    'remarks': p.remarks,
  };

  Map<String, dynamic> _logToPayload(ProjectMaterialLogModel l) => {
    'id': l.id,
    'txn_no': l.txnNo,
    'project_id': l.projectId,
    'type': l.type.name,
    'product_id': l.productId,
    'sku_code': l.skuCode,
    'product_name': l.productName,
    'uom': l.uom,
    'quantity': l.quantity,
    'unit_cost': l.unitCost,
    'handled_by': l.handledBy,
    'date': l.date.toIso8601String(),
    'remarks': l.remarks,
  };

  Future<void> _persistProject(ProjectModel p) async {
    try {
      await http
          .post(
        Uri.parse('$_apiBaseUrl/projects'),
        headers: _headers,
        body: jsonEncode(_projectToPayload(p)),
      )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> _persistProjectLog(ProjectMaterialLogModel l) async {
    try {
      await http
          .post(
        Uri.parse('$_apiBaseUrl/projects/logs'),
        headers: _headers,
        body: jsonEncode(_logToPayload(l)),
      )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> _syncProjectsBulkToBackend() async {
    try {
      await http
          .post(
        Uri.parse('$_apiBaseUrl/bulk-sync'),
        headers: _headers,
        body: jsonEncode({
          'projects': _projects.map(_projectToPayload).toList(),
          'projectLogs': _logs.map(_logToPayload).toList(),
        }),
      )
          .timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  static ({int qty, String uom}) _parseQtyAndUom(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return (qty: 1, uom: 'Pcs');

    final match =
    RegExp(r'^([0-9]+(?:\.[0-9]+)?)\s*([a-zA-Z]*)$').firstMatch(cleaned);
    if (match != null) {
      final double numVal = double.tryParse(match.group(1)!) ?? 1;
      final String unitRaw = (match.group(2) ?? '').trim();
      final String uom = unitRaw.isEmpty ? 'Pcs' : unitRaw.toLowerCase();
      return (qty: max(1, numVal.round()), uom: uom);
    }

    final digitsOnly = cleaned.replaceAll(RegExp(r'[^0-9.]'), '');
    final double parsed = double.tryParse(digitsOnly) ?? 1;
    return (qty: max(1, parsed.round()), uom: 'Pcs');
  }

  static double _parseDouble(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.-]'), '');
    return double.tryParse(cleaned) ?? 0.0;
  }

  static DateTime _parseDate(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return DateTime.now();

    final double? serial = double.tryParse(cleaned);
    if (serial != null && serial >= 25000 && serial <= 80000) {
      final int days = serial.floor();
      final int millis = ((serial - days) * 86400000).round();
      return DateTime(1899, 12, 30)
          .add(Duration(days: days, milliseconds: millis));
    }

    final parsed = DateTime.tryParse(cleaned);
    if (parsed != null) return parsed;
    final isoLike = DateTime.tryParse(cleaned.replaceFirst(' ', 'T'));
    return isoLike ?? DateTime.now();
  }

  static String _readCell(CellValue? val) {
    if (val == null) return '';
    return switch (val) {
      TextCellValue(:final value) => value.toString(),
      IntCellValue(:final value) => value.toString(),
      DoubleCellValue(:final value) => value.toString(),
      BoolCellValue(:final value) => value.toString(),
      FormulaCellValue() => '',
      DateCellValue(:final year, :final month, :final day) =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
      DateTimeCellValue(
          :final year,
          :final month,
          :final day,
          :final hour,
          :final minute,
          :final second,
      ) =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}T${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:${second.toString().padLeft(2, '0')}',
      TimeCellValue(:final hour, :final minute, :final second) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}:${second.toString().padLeft(2, '0')}',
    };
  }
}