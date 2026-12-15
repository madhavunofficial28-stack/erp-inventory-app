import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/inventory_models.dart';
import '../theme/inventory_theme.dart';
import 'project_service.dart';

class ExcelImportSummary {
  final String fileName;
  final int categoriesAdded;
  final int subCategoriesAdded;
  final int warehousesAdded;
  final int binsAdded;
  final int productsAdded;
  final int productsUpdated;
  final int transactionsAdded;
  final List<String> skippedRows;
  final bool wasOverwritten;

  const ExcelImportSummary({
    required this.fileName,
    this.categoriesAdded = 0,
    this.subCategoriesAdded = 0,
    this.warehousesAdded = 0,
    this.binsAdded = 0,
    this.productsAdded = 0,
    this.productsUpdated = 0,
    this.transactionsAdded = 0,
    this.skippedRows = const [],
    this.wasOverwritten = false,
  });

  factory ExcelImportSummary.fromJson(Map<String, dynamic> j) =>
      ExcelImportSummary(
        fileName: (j['fileName'] ?? '').toString(),
        categoriesAdded: (j['categoriesAdded'] as num?)?.toInt() ?? 0,
        subCategoriesAdded: (j['subCategoriesAdded'] as num?)?.toInt() ?? 0,
        warehousesAdded: (j['warehousesAdded'] as num?)?.toInt() ?? 0,
        binsAdded: (j['binsAdded'] as num?)?.toInt() ?? 0,
        productsAdded: (j['productsAdded'] as num?)?.toInt() ?? 0,
        productsUpdated: (j['productsUpdated'] as num?)?.toInt() ?? 0,
        transactionsAdded: (j['transactionsAdded'] as num?)?.toInt() ?? 0,
        skippedRows: (j['skippedRows'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        wasOverwritten: j['wasOverwritten'] == true,
      );
}

/// Thin Client State & API Service for Inventory Module:
/// - All heavy business logic (Excel import, stock approvals, cascade renames,
///   project returns, and ledger updates) runs atomically on Node.js + MySQL.
/// - Flutter only manages UI state, filters, and API calls.
class InventoryService extends ChangeNotifier {
  static InventoryService? _instance;
  static InventoryService get instance =>
      _instance ??= InventoryService._internal();
  factory InventoryService() => instance;

  InventoryService._internal() {
    _initializeEmptyState();
  }

  static String get defaultRootApiUrl {
    const prodUrl = 'https://erp-inv-pur-backend-production.up.railway.app/api';
    if (kIsWeb) return prodUrl;
    if (defaultTargetPlatform == TargetPlatform.android) {
      return prodUrl;
    }
    return prodUrl;
  }

  // Backend Connection State
  String _rootApiUrl = defaultRootApiUrl;
  String? _authToken;
  int _companyId = 1;
  bool _isBackendConnected = false;
  bool _isSyncing = false;
  bool _isImportingExcel = false;
  Set<String>? _importedFileNames;
  Set<String> get _trackedImportedFiles => _importedFileNames ??= <String>{};

  String get rootApiBaseUrl => _rootApiUrl;
  String get _apiBaseUrl => '$_rootApiUrl/inventory';
  bool get isBackendConnected => _isBackendConnected;
  bool get isSyncing => _isSyncing;
  bool get isImportingExcel => _isImportingExcel;
  Set<String> get importedFileNames => Set.unmodifiable(_trackedImportedFiles);

  bool hasImportedFile(String fileName) {
    final normalized = fileName.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    if (_trackedImportedFiles.contains(normalized)) return true;

    final marker = 'imported from $normalized';
    if (_transactions.any((t) => t.remarks.toLowerCase().contains(marker))) {
      return true;
    }
    if (_categories.any((c) => c.description.toLowerCase().contains(marker))) {
      return true;
    }
    return false;
  }

  // Theme & Navigation State
  bool _isDarkMode = false;
  bool get isDarkMode => _isDarkMode;
  InvPalette get palette => InvPalette(isDark: _isDarkMode);

  int _activeTabIndex = 0;
  int get activeTabIndex => _activeTabIndex;

  String _globalSearchQuery = '';
  String get globalSearchQuery => _globalSearchQuery;

  String _productCategoryFilter = 'All';
  String get productCategoryFilter => _productCategoryFilter;

  String _productWarehouseFilter = 'All';
  String get productWarehouseFilter => _productWarehouseFilter;

  String _productHealthFilter = 'All';
  String get productHealthFilter => _productHealthFilter;

  String? _skuLedgerFilter;
  String? get skuLedgerFilter => _skuLedgerFilter;

  String? _selectedWarehouseId;
  String? get selectedWarehouseId => _selectedWarehouseId;

  late List<WarehouseModel> _warehouses;
  late List<CategoryModel> _categories;
  late List<ProductModel> _products;
  late List<StockTransactionModel> _transactions;
  late List<ProductRequestModel> _productRequests;
  late List<StockRequestModel> _stockRequests;

  final Map<String, List<String>> _subCategoriesByCategory = {};

  List<WarehouseModel> get warehouses => List.unmodifiable(_warehouses);
  List<CategoryModel> get categories => List.unmodifiable(_categories);
  List<String> get categoryNames => _categories.map((c) => c.name).toList();
  List<ProductModel> get products => List.unmodifiable(_products);
  List<StockTransactionModel> get transactions =>
      List.unmodifiable(_transactions);
  List<ProductRequestModel> get productRequests =>
      List.unmodifiable(_productRequests);
  int get pendingRequestCount =>
      _productRequests.where((r) => r.status == RequestStatus.pending).length;
  List<StockRequestModel> get stockRequests =>
      List.unmodifiable(_stockRequests);
  int get pendingStockRequestCount => _stockRequests
      .where((r) => r.status == StockApprovalStatus.pending)
      .length;

  Map<String, String> get authHeaders => _headers;
  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'x-company-id': '$_companyId',
    if (_authToken != null && _authToken!.isNotEmpty)
      'Authorization': 'Bearer $_authToken',
  };

  /// Called automatically by InventoryHubScreen.initState()
  Future<void> configureAndSync({
    String? apiBaseUrl,
    String? authToken,
    int? companyId,
  }) async {
    if (apiBaseUrl != null && apiBaseUrl.trim().isNotEmpty) {
      var clean = apiBaseUrl.trim().replaceAll(RegExp(r'/$'), '');
      if (clean.endsWith('/api/inventory')) {
        clean = clean.substring(0, clean.length - '/inventory'.length);
      } else if (!clean.endsWith('/api')) {
        clean = '$clean/api';
      }
      _rootApiUrl = clean;
    }
    if (authToken != null) _authToken = authToken;
    if (companyId != null) _companyId = companyId;
    await syncFromBackend();
  }

  /// Fetches live Warehouses, Categories, Sub-Categories, Products, Requests, Projects, and Ledger
  Future<void> syncFromBackend() async {
    if (_isSyncing) return;
    _isSyncing = true;
    await Future<void>.delayed(Duration.zero);
    notifyListeners();

    try {
      final catalogueRes = await http
          .get(Uri.parse('$_apiBaseUrl/catalogue'), headers: _headers)
          .timeout(const Duration(seconds: 12));

      final ledgerRes = await http
          .get(Uri.parse('$_apiBaseUrl/ledger'), headers: _headers)
          .timeout(const Duration(seconds: 12));

      if (catalogueRes.statusCode == 200 && ledgerRes.statusCode == 200) {
        final catJson = jsonDecode(catalogueRes.body) as Map<String, dynamic>;
        final ledJson = jsonDecode(ledgerRes.body) as Map<String, dynamic>;

        if (catJson['success'] == true) {
          _warehouses = (catJson['warehouses'] as List<dynamic>? ?? [])
              .map((e) => WarehouseModel.fromJson(e as Map<String, dynamic>))
              .toList();

          if (_warehouses.isEmpty) {
            _selectedWarehouseId = null;
          } else if (_selectedWarehouseId == null ||
              !_warehouses.any((w) => w.id == _selectedWarehouseId)) {
            _selectedWarehouseId = _warehouses.first.id;
          }

          _categories = (catJson['categories'] as List<dynamic>? ?? [])
              .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
              .toList();

          _products = (catJson['products'] as List<dynamic>? ?? [])
              .map((e) => ProductModel.fromJson(e as Map<String, dynamic>))
              .toList();

          _subCategoriesByCategory.clear();
          final rawSubMap = catJson['subCategories'];
          if (rawSubMap is Map) {
            rawSubMap.forEach((k, v) {
              final key = k.toString().trim().toLowerCase();
              if (key.isNotEmpty && v is List) {
                _subCategoriesByCategory[key] =
                    v.map((e) => e.toString()).toList();
              }
            });
          }

          _productRequests =
              (catJson['productRequests'] as List<dynamic>? ?? [])
                  .map((e) =>
                  _productRequestFromJson(e as Map<String, dynamic>))
                  .toList();

          _stockRequests = (catJson['stockRequests'] as List<dynamic>? ?? [])
              .map((e) => _stockRequestFromJson(e as Map<String, dynamic>))
              .toList();

          ProjectService.instance.loadFromBackendJson(
            catJson['projects'] as List<dynamic>? ?? [],
            catJson['projectLogs'] as List<dynamic>? ?? [],
          );
        }

        if (ledJson['success'] == true) {
          _transactions = (ledJson['ledger'] as List<dynamic>? ?? [])
              .map((e) =>
              StockTransactionModel.fromJson(e as Map<String, dynamic>))
              .toList();
        }

        _isBackendConnected = true;
      } else {
        _isBackendConnected = false;
      }
    } catch (e) {
      debugPrint('[INVENTORY_SYNC] Offline or error: $e');
      _isBackendConnected = false;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  // ==========================================================================
  // UI NAVIGATION & FILTER STATE
  // ==========================================================================
  void toggleTheme() {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
  }

  void setGlobalSearch(String query) {
    _globalSearchQuery = query.trim();
    if (_globalSearchQuery.isNotEmpty && _activeTabIndex == 0) {
      _activeTabIndex = 1;
    }
    notifyListeners();
  }

  void navigateToTab(
      int index, {
        String? healthFilter,
        String? categoryFilter,
        String? warehouseFilter,
        String? skuForLedger,
        String? warehouseIdForBins,
      }) {
    _activeTabIndex = index;
    if (healthFilter != null) _productHealthFilter = healthFilter;
    if (categoryFilter != null) _productCategoryFilter = categoryFilter;
    if (warehouseFilter != null) _productWarehouseFilter = warehouseFilter;
    _skuLedgerFilter = skuForLedger;
    if (warehouseIdForBins != null) _selectedWarehouseId = warehouseIdForBins;
    notifyListeners();
  }

  void updateProductFilters({
    String? category,
    String? warehouse,
    String? health,
  }) {
    if (category != null) _productCategoryFilter = category;
    if (warehouse != null) _productWarehouseFilter = warehouse;
    if (health != null) _productHealthFilter = health;
    notifyListeners();
  }

  void resetAllFilters() {
    _globalSearchQuery = '';
    _productCategoryFilter = 'All';
    _productWarehouseFilter = 'All';
    _productHealthFilter = 'All';
    _skuLedgerFilter = null;
    notifyListeners();
  }

  void selectWarehouseForBins(String warehouseId) {
    _selectedWarehouseId = warehouseId;
    notifyListeners();
  }

  // ==========================================================================
  // SERVER-SIDE EXCEL (.xlsx) IMPORT (`/api/inventory/import-excel`)
  // ==========================================================================
  Future<ExcelImportSummary?> importFromExcel({
    Future<bool> Function(String fileName)? onDuplicateFile,
  }) async {
    if (_isImportingExcel) return null;

    _isImportingExcel = true;
    notifyListeners();

    try {
      await Future<void>.delayed(Duration.zero);

      final FilePickerResult? picked = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return null;

      final PlatformFile file = picked.files.first;
      final String ext = (file.extension ?? '').toLowerCase();
      if (ext != 'xlsx') {
        throw Exception(
          'Wrong file format! Only valid Excel (.xlsx) files are allowed.',
        );
      }

      final Uint8List? bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Unable to read ${file.name} (bytes empty/null).');
      }

      final String base64File = base64Encode(bytes);

      Future<http.Response> sendImport({required bool overwrite}) {
        return http
            .post(
          Uri.parse('$_apiBaseUrl/import-excel'),
          headers: _headers,
          body: jsonEncode({
            'fileBase64': base64File,
            'fileName': file.name,
            'overwrite': overwrite,
          }),
        )
            .timeout(const Duration(seconds: 45));
      }

      http.Response res = await sendImport(overwrite: false);
      Map<String, dynamic> body = jsonDecode(res.body) as Map<String, dynamic>;

      // Handle server-detected duplicate file confirmation
      if (res.statusCode == 409 && body['isDuplicate'] == true) {
        if (onDuplicateFile == null) {
          throw Exception(
            body['message']?.toString() ??
                'File "${file.name}" is already imported.',
          );
        }
        final bool shouldOverwrite = await onDuplicateFile(file.name);
        if (!shouldOverwrite) return null;

        await Future<void>.delayed(const Duration(milliseconds: 150));
        res = await sendImport(overwrite: true);
        body = jsonDecode(res.body) as Map<String, dynamic>;
      }

      if (res.statusCode != 200 || body['success'] != true) {
        throw Exception(
          body['message']?.toString() ?? 'Excel import failed on server.',
        );
      }

      _trackedImportedFiles.add(file.name.trim().toLowerCase());
      _isBackendConnected = true;
      await syncFromBackend();

      final summaryJson = body['summary'] as Map<String, dynamic>? ?? {};
      return ExcelImportSummary.fromJson(summaryJson);
    } finally {
      _isImportingExcel = false;
      notifyListeners();
    }
  }

  /// Retained for backward compatibility if any screen invokes it directly
  Future<void> pushBulkSyncToBackend() async {
    await syncFromBackend();
  }

  // ==========================================================================
  // BIN NORMALIZATION & SUB-CATEGORY HELPERS
  // ==========================================================================
  static String normalizeBinGroup(String rawBin) {
    final cleaned = rawBin.trim();
    if (cleaned.isEmpty) return '';
    final match = RegExp(
      r'(L\d+)[\s\-/]*(S\d+)',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (match != null) {
      return '${match.group(1)!.toUpperCase()}-${match.group(2)!.toUpperCase()}';
    }
    return cleaned
        .replaceAll(RegExp(r'[\s\-/]*ALL$', caseSensitive: false), '')
        .replaceAll(RegExp(r'-+$'), '');
  }

  static bool matchesBinGroup(String productBinCode, String selectedBinCode) {
    return normalizeBinGroup(productBinCode).toLowerCase() ==
        normalizeBinGroup(selectedBinCode).toLowerCase();
  }

  List<String> getSubCategories(String categoryName) {
    final key = categoryName.trim().toLowerCase();
    final List<String> list = List<String>.from(
      _subCategoriesByCategory[key] ?? [],
    );

    for (final p in _products) {
      if (p.category.trim().toLowerCase() == key) {
        final sc =
        p.subCategory.trim().isEmpty ? 'General' : p.subCategory.trim();
        if (!list.any((e) => e.toLowerCase() == sc.toLowerCase())) {
          list.add(sc);
        }
      }
    }
    return list;
  }

  Future<void> addSubCategory(
      String categoryName,
      String subCategoryName,
      ) async {
    final cleanSub = subCategoryName.trim();
    if (cleanSub.isEmpty) return;

    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/sub-categories'),
        headers: _headers,
        body: jsonEncode({
          'category_name': categoryName.trim(),
          'sub_category_name': cleanSub,
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 || res.statusCode == 201) {
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[ADD_SUB_CATEGORY] Error: $e');
    }
  }

  Future<void> deleteSubCategory(
      String categoryName,
      String subCategoryName,
      ) async {
    try {
      final res = await http
          .delete(
        Uri.parse('$_apiBaseUrl/sub-categories'),
        headers: _headers,
        body: jsonEncode({
          'category_name': categoryName.trim(),
          'sub_category_name': subCategoryName.trim(),
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[DELETE_SUB_CATEGORY] Error: $e');
    }
  }

  // ==========================================================================
  // COMPUTED MIS ANALYTICS & DASHBOARD SUMMARY (READ-ONLY UI METRICS)
  // ==========================================================================
  MisDashboardSummary getMisSummary() {
    final double totalVal =
    _products.fold(0.0, (sum, item) => sum + item.totalValuation);
    final int totalSkus = _products.length;
    final int healthy =
        _products.where((p) => p.health == StockHealth.inStock).length;
    final int low =
        _products.where((p) => p.health == StockHealth.lowStock).length;
    final int out =
        _products.where((p) => p.health == StockHealth.outOfStock).length;

    final DateTime now = DateTime.now();
    final int todayIn = _transactions
        .where((t) =>
    t.type == TxnType.inwardGrn &&
        t.timestamp.year == now.year &&
        t.timestamp.month == now.month &&
        t.timestamp.day == now.day)
        .length;
    final int todayOut = _transactions
        .where((t) =>
    t.type == TxnType.materialIssue &&
        t.timestamp.year == now.year &&
        t.timestamp.month == now.month &&
        t.timestamp.day == now.day)
        .length;

    final List<String> cats = _categories.map((c) => c.name).toList();
    final List<CategoryValuationMetric> catMetrics = cats.map((catName) {
      final list = _products.where((p) => p.category == catName).toList();
      final double val = list.fold(0.0, (s, p) => s + p.totalValuation);
      final int units = list.fold(0, (s, p) => s + p.currentStock);
      final double pct = totalVal > 0 ? (val / totalVal) * 100.0 : 0.0;
      return CategoryValuationMetric(
        category: catName,
        skuCount: list.length,
        totalUnits: units,
        totalValue: val,
        percentage: pct,
      );
    }).toList();

    return MisDashboardSummary(
      totalValuation: totalVal,
      totalSkus: totalSkus,
      healthySkus: healthy,
      lowStockCount: low,
      outOfStockCount: out,
      todayInwardCount: todayIn,
      todayOutwardCount: todayOut,
      monthlyTrends: const [],
      categoryBreakdown: catMetrics,
    );
  }

  List<ProductModel> get criticalWatchlist =>
      _products.where((p) => p.health != StockHealth.inStock).toList();

  // ==========================================================================
  // FORM PREVIEW CODE GENERATORS (UI PRE-FILLS)
  // ==========================================================================
  String generateAutoSku(String category, {String subCategory = ''}) {
    final cleanCat = category.trim();
    final cleanSub = subCategory.trim();

    // 1. Category 2-letter prefix (matches backend stock-register format)
    final catPrefix = switch (cleanCat.toLowerCase()) {
      'raw material' => 'RM',
      'finished goods' => 'FG',
      'spare parts' => 'SP',
      'packaging' => 'PK',
      'assets' => 'AS',
      _ => cleanCat
          .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
          .toUpperCase()
          .padRight(2, 'X')
          .substring(0, 2),
    };

    // 2. Sub-Category 3-letter prefix (e.g., "Demo Unit" -> "DEM")
    final subPrefix = cleanSub.isEmpty
        ? 'GEN'
        : cleanSub
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
        .toUpperCase()
        .padRight(3, 'X')
        .substring(0, 3);

    final basePrefix = '$catPrefix-$subPrefix-';

    // 3. Find highest existing number for this prefix or same Category + Sub-Category
    int maxSeq = 0;
    int subCatCount = 0;

    for (final p in _products) {
      final skuUpper = p.skuCode.trim().toUpperCase();
      if (skuUpper.startsWith(basePrefix)) {
        final tail = skuUpper.substring(basePrefix.length);
        final numMatch = RegExp(r'^(\d+)').firstMatch(tail);
        if (numMatch != null) {
          final n = int.tryParse(numMatch.group(1)!) ?? 0;
          if (n > maxSeq) maxSeq = n;
        }
      }

      if (cleanCat.isNotEmpty &&
          cleanSub.isNotEmpty &&
          p.category.trim().toLowerCase() == cleanCat.toLowerCase() &&
          (p.subCategory.trim().isEmpty
              ? 'general'
              : p.subCategory.trim().toLowerCase()) ==
              cleanSub.toLowerCase()) {
        subCatCount++;
      }
    }

    int nextNum = (maxSeq > subCatCount ? maxSeq : subCatCount) + 1;
    String candidate = '$basePrefix${nextNum.toString().padLeft(2, '0')}';

    // Guarantee uniqueness
    while (_products.any(
          (p) => p.skuCode.trim().toUpperCase() == candidate,
    )) {
      nextNum++;
      candidate = '$basePrefix${nextNum.toString().padLeft(2, '0')}';
    }

    return candidate;
  }

  String generateNextIssueSlip() {
    final posted =
        _transactions.where((t) => t.type == TxnType.materialIssue).length;
    final queued = _stockRequests
        .where((r) => r.type == StockRequestType.materialIssue)
        .length;
    int num = 1101 + posted + queued;
    String code =
        'ISS-${DateTime.now().year}-${num.toString().padLeft(4, '0')}';
    while (_stockRequests.any((r) => r.voucherNo == code) ||
        _transactions.any((t) => t.referenceDocNo == code)) {
      num++;
      code = 'ISS-${DateTime.now().year}-${num.toString().padLeft(4, '0')}';
    }
    return code;
  }

  String generateNextAdjustmentSlip() {
    final posted =
        _transactions.where((t) => t.type == TxnType.adjustment).length;
    final queued = _stockRequests
        .where((r) =>
    r.type == StockRequestType.damageAdjustment ||
        r.type == StockRequestType.projectReturn)
        .length;
    int num = 101 + posted + queued;
    String code = 'ADJ-${DateTime.now().year}-$num';
    while (_stockRequests.any((r) => r.voucherNo == code) ||
        _transactions.any((t) => t.referenceDocNo == code)) {
      num++;
      code = 'ADJ-${DateTime.now().year}-$num';
    }
    return code;
  }

  String generateNextMaterialRequestSlip() {
    final queued = _stockRequests
        .where((r) => r.type == StockRequestType.materialRequest)
        .length;
    int num = 101 + queued;
    String code = 'MRQ-${DateTime.now().year}-$num';
    while (_stockRequests.any((r) => r.voucherNo == code)) {
      num++;
      code = 'MRQ-${DateTime.now().year}-$num';
    }
    return code;
  }

  String generateNextGrnPoRef() {
    final count =
        _transactions.where((t) => t.type == TxnType.inwardGrn).length;
    return 'GRN-PO-${(2041 + count).toString().padLeft(4, '0')}';
  }

  String generateNextRequestNo() {
    return 'PR-${DateTime.now().year}-${(101 + _productRequests.length).toString().padLeft(3, '0')}';
  }

  String generateNextCategoryCode([List<CategoryModel>? sourceList]) {
    final list = sourceList ?? _categories;
    final usedCodes =
    list.map((c) => c.categoryCode.trim().toUpperCase()).toSet();
    int nextNum = 1;
    while (usedCodes.contains('CAT-${nextNum.toString().padLeft(2, '0')}')) {
      nextNum++;
    }
    return 'CAT-${nextNum.toString().padLeft(2, '0')}';
  }

  // ==========================================================================
  // WAREHOUSE, BIN & CATEGORY CRUD (NODE.JS ATOMIC ENDPOINTS)
  // ==========================================================================
  Future<void> addWarehouse({
    required String warehouseCode,
    required String name,
    required String type,
    required String managerName,
    required int maxCapacity,
    List<String> initialBinCodes = const [],
  }) async {
    final newId = 'WH-${DateTime.now().millisecondsSinceEpoch}';
    final int perBinCap = initialBinCodes.isNotEmpty
        ? (maxCapacity ~/ initialBinCodes.length).clamp(50, maxCapacity)
        : maxCapacity;

    final bins = initialBinCodes.asMap().entries.map((entry) {
      final parts = entry.value
          .split('-')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      return {
        'id': 'BIN-${DateTime.now().millisecondsSinceEpoch}-${entry.key}',
        'warehouse_id': newId,
        'zone_code': parts.isNotEmpty ? parts[0] : 'Z1',
        'rack_code': parts.length > 1 ? parts[1] : 'R01',
        'bin_code': parts.length > 2
            ? parts.sublist(2).join('-')
            : 'B0${entry.key + 1}',
        'capacity_units': perBinCap,
      };
    }).toList();

    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/warehouses'),
        headers: _headers,
        body: jsonEncode({
          'id': newId,
          'warehouse_code': warehouseCode,
          'name': name,
          'type': type,
          'manager_name': managerName,
          'max_capacity': maxCapacity,
          'status': 'Active',
          'bins': bins,
        }),
      )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200 || res.statusCode == 201) {
        _isBackendConnected = true;
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[ADD_WAREHOUSE] Error: $e');
    }
  }

  Future<void> deleteWarehouse(String warehouseId) async {
    try {
      final res = await http
          .delete(
        Uri.parse(
            '$_apiBaseUrl/warehouses/${Uri.encodeComponent(warehouseId)}'),
        headers: _headers,
      )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[DELETE_WAREHOUSE] Error: $e');
    }
  }

  Future<({bool success, String message})> addBinsToWarehouse(
      String warehouseId,
      String rawBinInput, {
        int capacityUnits = 500,
      }) async {
    final int whIndex = _warehouses.indexWhere((w) => w.id == warehouseId);
    if (whIndex == -1) {
      return (success: false, message: 'Warehouse not found.');
    }

    final List<String> entries = rawBinInput
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    if (entries.isEmpty) {
      return (success: false, message: 'Please enter at least one bin code.');
    }

    final targetWh = _warehouses[whIndex];
    final int baseStamp = DateTime.now().millisecondsSinceEpoch;
    final List<dynamic> newBinsPayload = [];
    int skippedCount = 0;

    for (int i = 0; i < entries.length; i++) {
    final String normalized = normalizeBinGroup(entries[i]);
    if (normalized.isEmpty) continue;

    final bool alreadyExists = targetWh.bins.any(
    (b) => matchesBinGroup(b.fullBinCode, normalized),
    );
    if (alreadyExists) {
    skippedCount++;
    continue;
    }

    final parts = normalized
        .split('-')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    newBinsPayload.add({
    'id': 'BIN-${baseStamp}_$i',
    'warehouse_id': targetWh.id,
    'zone_code': parts.isNotEmpty ? parts[0] : 'Z1',
    'rack_code': parts.length > 1 ? parts[1] : 'R01',
    'bin_code': parts.length > 2 ? parts.sublist(2).join('-') : 'ALL',
    'capacity_units': capacityUnits,
    });
    }

    if (newBinsPayload.isEmpty) {
    return (
    success: false,
    message: 'Entered bin(s) already exist in ${targetWh.name}.',
    );
    }

    try {
    final res = await http
        .post(
    Uri.parse(
    '$_apiBaseUrl/warehouses/${Uri.encodeComponent(warehouseId)}/bins'),
    headers: _headers,
    body: jsonEncode({'bins': newBinsPayload}),
    )
        .timeout(const Duration(seconds: 8));
    if (res.statusCode == 200 || res.statusCode == 201) {
    await syncFromBackend();
    final String skipNote =
    skippedCount > 0 ? ' ($skippedCount duplicate skipped)' : '';
    return (
    success: true,
    message:
    '${newBinsPayload.length} bin(s) added to ${targetWh.name}$skipNote.',
    );
    }
    return (success: false, message: 'Failed to add bins on server.');
    } catch (e) {
    return (success: false, message: 'Server error: $e');
    }
  }

  Future<void> deleteBinFromWarehouse(
      String warehouseId,
      String binCode,
      ) async {
    final int whIndex = _warehouses.indexWhere((w) => w.id == warehouseId);
    if (whIndex == -1) return;

    final List<String> binIdsToDelete = _warehouses[whIndex]
        .bins
        .where((b) => matchesBinGroup(b.fullBinCode, binCode))
        .map((b) => b.id)
        .toList();

    for (final binId in binIdsToDelete) {
      try {
        await http
            .delete(
          Uri.parse('$_apiBaseUrl/bins/${Uri.encodeComponent(binId)}'),
          headers: _headers,
        )
            .timeout(const Duration(seconds: 6));
      } catch (e) {
        debugPrint('[DELETE_BIN] Error: $e');
      }
    }
    await syncFromBackend();
  }

  Future<({bool success, String message})> updateWarehouse({
    required String warehouseId,
    required String warehouseCode,
    required String name,
    required String type,
    required String managerName,
  }) async {
    try {
      final res = await http
          .put(
        Uri.parse(
            '$_apiBaseUrl/warehouses/${Uri.encodeComponent(warehouseId)}'),
        headers: _headers,
        body: jsonEncode({
          'warehouse_code': warehouseCode.trim().toUpperCase(),
          'name': name.trim(),
          'type': type.trim(),
          'manager_name': managerName.trim(),
        }),
      )
          .timeout(const Duration(seconds: 8));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        await syncFromBackend();
        return (
        success: true,
        message: body['message']?.toString() ?? 'Warehouse updated.',
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Failed to update warehouse.',
      );
    } catch (e) {
      return (success: false, message: 'Server unreachable: $e');
    }
  }

  Future<({bool success, String message, String? updatedBinLabel})>
  renameBinInWarehouse({
    required String warehouseId,
    required String oldBinCode,
    required String newBinCode,
  }) async {
    try {
      final res = await http
          .put(
        Uri.parse(
            '$_apiBaseUrl/warehouses/${Uri.encodeComponent(warehouseId)}/bins/rename'),
        headers: _headers,
        body: jsonEncode({
          'old_bin_code': oldBinCode,
          'new_bin_code': newBinCode,
        }),
      )
          .timeout(const Duration(seconds: 8));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        await syncFromBackend();
        return (
        success: true,
        message: body['message']?.toString() ?? 'Rack Bin renamed.',
        updatedBinLabel: body['updatedBinLabel']?.toString(),
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Failed to rename bin.',
      updatedBinLabel: null,
      );
    } catch (e) {
      return (
      success: false,
      message: 'Server unreachable: $e',
      updatedBinLabel: null,
      );
    }
  }

  Future<void> addCategory({
    required String categoryCode,
    required String name,
    required String description,
  }) async {
    final newId = 'CAT-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/categories'),
        headers: _headers,
        body: jsonEncode({
          'id': newId,
          'category_code': categoryCode,
          'name': name,
          'description': description,
          'status': 'Active',
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 || res.statusCode == 201) {
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[ADD_CATEGORY] Error: $e');
    }
  }

  Future<void> deleteCategory(CategoryModel category) async {
    try {
      final res = await http
          .delete(
        Uri.parse(
            '$_apiBaseUrl/categories/${Uri.encodeComponent(category.name.trim())}'),
        headers: _headers,
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[DELETE_CATEGORY] Error: $e');
    }
  }

  Future<({bool success, String message})> updateCategory({
    required CategoryModel category,
    required String categoryCode,
    required String name,
    required String description,
  }) async {
    try {
      final res = await http
          .put(
        Uri.parse(
            '$_apiBaseUrl/categories/${Uri.encodeComponent(category.id)}'),
        headers: _headers,
        body: jsonEncode({
          'category_code': categoryCode.trim().toUpperCase(),
          'name': name.trim(),
          'description': description.trim(),
        }),
      )
          .timeout(const Duration(seconds: 8));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        await syncFromBackend();
        return (
        success: true,
        message: body['message']?.toString() ?? 'Category updated.',
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Failed to update category.',
      );
    } catch (e) {
      return (success: false, message: 'Server unreachable: $e');
    }
  }

  Future<({bool success, String message, String? updatedSubName})>
  renameSubCategory({
    required String categoryName,
    required String oldSubCategoryName,
    required String newSubCategoryName,
  }) async {
    try {
      final res = await http
          .put(
        Uri.parse('$_apiBaseUrl/sub-categories/rename'),
        headers: _headers,
        body: jsonEncode({
          'category_name': categoryName.trim(),
          'old_sub_category': oldSubCategoryName.trim(),
          'new_sub_category': newSubCategoryName.trim(),
        }),
      )
          .timeout(const Duration(seconds: 8));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        await syncFromBackend();
        return (
        success: true,
        message: body['message']?.toString() ?? 'Sub-Category renamed.',
        updatedSubName: body['updatedSubName']?.toString(),
        );
      }
      return (
      success: false,
      message:
      body['message']?.toString() ?? 'Failed to rename sub-category.',
      updatedSubName: null,
      );
    } catch (e) {
      return (
      success: false,
      message: 'Server unreachable: $e',
      updatedSubName: null,
      );
    }
  }

  // ==========================================================================
  // PRODUCTS, GRN, MATERIAL ISSUE & ADJUSTMENTS (NODE.JS ATOMIC ENDPOINTS)
  // ==========================================================================
  Future<({bool success, String message})> saveProduct(
      ProductModel product, {
        bool isEdit = false,
      }) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/products'),
        headers: _headers,
        body: jsonEncode(_productToPayload(product)),
      )
          .timeout(const Duration(seconds: 8));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if ((res.statusCode == 200 || res.statusCode == 201) &&
          body['success'] == true) {
        _isBackendConnected = true;
        await syncFromBackend();
        return (
        success: true,
        message: body['message']?.toString() ?? 'Product saved successfully.',
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Failed to save product.',
      );
    } catch (e) {
      debugPrint('[SAVE_PRODUCT] Error: $e');
      return (success: false, message: 'Server unreachable: $e');
    }
  }

  Future<void> receiveStockGrn({
    required ProductModel product,
    required int qtyReceived,
    required double unitCost,
    required String supplierName,
    required String poReferenceNo,
    required String targetWarehouseName,
    required String targetBinCode,
    required String receivedBy,
    required String remarks,
  }) async {
    if (qtyReceived <= 0) return;

    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/grn-inward'),
        headers: _headers,
        body: jsonEncode({
          'product_id': product.id,
          'warehouse_id': product.warehouseId,
          'warehouse_name': targetWarehouseName,
          'bin_code': targetBinCode,
          'qty_received': qtyReceived,
          'unit_cost': unitCost,
          'reference_doc_no': poReferenceNo,
          'supplier_name': supplierName,
          'received_by': receivedBy,
          'remarks': remarks,
        }),
      )
          .timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        _isBackendConnected = true;
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[GRN_INWARD] Error: $e');
    }
  }

  Future<({bool success, String message})> recordStockAdjustment({
    required ProductModel product,
    required int qtyDelta,
    required String voucherNo,
    required String reasonType,
    required String reportedBy,
    String projectName = '',
    String remarks = '',
  }) async {
    if (qtyDelta == 0) {
      return (success: false, message: 'Quantity must be greater than 0.');
    }

    final parts = <String>[
      reasonType,
      if (projectName.trim().isNotEmpty) 'Project: ${projectName.trim()}',
      if (remarks.trim().isNotEmpty) remarks.trim(),
    ];

    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/stock-adjustment'),
        headers: _headers,
        body: jsonEncode({
          'product_id': product.id,
          'qty_delta': qtyDelta,
          'voucher_no': voucherNo.trim().isEmpty
              ? generateNextAdjustmentSlip()
              : voucherNo.trim(),
          'reason_type': reasonType,
          'reported_by': reportedBy.trim().isEmpty
              ? 'Store Staff'
              : reportedBy.trim(),
          'remarks': parts.join(' | '),
        }),
      )
          .timeout(const Duration(seconds: 8));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        _isBackendConnected = true;
        await syncFromBackend();
        return (
        success: true,
        message: body['message']?.toString() ??
            '$reasonType posted for ${product.skuCode}.',
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Stock adjustment failed.',
      );
    } catch (e) {
      return (success: false, message: 'Server unreachable: $e');
    }
  }

  int getTotalIssuedQtyForProduct(
      String productId, {
        String? skuCode,
        String projectName = '',
      }) {
    final cleanProject = projectName.trim().toLowerCase();
    final cleanSku = (skuCode ?? '').trim().toLowerCase();

    int total = 0;
    for (final t in _transactions) {
      if (t.type != TxnType.materialIssue) continue;
      final matchesProd = t.productId == productId ||
          (cleanSku.isNotEmpty && t.skuCode.trim().toLowerCase() == cleanSku);
      if (!matchesProd) continue;

      if (cleanProject.isNotEmpty) {
        final inRemarks = t.remarks.toLowerCase().contains(cleanProject);
        final inDept = t.supplierOrDept.toLowerCase().contains(cleanProject);
        if (!inRemarks && !inDept) continue;
      }

      total += t.quantityChanged.abs();
    }
    return total;
  }

  int getTotalReturnedQtyForProduct(
      String productId, {
        String? skuCode,
        String projectName = '',
      }) {
    final cleanProject = projectName.trim().toLowerCase();
    final cleanSku = (skuCode ?? '').trim().toLowerCase();

    int total = 0;
    for (final t in _transactions) {
      if (t.type != TxnType.adjustment) continue;
      final matchesProd = t.productId == productId ||
          (cleanSku.isNotEmpty && t.skuCode.trim().toLowerCase() == cleanSku);
      if (!matchesProd) continue;

      if (t.supplierOrDept.trim().toLowerCase() != 'project return') continue;

      if (cleanProject.isNotEmpty) {
        final inRemarks = t.remarks.toLowerCase().contains(cleanProject);
        final inDept = t.supplierOrDept.toLowerCase().contains(cleanProject);
        if (!inRemarks && !inDept) continue;
      }

      final goodMatch = RegExp(r'Good:\s*(\d+)').firstMatch(t.remarks);
      final dmgMatch = RegExp(r'Damaged:\s*(\d+)').firstMatch(t.remarks);
      if (goodMatch != null || dmgMatch != null) {
        final g = int.tryParse(goodMatch?.group(1) ?? '0') ?? 0;
        final d = int.tryParse(dmgMatch?.group(1) ?? '0') ?? 0;
        total += (g + d);
      } else {
        total += t.quantityChanged.abs();
      }
    }
    return total;
  }

  Future<({bool success, String message})> recordProjectReturn({
    required ProductModel product,
    required int goodQty,
    required int damagedQty,
    required String voucherNo,
    required String returnedBy,
    String? projectId,
    String projectName = '',
    String remarks = '',
  }) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/project-return'),
        headers: _headers,
        body: jsonEncode({
          'product_id': product.id,
          'good_qty': goodQty,
          'damaged_qty': damagedQty,
          'voucher_no': voucherNo.trim(),
          'returned_by': returnedBy.trim(),
          'project_id': projectId,
          'project_name': projectName.trim(),
          'remarks': remarks.trim(),
        }),
      )
          .timeout(const Duration(seconds: 8));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        _isBackendConnected = true;
        await syncFromBackend();
        return (
        success: true,
        message: body['message']?.toString() ?? 'Project return posted.',
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Project return failed.',
      );
    } catch (e) {
      return (success: false, message: 'Server unreachable: $e');
    }
  }

  Future<({bool success, String message})> issueMaterialOutward({
    required ProductModel product,
    required int qtyToIssue,
    required String issueSlipNo,
    required String issueToDepartment,
    required String requestedBy,
    required String remarks,
  }) async {
    if (qtyToIssue <= 0) {
      return (
      success: false,
      message: 'Issue quantity must be greater than zero.',
      );
    }

    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/material-issue'),
        headers: _headers,
        body: jsonEncode({
          'product_id': product.id,
          'qty_to_issue': qtyToIssue,
          'issue_slip_no': issueSlipNo,
          'department': issueToDepartment,
          'requested_by': requestedBy,
          'remarks': remarks,
        }),
      )
          .timeout(const Duration(seconds: 8));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        _isBackendConnected = true;
        await syncFromBackend();
        return (
        success: true,
        message:
        'Dispatched $qtyToIssue ${product.uom} of ${product.skuCode} via slip $issueSlipNo.',
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Material issue failed.',
      );
    } catch (e) {
      return (success: false, message: 'Server unreachable: $e');
    }
  }

  // ==========================================================================
  // PRODUCT REQUESTS (INVENTORY -> PURCHASE)
  // ==========================================================================
  Future<({bool success, String message})> createProductRequest({
    required ProductModel product,
    required String requestNo,
    required int requestedQty,
    required double estimatedUnitPrice,
    required RequestPriority priority,
    required String requestedBy,
    required DateTime requiredByDate,
    String remarks = '',
  }) async {
    if (requestedQty <= 0) {
      return (
      success: false,
      message: 'Requested quantity must be greater than zero.',
      );
    }

    final resolvedReqNo =
    requestNo.trim().isEmpty ? generateNextRequestNo() : requestNo.trim();

    final req = ProductRequestModel(
      id: 'REQ-${DateTime.now().millisecondsSinceEpoch}',
      requestNo: resolvedReqNo,
      productId: product.id,
      skuCode: product.skuCode,
      productName: product.productName,
      category: product.category,
      warehouseId: product.warehouseId,
      warehouseName: product.warehouseName,
      binCode: product.binCode,
      requestedQty: requestedQty,
      uom: product.uom,
      estimatedUnitPrice: estimatedUnitPrice,
      priority: priority,
      status: RequestStatus.pending,
      requestedBy:
      requestedBy.trim().isEmpty ? 'Store Lead' : requestedBy.trim(),
      requiredByDate: requiredByDate,
      createdAt: DateTime.now(),
      remarks: remarks.trim(),
    );

    final ok = await _persistProductRequest(req);
    if (ok) {
      await syncFromBackend();
      return (
      success: true,
      message:
      'Product Request ${req.requestNo} (${req.requestedQty} ${req.uom} of ${req.skuCode}) sent to Purchase.',
      );
    }
    return (success: false, message: 'Failed to submit Product Request.');
  }

  void updateProductRequestStatus(String requestId, RequestStatus newStatus) {
    final idx = _productRequests.indexWhere((r) => r.id == requestId);
    if (idx != -1) {
      _productRequests[idx] = _productRequests[idx].copyWith(status: newStatus);
      notifyListeners();
    }
    _patchProductRequestStatus(requestId, newStatus);
  }

  // ==========================================================================
  // STOCK APPROVAL REQUESTS (SUBMIT + ATOMIC APPROVE / REJECT / FORWARD)
  // ==========================================================================
  Future<({bool success, String message})> submitMaterialIssueRequest({
    required ProductModel product,
    required int qtyToIssue,
    required String issueSlipNo,
    required String issueToDepartment,
    required String requestedBy,
    String? projectId,
    String projectName = '',
    String remarks = '',
  }) async {
    if (qtyToIssue <= 0) {
      return (
      success: false,
      message: 'Issue quantity must be greater than zero.',
      );
    }

    final resolvedSlip = issueSlipNo.trim().isEmpty
        ? generateNextIssueSlip()
        : issueSlipNo.trim();

    final req = StockRequestModel(
      id: 'SREQ-${DateTime.now().microsecondsSinceEpoch}',
      voucherNo: resolvedSlip,
      type: StockRequestType.materialIssue,
      productId: product.id,
      skuCode: product.skuCode,
      productName: product.productName,
      uom: product.uom,
      warehouseId: product.warehouseId,
      warehouseName: product.warehouseName,
      binCode: product.binCode,
      quantity: qtyToIssue,
      unitCost: product.purchasePrice,
      partyOrDept: issueToDepartment.trim().isEmpty
          ? 'General Dispatch'
          : issueToDepartment.trim(),
      requestedBy:
      requestedBy.trim().isEmpty ? 'Store Staff' : requestedBy.trim(),
      projectId: projectId,
      projectName: projectName.trim(),
      remarks: remarks.trim(),
      status: StockApprovalStatus.pending,
      createdAt: DateTime.now(),
    );

    final ok = await _persistStockRequest(req);
    if (ok) {
      await syncFromBackend();
      return (
      success: true,
      message:
      'Issue Request ${req.voucherNo} (-$qtyToIssue ${product.uom}) sent to Requests for approval.',
      );
    }
    return (success: false, message: 'Failed to submit Issue Request.');
  }

  Future<({bool success, String message})> submitDamageAdjustmentRequest({
    required ProductModel product,
    required int qtyToDeduct,
    required String voucherNo,
    required String reportedBy,
    String remarks = '',
  }) async {
    if (qtyToDeduct <= 0) {
      return (
      success: false,
      message: 'Damaged quantity must be greater than zero.',
      );
    }

    final resolvedVoucher = voucherNo.trim().isEmpty
        ? generateNextAdjustmentSlip()
        : voucherNo.trim();

    final req = StockRequestModel(
      id: 'SREQ-${DateTime.now().microsecondsSinceEpoch}',
      voucherNo: resolvedVoucher,
      type: StockRequestType.damageAdjustment,
      productId: product.id,
      skuCode: product.skuCode,
      productName: product.productName,
      uom: product.uom,
      warehouseId: product.warehouseId,
      warehouseName: product.warehouseName,
      binCode: product.binCode,
      quantity: qtyToDeduct,
      unitCost: product.purchasePrice,
      partyOrDept: 'Damage / Scrap',
      requestedBy:
      reportedBy.trim().isEmpty ? 'Store Staff' : reportedBy.trim(),
      remarks: remarks.trim(),
      status: StockApprovalStatus.pending,
      createdAt: DateTime.now(),
    );

    final ok = await _persistStockRequest(req);
    if (ok) {
      await syncFromBackend();
      return (
      success: true,
      message:
      'Damage Adjustment ${req.voucherNo} (-$qtyToDeduct ${product.uom}) sent to Requests for approval.',
      );
    }
    return (success: false, message: 'Failed to submit Damage Adjustment.');
  }

  Future<({bool success, String message})> submitProjectReturnRequest({
    required ProductModel product,
    required int goodQty,
    required int damagedQty,
    required String voucherNo,
    required String returnedBy,
    String? projectId,
    String projectName = '',
    String remarks = '',
  }) async {
    if (goodQty < 0 || damagedQty < 0 || (goodQty == 0 && damagedQty == 0)) {
      return (
      success: false,
      message: 'Enter Good Qty or Damaged Qty greater than 0.',
      );
    }

    final resolvedVoucher = voucherNo.trim().isEmpty
        ? generateNextAdjustmentSlip()
        : voucherNo.trim();

    final req = StockRequestModel(
      id: 'SREQ-${DateTime.now().microsecondsSinceEpoch}',
      voucherNo: resolvedVoucher,
      type: StockRequestType.projectReturn,
      productId: product.id,
      skuCode: product.skuCode,
      productName: product.productName,
      uom: product.uom,
      warehouseId: product.warehouseId,
      warehouseName: product.warehouseName,
      binCode: product.binCode,
      goodQty: goodQty,
      damagedQty: damagedQty,
      unitCost: product.purchasePrice,
      partyOrDept: 'Project Return',
      requestedBy:
      returnedBy.trim().isEmpty ? 'Store Staff' : returnedBy.trim(),
      projectId: projectId,
      projectName: projectName.trim(),
      remarks: remarks.trim(),
      status: StockApprovalStatus.pending,
      createdAt: DateTime.now(),
    );

    final ok = await _persistStockRequest(req);
    if (ok) {
      await syncFromBackend();
      return (
      success: true,
      message:
      'Project Return ${req.voucherNo} (+$goodQty ${product.uom}) sent to Requests for approval.',
      );
    }
    return (success: false, message: 'Failed to submit Project Return.');
  }

  Future<({bool success, String message})> submitNewMaterialRequest({
    required String requestVoucherNo,
    required String productName,
    required String category,
    required int requestedQty,
    required String uom,
    required double estimatedUnitPrice,
    required RequestPriority priority,
    required DateTime requiredByDate,
    required String requestedBy,
    String department = '',
    String? projectId,
    String projectName = '',
    String remarks = '',
  }) async {
    final cleanName = productName.trim();
    if (cleanName.isEmpty) {
      return (success: false, message: 'Material / Product name is required.');
    }
    if (requestedQty <= 0) {
      return (
      success: false,
      message: 'Requested quantity must be greater than zero.',
      );
    }

    final resolvedVoucher = requestVoucherNo.trim().isEmpty
        ? generateNextMaterialRequestSlip()
        : requestVoucherNo.trim();

    final WarehouseModel? defaultWh =
    _warehouses.isNotEmpty ? _warehouses.first : null;

    final req = StockRequestModel(
      id: 'SREQ-${DateTime.now().microsecondsSinceEpoch}',
      voucherNo: resolvedVoucher,
      type: StockRequestType.materialRequest,
      productId: '',
      skuCode: 'NEW-ITEM',
      productName: cleanName,
      category: category.trim().isEmpty ? 'Raw Material' : category.trim(),
      uom: uom.trim().isEmpty ? 'Pcs' : uom.trim(),
      warehouseId: defaultWh?.id ?? 'WH-PENDING',
      warehouseName: defaultWh?.name ?? 'Main Store',
      binCode: defaultWh != null && defaultWh.bins.isNotEmpty
          ? defaultWh.bins.first.fullBinCode
          : 'TBD',
      quantity: requestedQty,
      unitCost: estimatedUnitPrice < 0 ? 0.0 : estimatedUnitPrice,
      priority: priority,
      requiredByDate: requiredByDate,
      partyOrDept: department.trim().isEmpty
          ? 'New Material Procurement'
          : department.trim(),
      requestedBy:
      requestedBy.trim().isEmpty ? 'Production Staff' : requestedBy.trim(),
      projectId: projectId,
      projectName: projectName.trim(),
      remarks: remarks.trim(),
      status: StockApprovalStatus.pending,
      createdAt: DateTime.now(),
    );

    final ok = await _persistStockRequest(req);
    if (ok) {
      await syncFromBackend();
      return (
      success: true,
      message:
      'Material Request ${req.voucherNo} ($cleanName • $requestedQty ${req.uom}) sent to Inventory Manager.',
      );
    }
    return (success: false, message: 'Failed to submit Material Request.');
  }

  Future<({bool success, String message})> forwardMaterialRequestToPurchase(
      String requestId, {
        int? updatedQty,
        double? updatedUnitPrice,
        RequestPriority? updatedPriority,
        String managerNote = '',
      }) async {
    try {
      final res = await http
          .post(
        Uri.parse(
            '$_apiBaseUrl/stock-requests/${Uri.encodeComponent(requestId)}/forward'),
        headers: _headers,
        body: jsonEncode({
          'updated_qty': updatedQty,
          'updated_unit_price': updatedUnitPrice,
          'updated_priority': updatedPriority?.name,
          'manager_note': managerNote.trim(),
        }),
      )
          .timeout(const Duration(seconds: 10));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        await syncFromBackend();
        return (
        success: true,
        message:
        body['message']?.toString() ?? 'Forwarded to Purchase Module.',
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Forwarding failed.',
      );
    } catch (e) {
      return (success: false, message: 'Server unreachable: $e');
    }
  }

  Future<({bool success, String message})> approveStockRequest(
      String requestId,
      ) async {
    try {
      final res = await http
          .post(
        Uri.parse(
            '$_apiBaseUrl/stock-requests/${Uri.encodeComponent(requestId)}/approve'),
        headers: _headers,
      )
          .timeout(const Duration(seconds: 10));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        await syncFromBackend();
        return (
        success: true,
        message: body['message']?.toString() ?? 'Request approved.',
        );
      }
      return (
      success: false,
      message: body['message']?.toString() ?? 'Approval failed.',
      );
    } catch (e) {
      return (success: false, message: 'Server unreachable: $e');
    }
  }

  ({bool success, String message}) rejectStockRequest(
      String requestId, {
        String reason = '',
      }) {
    final reqIdx = _stockRequests.indexWhere((r) => r.id == requestId);
    if (reqIdx == -1) {
      return (success: false, message: 'Request not found.');
    }

    final req = _stockRequests[reqIdx];
    if (req.status != StockApprovalStatus.pending) {
      return (
      success: false,
      message: 'Request is already ${req.status.name}.',
      );
    }

    _stockRequests[reqIdx] = req.copyWith(
      status: StockApprovalStatus.rejected,
      rejectionReason: reason.trim(),
      actionedAt: DateTime.now(),
    );
    notifyListeners();

    _rejectStockRequestRemote(requestId, reason.trim());

    return (
    success: true,
    message: 'Rejected ${req.voucherNo}. Inventory stock unchanged.',
    );
  }

  // ==========================================================================
  // PRIVATE MYSQL SERIALIZATION & API HELPERS
  // ==========================================================================
  Future<void> _rejectStockRequestRemote(
      String requestId,
      String reason,
      ) async {
    try {
      final res = await http
          .post(
        Uri.parse(
            '$_apiBaseUrl/stock-requests/${Uri.encodeComponent(requestId)}/reject'),
        headers: _headers,
        body: jsonEncode({'reason': reason}),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[REJECT_STOCK_REQ] Error: $e');
    }
  }

  Future<bool> _persistProductRequest(ProductRequestModel req) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/product-requests'),
        headers: _headers,
        body: jsonEncode({
          'id': req.id,
          'request_no': req.requestNo,
          'product_id': req.productId,
          'sku_code': req.skuCode,
          'product_name': req.productName,
          'category': req.category,
          'warehouse_id': req.warehouseId,
          'warehouse_name': req.warehouseName,
          'bin_code': req.binCode,
          'requested_qty': req.requestedQty,
          'uom': req.uom,
          'estimated_unit_price': req.estimatedUnitPrice,
          'priority': req.priority.name,
          'status': req.status.name,
          'requested_by': req.requestedBy,
          'required_by_date': req.requiredByDate.toIso8601String(),
          'remarks': req.remarks,
          'created_at': req.createdAt.toIso8601String(),
        }),
      )
          .timeout(const Duration(seconds: 6));
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('[PERSIST_PRODUCT_REQ] Error: $e');
      return false;
    }
  }

  Future<void> _patchProductRequestStatus(
      String requestId,
      RequestStatus status,
      ) async {
    try {
      await http
          .patch(
        Uri.parse(
            '$_apiBaseUrl/product-requests/${Uri.encodeComponent(requestId)}/status'),
        headers: _headers,
        body: jsonEncode({'status': status.name}),
      )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('[PATCH_PRODUCT_REQ_STATUS] Error: $e');
    }
  }

  Future<bool> _persistStockRequest(StockRequestModel req) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/stock-requests'),
        headers: _headers,
        body: jsonEncode({
          'id': req.id,
          'voucher_no': req.voucherNo,
          'type': req.type.name,
          'product_id': req.productId,
          'sku_code': req.skuCode,
          'product_name': req.productName,
          'category': req.category,
          'uom': req.uom,
          'warehouse_id': req.warehouseId,
          'warehouse_name': req.warehouseName,
          'bin_code': req.binCode,
          'quantity': req.quantity,
          'good_qty': req.goodQty,
          'damaged_qty': req.damagedQty,
          'unit_cost': req.unitCost,
          'priority': req.priority.name,
          'required_by_date': req.requiredByDate?.toIso8601String(),
          'party_or_dept': req.partyOrDept,
          'requested_by': req.requestedBy,
          'project_id': req.projectId,
          'project_name': req.projectName,
          'remarks': req.remarks,
          'status': req.status.name,
          'rejection_reason': req.rejectionReason,
          'forwarded_pr_no': req.forwardedPrNo,
          'created_at': req.createdAt.toIso8601String(),
          'actioned_at': req.actionedAt?.toIso8601String(),
        }),
      )
          .timeout(const Duration(seconds: 6));
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('[PERSIST_STOCK_REQ] Error: $e');
      return false;
    }
  }

  Map<String, dynamic> _productToPayload(ProductModel p) => {
    'id': p.id,
    'sku_code': p.skuCode,
    'product_name': p.productName,
    'category': p.category,
    'sub_category': p.subCategory,
    'uom': p.uom,
    'warehouse_id': p.warehouseId,
    'warehouse_name': p.warehouseName,
    'bin_id': p.binId,
    'bin_code': p.binCode,
    'purchase_price': p.purchasePrice,
    'selling_price': p.sellingPrice,
    'min_reorder_level': p.minReorderLevel,
    'current_stock': p.currentStock,
    'expiry_date': p.expiryDate?.toIso8601String(),
  };

  static int _asInt(dynamic v, [int fallback = 0]) {
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse('${v ?? ''}') ??
        double.tryParse('${v ?? ''}')?.round() ??
        fallback;
  }

  static double _asDouble(dynamic v, [double fallback = 0.0]) {
    if (v is num) return v.toDouble();
    return double.tryParse('${v ?? ''}') ?? fallback;
  }

  static DateTime? _asDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }

  ProductRequestModel _productRequestFromJson(Map<String, dynamic> j) {
    final prioStr = (j['priority'] ?? 'normal').toString();
    final statStr = (j['status'] ?? 'pending').toString();
    return ProductRequestModel(
      id: (j['id'] ?? '').toString(),
      requestNo: (j['request_no'] ?? '').toString(),
      productId: (j['product_id'] ?? '').toString(),
      skuCode: (j['sku_code'] ?? '').toString(),
      productName: (j['product_name'] ?? '').toString(),
      category: (j['category'] ?? 'Raw Material').toString(),
      warehouseId: (j['warehouse_id'] ?? '').toString(),
      warehouseName: (j['warehouse_name'] ?? '').toString(),
      binCode: (j['bin_code'] ?? '').toString(),
      requestedQty: _asInt(j['requested_qty'], 1),
      uom: (j['uom'] ?? 'Pcs').toString(),
      estimatedUnitPrice: _asDouble(j['estimated_unit_price']),
      priority: RequestPriority.values.firstWhere(
            (e) => e.name.toLowerCase() == prioStr.toLowerCase(),
        orElse: () => RequestPriority.normal,
      ),
      status: RequestStatus.values.firstWhere(
            (e) => e.name.toLowerCase() == statStr.toLowerCase(),
        orElse: () => RequestStatus.pending,
      ),
      requestedBy: (j['requested_by'] ?? 'Staff').toString(),
      requiredByDate: _asDate(j['required_by_date']) ?? DateTime.now(),
      createdAt: _asDate(j['created_at']) ?? DateTime.now(),
      remarks: (j['remarks'] ?? '').toString(),
    );
  }

  StockRequestModel _stockRequestFromJson(Map<String, dynamic> j) {
    final typeStr = (j['type'] ?? 'materialIssue').toString();
    final prioStr = (j['priority'] ?? 'normal').toString();
    final statStr = (j['status'] ?? 'pending').toString();
    return StockRequestModel(
      id: (j['id'] ?? '').toString(),
      voucherNo: (j['voucher_no'] ?? '').toString(),
      type: StockRequestType.values.firstWhere(
            (e) => e.name.toLowerCase() == typeStr.toLowerCase(),
        orElse: () => StockRequestType.materialIssue,
      ),
      productId: (j['product_id'] ?? '').toString(),
      skuCode: (j['sku_code'] ?? '').toString(),
      productName: (j['product_name'] ?? '').toString(),
      category: (j['category'] ?? 'Raw Material').toString(),
      uom: (j['uom'] ?? 'Pcs').toString(),
      warehouseId: (j['warehouse_id'] ?? '').toString(),
      warehouseName: (j['warehouse_name'] ?? '').toString(),
      binCode: (j['bin_code'] ?? '').toString(),
      quantity: _asInt(j['quantity']),
      goodQty: _asInt(j['good_qty']),
      damagedQty: _asInt(j['damaged_qty']),
      unitCost: _asDouble(j['unit_cost']),
      priority: RequestPriority.values.firstWhere(
            (e) => e.name.toLowerCase() == prioStr.toLowerCase(),
        orElse: () => RequestPriority.normal,
      ),
      requiredByDate: _asDate(j['required_by_date']),
      partyOrDept: (j['party_or_dept'] ?? '').toString(),
      requestedBy: (j['requested_by'] ?? 'Staff').toString(),
      projectId: j['project_id']?.toString(),
      projectName: (j['project_name'] ?? '').toString(),
      remarks: (j['remarks'] ?? '').toString(),
      status: StockApprovalStatus.values.firstWhere(
            (e) => e.name.toLowerCase() == statStr.toLowerCase(),
        orElse: () => StockApprovalStatus.pending,
      ),
      rejectionReason: (j['rejection_reason'] ?? '').toString(),
      forwardedPrNo: j['forwarded_pr_no']?.toString(),
      createdAt: _asDate(j['created_at']) ?? DateTime.now(),
      actionedAt: _asDate(j['actioned_at']),
    );
  }

  void _initializeEmptyState() {
    _categories = [];
    _warehouses = [];
    _selectedWarehouseId = null;
    _products = [];
    _transactions = [];
    _productRequests = [];
    _stockRequests = [];
  }
}