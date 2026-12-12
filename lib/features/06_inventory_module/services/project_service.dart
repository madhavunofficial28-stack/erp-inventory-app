import 'dart:convert';
import 'dart:typed_data';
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

  String get _apiBaseUrl =>
      '${InventoryService.instance.rootApiBaseUrl}/inventory';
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
          startDate:
          DateTime.tryParse('${j['start_date'] ?? ''}') ?? DateTime.now(),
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
    _patchProjectStatus(projectId, newStatus);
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
  // SERVER-SIDE PROJECT EXCEL IMPORT (`/api/inventory/projects/import-excel`)
  // ==========================================================================
  Future<({int projectsCreated, int itemsLogged, String message})>
  importProjectsFromExcelBytes(
      Uint8List bytes, {
        required String fileName,
      }) async {
    final res = await http
        .post(
      Uri.parse('$_apiBaseUrl/projects/import-excel'),
      headers: _headers,
      body: jsonEncode({
        'fileBase64': base64Encode(bytes),
        'fileName': fileName,
      }),
    )
        .timeout(const Duration(seconds: 30));

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200 || body['success'] != true) {
      throw Exception(
        body['message']?.toString() ?? 'Project Excel import failed.',
      );
    }

    await InventoryService.instance.syncFromBackend();

    return (
    projectsCreated: (body['projectsCreated'] as num?)?.toInt() ?? 0,
    itemsLogged: (body['itemsLogged'] as num?)?.toInt() ?? 0,
    message: body['message']?.toString() ??
        'Projects imported successfully from "$fileName".',
    );
  }

  // ==========================================================================
  // PRIVATE MYSQL API HELPERS
  // ==========================================================================
  Future<void> _persistProject(ProjectModel p) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/projects'),
        headers: _headers,
        body: jsonEncode({
          'id': p.id,
          'project_code': p.projectCode,
          'name': p.name,
          'client_or_site': p.clientOrSite,
          'manager_name': p.managerName,
          'start_date': p.startDate.toIso8601String(),
          'status': p.status.name,
          'remarks': p.remarks,
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 || res.statusCode == 201) {
        await InventoryService.instance.syncFromBackend();
      }
    } catch (e) {
      debugPrint('[PROJECT_SAVE] Error: $e');
    }
  }

  Future<void> _patchProjectStatus(
      String projectId,
      ProjectStatus status,
      ) async {
    try {
      await http
          .patch(
        Uri.parse(
            '$_apiBaseUrl/projects/${Uri.encodeComponent(projectId)}/status'),
        headers: _headers,
        body: jsonEncode({'status': status.name}),
      )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('[PROJECT_STATUS_PATCH] Error: $e');
    }
  }

  Future<void> _persistProjectLog(ProjectMaterialLogModel l) async {
    try {
      await http
          .post(
        Uri.parse('$_apiBaseUrl/projects/logs'),
        headers: _headers,
        body: jsonEncode({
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
        }),
      )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('[PROJECT_LOG_SAVE] Error: $e');
    }
  }
}