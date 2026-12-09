import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/inventory_models.dart';
import '../theme/inventory_theme.dart';
import 'project_service.dart';

typedef ParsedExcelRow = List<String>;
typedef ParsedExcelSheets = Map<String, List<ParsedExcelRow>>;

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
}

/// Zero-Effort Plug-and-Play Hybrid Service:
/// - Automatically syncs with Node.js + MySQL (`/api/inventory/*`) when backend is reachable.
/// - Offloads heavy Excel (.xlsx) parsing to Node.js backend for 0ms UI freeze on Web.
/// - Validates Excel file format before importing or overwriting records.
/// - Falls back gracefully to local memory if backend is offline.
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

  /// Yields control back to the browser/UI event loop every ~12ms so UI stays
  /// 100% responsive during large row loops.
  Future<void> _yieldToUi(Stopwatch frameWatch) async {
    if (frameWatch.elapsedMilliseconds >= 12) {
      await Future<void>.delayed(const Duration(milliseconds: 4));
      frameWatch.reset();
    }
  }

  /// Checks whether an Excel file with the same name was already imported
  /// (works both in current session and after page refresh / MySQL sync).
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

  // Category -> Sub-Categories mapping (populated via UI, SQL Backend, or Excel Import)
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
    if (_authToken != null && _authToken!.isNotEmpty)
      'Authorization': 'Bearer $_authToken',
  };

  /// Called automatically by InventoryHubScreen.initState()
  Future<void> configureAndSync({
    String? apiBaseUrl,
    String? authToken,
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
    if (authToken != null) {
      _authToken = authToken;
    }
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
          final whList = (catJson['warehouses'] as List<dynamic>? ?? [])
              .map((e) => WarehouseModel.fromJson(e as Map<String, dynamic>))
              .toList();
          final catList = (catJson['categories'] as List<dynamic>? ?? [])
              .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
              .toList();
          final prodList = (catJson['products'] as List<dynamic>? ?? [])
              .map((e) => ProductModel.fromJson(e as Map<String, dynamic>))
              .toList();

          _warehouses = whList;
          if (_warehouses.isEmpty) {
            _selectedWarehouseId = null;
          } else if (_selectedWarehouseId == null ||
              !_warehouses.any((w) => w.id == _selectedWarehouseId)) {
            _selectedWarehouseId = _warehouses.first.id;
          }

          _categories = catList;
          _products = prodList;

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
  // EXCEL (.xlsx) IMPORT & LIVE MYSQL BULK SYNC (SERVER-SIDE NON-BLOCKING)
  // ==========================================================================
  Future<ParsedExcelSheets?> _parseExcelOnBackend(Uint8List bytes) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/parse-excel'),
        headers: _headers,
        body: jsonEncode({'fileBase64': base64Encode(bytes)}),
      )
          .timeout(const Duration(seconds: 25));

      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        if (json['success'] == true && json['sheets'] is Map) {
          final rawSheets = json['sheets'] as Map<String, dynamic>;
          final ParsedExcelSheets parsed = {};
          rawSheets.forEach((sheetName, sheetVal) {
            if (sheetVal is List) {
              parsed[sheetName] = sheetVal
                  .map<ParsedExcelRow>(
                    (row) => row is List
                    ? row.map((c) => (c ?? '').toString().trim()).toList()
                    : <String>[],
              )
                  .toList();
            }
          });
          _isBackendConnected = true;
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('[EXCEL_IMPORT] Backend parse unavailable, falling back: $e');
    }
    return null;
  }

  Future<ExcelImportSummary?> importFromExcel({
    Future<bool> Function(String fileName)? onDuplicateFile,
  }) async {
    if (_isImportingExcel) {
      debugPrint('[EXCEL_IMPORT] Ignored: import already running.');
      return null;
    }

    debugPrint('[EXCEL_IMPORT] Step 1: Starting importFromExcel()...');
    _isImportingExcel = true;
    notifyListeners();

    try {
      await Future<void>.delayed(Duration.zero);

      debugPrint('[EXCEL_IMPORT] Step 2: Opening FilePicker...');
      final FilePickerResult? picked = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );

      if (picked == null || picked.files.isEmpty) {
        debugPrint('[EXCEL_IMPORT] Cancelled: No file picked.');
        return null;
      }

      final PlatformFile file = picked.files.first;
      final String ext = (file.extension ?? '').toLowerCase();
      debugPrint(
        '[EXCEL_IMPORT] Step 3: Picked file="${file.name}", ext="$ext", size=${file.size} bytes',
      );

      if (ext != 'xlsx') {
        throw Exception(
          'Wrong file format! Only valid Excel (.xlsx) files are allowed.',
        );
      }

      final Uint8List? bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Unable to read ${file.name} (bytes empty/null).');
      }

      // Valid .xlsx files always start with ZIP magic bytes "PK" (0x50, 0x4B)
      if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
        throw Exception(
          'Wrong file format! "${file.name}" is not a valid .xlsx Excel file.',
        );
      }

      // Duplicate file check & Overwrite confirmation
      bool isOverwrite = false;
      if (hasImportedFile(file.name)) {
        if (onDuplicateFile == null) {
          throw Exception('File "${file.name}" is already imported.');
        }
        final bool shouldOverwrite = await onDuplicateFile(file.name);
        if (!shouldOverwrite) {
          debugPrint(
            '[EXCEL_IMPORT] Cancelled: Duplicate file "${file.name}" skipped by user.',
          );
          return null;
        }
        isOverwrite = true;
        // Let the dialog finish its close animation smoothly
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }

      // Parse on Railway Node.js backend (0ms UI freeze on Flutter Web)
      debugPrint('[EXCEL_IMPORT] Step 4: Parsing Excel via backend...');
      final stopwatch = Stopwatch()..start();
      ParsedExcelSheets? parsedSheets = await _parseExcelOnBackend(bytes);

      if (parsedSheets == null) {
        debugPrint(
          '[EXCEL_IMPORT] Step 4b: Backend offline, using local decode...',
        );
        late final Excel workbook;
        try {
          workbook = kIsWeb
              ? Excel.decodeBytes(bytes)
              : await compute(_decodeExcelBytesIsolate, bytes);
        } catch (_) {
          throw Exception(
            'Wrong file format! Unable to read "${file.name}" as a valid .xlsx file.',
          );
        }
        parsedSheets = {};
        final Stopwatch decodeWatch = Stopwatch()..start();
        for (final entry in workbook.tables.entries) {
          final sheet = entry.value;
          final int safeRows = sheet.maxRows > 2000 ? 2000 : sheet.maxRows;
          final List<ParsedExcelRow> rows = [];
          for (int r = 0; r < safeRows; r++) {
            final row = sheet.row(r);
            final int safeCols = row.length > 260 ? 260 : row.length;
            rows.add(
              List.generate(
                safeCols,
                    (c) => _readExcelCell(row[c]?.value).trim(),
              ),
            );
            await _yieldToUi(decodeWatch);
          }
          parsedSheets[entry.key] = rows;
        }
      }

      stopwatch.stop();
      debugPrint(
        '[EXCEL_IMPORT] Step 5: Parsed in ${stopwatch.elapsedMilliseconds}ms. Sheets=${parsedSheets.keys.toList()}',
      );

      if (parsedSheets.isEmpty) {
        throw Exception(
          'Wrong file format! No readable sheets found in "${file.name}".',
        );
      }

      int categoriesAdded = 0;
      int subCategoriesAdded = 0;
      int warehousesAdded = 0;
      int binsAdded = 0;
      int productsAdded = 0;
      int productsUpdated = 0;
      int transactionsAdded = 0;
      final List<String> skippedRows = [];

      final List<WarehouseModel> nextWarehouses =
      List<WarehouseModel>.from(_warehouses);
      final List<CategoryModel> nextCategories =
      List<CategoryModel>.from(_categories);
      final List<ProductModel> nextProducts =
      List<ProductModel>.from(_products);
      final List<StockTransactionModel> nextTransactions =
      List<StockTransactionModel>.from(_transactions);

      // On overwrite, clear previous ledger logs belonging to this exact file
      if (isOverwrite) {
        final String marker = 'imported from ${file.name.trim().toLowerCase()}';
        nextTransactions.removeWhere(
              (t) => t.remarks.toLowerCase().contains(marker),
        );
      }

      final bool hasStandardProductSheet = parsedSheets.keys.any((k) {
        final l = k.trim().toLowerCase();
        return l.contains('product') || l.contains('item');
      });

      int sheetPriority(String name) {
        final lower = name.trim().toLowerCase();
        if (lower.contains('warehouse')) return 1;
        if (lower == 'categories' || lower.contains('categor')) return 2;
        if (lower.contains('product') || lower.contains('item')) return 3;
        if (lower.contains('ledger') || lower.contains('issue')) return 4;
        return 3;
      }

      final sortedEntries = parsedSheets.entries.toList()
        ..sort((a, b) => sheetPriority(a.key).compareTo(sheetPriority(b.key)));

      final int baseStamp = DateTime.now().millisecondsSinceEpoch;
      final Stopwatch frameWatch = Stopwatch()..start();
      int seq = 0;
      bool matchedAnyValidSheet = false;

      for (final entry in sortedEntries) {
        final String sheetName = entry.key;
        final String sheetLower = sheetName.trim().toLowerCase();
        final List<ParsedExcelRow> sheetRows = entry.value;

        if (sheetLower.contains('summary') || sheetRows.isEmpty) {
          continue;
        }

        await _yieldToUi(frameWatch);

        if (!hasStandardProductSheet && _isStockRegisterRows(sheetRows)) {
          matchedAnyValidSheet = true;
          debugPrint(
            '[EXCEL_IMPORT] Detected Stock Register format in sheet="$sheetName"',
          );
          final regStats = await _importStockRegisterRows(
            rows: sheetRows,
            fileName: file.name,
            nextWarehouses: nextWarehouses,
            nextCategories: nextCategories,
            nextProducts: nextProducts,
            nextTransactions: nextTransactions,
            baseStamp: baseStamp,
          );
          categoriesAdded += regStats.categoriesAdded;
          subCategoriesAdded += regStats.subCategoriesAdded;
          warehousesAdded += regStats.warehousesAdded;
          binsAdded += regStats.binsAdded;
          productsAdded += regStats.productsAdded;
          productsUpdated += regStats.productsUpdated;
          transactionsAdded += regStats.transactionsAdded;
          continue;
        }

        int headerRowIdx = 0;
        List<String> headers = [];
        for (int i = 0; i < sheetRows.length; i++) {
          final candidate =
          sheetRows[i].map((cell) => cell.trim().toLowerCase()).toList();
          final bool isHeader = candidate.any((h) =>
          h == 'sku code' ||
              h == 'sku' ||
              h == 'item code' ||
              h == 'material code' ||
              h == 'product name' ||
              h == 'item name' ||
              h == 'material name' ||
              h == 'warehouse code' ||
              h == 'warehouse name' ||
              h == 'category' ||
              h == 'txn code');
          if (isHeader) {
            headerRowIdx = i;
            headers = candidate;
            matchedAnyValidSheet = true;
            break;
          }
        }

        if (headers.isEmpty) {
          debugPrint('[EXCEL_IMPORT] Skipping unrecognized sheet="$sheetName"');
          continue;
        }

        for (int r = headerRowIdx + 1; r < sheetRows.length; r++) {
          await _yieldToUi(frameWatch);

          final ParsedExcelRow row = sheetRows[r];
          final Map<String, String> rowMap = {};

          for (int c = 0; c < headers.length && c < row.length; c++) {
            final String h = headers[c];
            if (h.isNotEmpty && !rowMap.containsKey(h)) {
              rowMap[h] = row[c].trim();
            }
          }

          if (rowMap.values.every((v) => v.isEmpty)) {
            continue;
          }

          seq++;
          final String uniqueTag = '${baseStamp}_$seq';

          // 1. Categories Sheet
          if (sheetLower == 'categories') {
            final String catName = _pickExcelField(rowMap, ['category']);
            final String subName =
            _pickExcelField(rowMap, ['sub-category', 'subcategory']);

            if (catName.isEmpty ||
                catName.toLowerCase() == 'category' ||
                subName.toLowerCase() == 'sub-category' ||
                _looksLikeFormulaOrSummary(catName) ||
                _looksLikeFormulaOrSummary(subName)) {
              continue;
            }

            final added = _syncCategoryAndSubCategoryInLists(
              nextCategories,
              catName,
              subName,
              uniqueTag,
              sourceFileName: file.name,
            );
            categoriesAdded += added.$1;
            subCategoriesAdded += added.$2;
            continue;
          }

          // 2. Warehouses & Bins Sheet
          if (sheetLower.contains('warehouse')) {
            final String whName =
            _pickExcelField(rowMap, ['warehouse name', 'warehouse']);
            final String whCode = _pickExcelField(rowMap, ['warehouse code']);
            final String whType = _pickExcelField(rowMap, ['type']);
            final String whManager = _pickExcelField(rowMap, ['manager']);
            final String rawBins = _pickExcelField(rowMap, [
              'bin codes',
              'bin code',
              'rack bin',
              'bin',
            ]);

            if (whName.isEmpty || _looksLikeFormulaOrSummary(whName)) {
              skippedRows.add('$sheetName (Row ${r + 1})');
              continue;
            }

            final List<String> binList = rawBins
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty && !_looksLikeFormulaOrSummary(e))
                .toList();

            if (binList.isEmpty) {
              final added = _syncWarehouseAndBinInLists(
                nextWarehouses,
                whName,
                '',
                uniqueTag,
                warehouseCode: whCode,
                warehouseType: whType,
                managerName: whManager,
              );
              warehousesAdded += added.$1;
              binsAdded += added.$2;
            } else {
              for (int bIdx = 0; bIdx < binList.length; bIdx++) {
                final added = _syncWarehouseAndBinInLists(
                  nextWarehouses,
                  whName,
                  binList[bIdx],
                  '${uniqueTag}_b$bIdx',
                  warehouseCode: whCode,
                  warehouseType: whType,
                  managerName: whManager,
                );
                warehousesAdded += added.$1;
                binsAdded += added.$2;
              }
            }
            continue;
          }

          // 3. Stock Ledger & Issues Sheet
          if (sheetLower.contains('ledger') || sheetLower.contains('issue')) {
            final String sku = _pickExcelField(rowMap, ['sku code', 'sku']);
            final String prodName =
            _pickExcelField(rowMap, ['product name', 'product']);
            if (sku.isEmpty || _looksLikeFormulaOrSummary(prodName)) {
              skippedRows.add('$sheetName (Row ${r + 1})');
              continue;
            }

            final String txnCodeRaw = _pickExcelField(rowMap, ['txn code']);
            final String txnCode = txnCodeRaw.isNotEmpty
                ? txnCodeRaw
                : 'TXN-${9100 + nextTransactions.length}';
            final String dateRaw =
            _pickExcelField(rowMap, ['date & time', 'date', 'timestamp']);
            final DateTime parsedTimestamp = _parseExcelDateTime(dateRaw);

            final String txnTypeRaw =
            _pickExcelField(rowMap, ['movement type', 'type']);
            final String txnTypeLower = txnTypeRaw.toLowerCase();
            final String whName =
            _pickExcelField(rowMap, ['warehouse', 'warehouse name']);
            final String binCode = _pickExcelField(rowMap, ['rack bin', 'bin']);
            final String uom = _pickExcelField(rowMap, ['uom', 'unit']);
            final int qtyChanged = _parseExcelInt(
              _pickExcelField(rowMap, ['qty changed', 'qty', 'quantity']),
              fallback: 0,
            );
            final String closingRaw =
            _pickExcelField(rowMap, ['closing balance', 'balance']);
            final double unitCost = _parseExcelDouble(
              _pickExcelField(
                  rowMap, ['unit cost (inr)', 'unit cost', 'cost']),
              fallback: 0.0,
            );
            final String refDoc =
            _pickExcelField(rowMap, ['ref doc no', 'reference']);
            final String party = _pickExcelField(
              rowMap,
              ['supplier / issue name', 'supplier', 'department'],
            );
            final String handledBy =
            _pickExcelField(rowMap, ['handled by', 'requested by']);
            final String remarks = _pickExcelField(rowMap, ['remarks']);

            final TxnType resolvedType;
            if (txnTypeLower.contains('adjust') ||
                txnTypeLower.contains('damage') ||
                txnTypeLower.contains('return')) {
              resolvedType = TxnType.adjustment;
            } else if (txnTypeLower.contains('issue') ||
                txnTypeLower.contains('out') ||
                qtyChanged < 0) {
              resolvedType = TxnType.materialIssue;
            } else {
              resolvedType = TxnType.inwardGrn;
            }

            final int signedQty = switch (resolvedType) {
              TxnType.materialIssue => -qtyChanged.abs(),
              TxnType.inwardGrn => qtyChanged.abs(),
              TxnType.adjustment => qtyChanged,
              _ => qtyChanged,
            };

            final int existingProdIdx = nextProducts.indexWhere(
                  (p) => p.skuCode.toLowerCase() == sku.toLowerCase(),
            );
            final int matchedWhIdx = nextWarehouses.indexWhere(
                  (w) => w.name.toLowerCase() == whName.toLowerCase(),
            );

            int runningBal = _parseExcelInt(closingRaw, fallback: -1);
            if (runningBal < 0) {
              runningBal = existingProdIdx >= 0
                  ? nextProducts[existingProdIdx].currentStock
                  : (resolvedType == TxnType.materialIssue
                  ? 0
                  : qtyChanged.abs());
            }

            final txnObj = StockTransactionModel(
              id: 'TXN-$uniqueTag',
              txnCode: txnCode,
              timestamp: parsedTimestamp,
              productId: existingProdIdx >= 0
                  ? nextProducts[existingProdIdx].id
                  : 'PRD-$sku',
              skuCode: sku,
              productName: prodName.isNotEmpty ? prodName : sku,
              uom: uom.isNotEmpty ? uom : 'Pcs',
              warehouseId: matchedWhIdx >= 0
                  ? nextWarehouses[matchedWhIdx].id
                  : (existingProdIdx >= 0
                  ? nextProducts[existingProdIdx].warehouseId
                  : 'WH-01'),
              warehouseName: whName.isNotEmpty ? whName : 'Main Plant Store',
              binCode:
              (binCode.isNotEmpty && !_looksLikeFormulaOrSummary(binCode))
                  ? binCode
                  : 'Z1-R01-B01',
              type: resolvedType,
              quantityChanged: signedQty,
              runningBalance: runningBal,
              unitCost: unitCost,
              referenceDocNo: refDoc.isNotEmpty ? refDoc : 'IMP-XLSX',
              supplierOrDept: party.isNotEmpty ? party : 'Excel Import',
              requestedBy: handledBy.isNotEmpty ? handledBy : 'Excel Importer',
              remarks: remarks.isNotEmpty
                  ? (remarks.toLowerCase().contains('imported from ')
                  ? remarks
                  : '$remarks | Imported from ${file.name}')
                  : 'Imported from ${file.name}',
            );

            final int existingTxnIdx = nextTransactions.indexWhere(
                  (t) => t.txnCode.toLowerCase() == txnCode.toLowerCase(),
            );
            if (existingTxnIdx >= 0) {
              nextTransactions[existingTxnIdx] = txnObj;
            } else {
              nextTransactions.insert(0, txnObj);
              transactionsAdded++;
            }
            continue;
          }

          // 4. Product Master
          final String sku = _pickExcelField(rowMap, [
            'sku code',
            'sku',
            'item code',
            'material code',
            'code',
          ]);
          final String productName = _pickExcelField(rowMap, [
            'product name',
            'item name',
            'material name',
            'description',
            'product',
          ]);

          if (sku.isEmpty && productName.isEmpty) {
            skippedRows.add('$sheetName (Row ${r + 1})');
            continue;
          }

          if (_looksLikeFormulaOrSummary(sku) ||
              _looksLikeFormulaOrSummary(productName)) {
            skippedRows.add('$sheetName (Row ${r + 1})');
            continue;
          }

          final String category =
          _pickExcelField(rowMap, ['category', 'group']);
          final String subCategory = _pickExcelField(rowMap, [
            'sub-category',
            'subcategory',
            'sub category',
          ]);
          final String warehouse = _pickExcelField(rowMap, [
            'warehouse',
            'warehouse name',
            'godown',
            'store',
          ]);
          final String rawBinCode = _pickExcelField(rowMap, [
            'rack bin',
            'bin code',
            'bin',
            'location',
          ]);
          final String qtyRaw = _pickExcelField(rowMap, [
            'closing stock',
            'current stock',
            'opening stock',
            'stock',
            'qty',
            'quantity',
          ]);
          final String expiryRaw = _pickExcelField(rowMap, [
            'expiry date',
            'expiry',
            'exp date',
          ]);

          final String finalSku = sku.isNotEmpty
              ? sku
              : 'SKU-${1000 + nextProducts.length + productsAdded + 1}';
          final String finalName =
          productName.isNotEmpty ? productName : finalSku;
          final String finalCat =
          (category.isNotEmpty && !_looksLikeFormulaOrSummary(category))
              ? category
              : 'Raw Material';
          final String finalSub = (subCategory.isNotEmpty &&
              !_looksLikeFormulaOrSummary(subCategory))
              ? subCategory
              : 'General';
          final String finalWh =
          (warehouse.isNotEmpty && !_looksLikeFormulaOrSummary(warehouse))
              ? warehouse
              : 'Raw Material Godown';
          final String finalBin = (rawBinCode.isNotEmpty &&
              !_looksLikeFormulaOrSummary(rawBinCode))
              ? rawBinCode
              : 'Z1-R01-B01';
          final String rawUom = _pickExcelField(rowMap, ['uom', 'unit']);
          final String finalUom = rawUom.isNotEmpty ? rawUom : 'Pcs';

          final catAdded = _syncCategoryAndSubCategoryInLists(
            nextCategories,
            finalCat,
            finalSub,
            uniqueTag,
            sourceFileName: file.name,
          );
          categoriesAdded += catAdded.$1;
          subCategoriesAdded += catAdded.$2;

          final whAdded = _syncWarehouseAndBinInLists(
            nextWarehouses,
            finalWh,
            finalBin,
            uniqueTag,
          );
          warehousesAdded += whAdded.$1;
          binsAdded += whAdded.$2;

          final WarehouseModel matchedWh = nextWarehouses.firstWhere(
                (w) => w.name.toLowerCase() == finalWh.toLowerCase(),
            orElse: () => nextWarehouses.first,
          );
          final BinLocationModel matchedBin = matchedWh.bins.firstWhere(
                (b) => matchesBinGroup(finalBin, b.fullBinCode),
            orElse: () => matchedWh.bins.first,
          );

          final double purchasePrice = _parseExcelDouble(
            _pickExcelField(rowMap, [
              'purchase price (inr)',
              'purchase price',
              'purchase cost',
              'cost',
              'unit cost',
            ]),
            fallback: 100.0,
          );
          final double sellingPrice = _parseExcelDouble(
            _pickExcelField(rowMap, [
              'selling price (inr)',
              'selling price',
              'sell price',
              'price',
            ]),
            fallback: purchasePrice * 1.25,
          );
          final int minReorder = _parseExcelInt(
            _pickExcelField(rowMap, [
              'min reorder level',
              'reorder level',
              'min level',
            ]),
            fallback: 10,
          );
          final int stockQty = _parseExcelInt(qtyRaw, fallback: 0);

          final int existingIdx = nextProducts.indexWhere(
                (p) => p.skuCode.toLowerCase() == finalSku.toLowerCase(),
          );
          final DateTime? parsedExpiry = expiryRaw.isNotEmpty
              ? _tryParseOptionalDate(expiryRaw)
              : (existingIdx >= 0
              ? nextProducts[existingIdx].expiryDate
              : null);

          final ProductModel productObj = ProductModel(
            id: existingIdx >= 0
                ? nextProducts[existingIdx].id
                : 'PRD-$uniqueTag',
            skuCode: finalSku,
            productName: finalName,
            category: finalCat,
            subCategory: finalSub,
            uom: finalUom,
            warehouseId: matchedWh.id,
            warehouseName: matchedWh.name,
            binId: matchedBin.id,
            binCode: finalBin,
            purchasePrice: purchasePrice,
            sellingPrice: sellingPrice,
            minReorderLevel: minReorder,
            currentStock: stockQty,
            expiryDate: parsedExpiry,
          );

          if (existingIdx >= 0) {
            nextProducts[existingIdx] =
                productObj.copyWith(updatedAt: DateTime.now());
            productsUpdated++;
          } else {
            nextProducts.insert(0, productObj);
            productsAdded++;
          }
        }
      }

      nextTransactions.sort((a, b) => b.timestamp.compareTo(a.timestamp));

      final int totalImported = categoriesAdded +
          subCategoriesAdded +
          warehousesAdded +
          binsAdded +
          productsAdded +
          productsUpdated +
          transactionsAdded;

      if (!matchedAnyValidSheet || totalImported == 0) {
        throw Exception(
          'Wrong file format! "${file.name}" does not match the required Inventory Excel format.',
        );
      }

      _warehouses = nextWarehouses;
      _categories = nextCategories;
      _products = nextProducts;
      _transactions = nextTransactions;
      _trackedImportedFiles.add(file.name.trim().toLowerCase());
      if ((_selectedWarehouseId == null || _selectedWarehouseId!.isEmpty) &&
          _warehouses.isNotEmpty) {
        _selectedWarehouseId = _warehouses.first.id;
      }

      // Persist entire Excel import to MySQL via /api/inventory/bulk-sync
      await pushBulkSyncToBackend();

      final summary = ExcelImportSummary(
        fileName: file.name,
        categoriesAdded: categoriesAdded,
        subCategoriesAdded: subCategoriesAdded,
        warehousesAdded: warehousesAdded,
        binsAdded: binsAdded,
        productsAdded: productsAdded,
        productsUpdated: productsUpdated,
        transactionsAdded: transactionsAdded,
        skippedRows: skippedRows,
        wasOverwritten: isOverwrite,
      );

      debugPrint(
        '[EXCEL_IMPORT] COMPLETE (${isOverwrite ? 'OVERWRITE' : 'NEW'}) -> file="${summary.fileName}", +$categoriesAdded cats, +$subCategoriesAdded subs, +$warehousesAdded wh, +$binsAdded bins, +$productsAdded products added, $productsUpdated updated, +$transactionsAdded txns.',
      );

      return summary;
    } catch (e, stack) {
      debugPrint('[EXCEL_IMPORT] ERROR: $e');
      debugPrint('[EXCEL_IMPORT] STACK: $stack');
      rethrow;
    } finally {
      _isImportingExcel = false;
      notifyListeners();
    }
  }

  /// Bulk-pushes local inventory state to MySQL (`/api/inventory/bulk-sync`)
  Future<void> pushBulkSyncToBackend() async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/bulk-sync'),
        headers: _headers,
        body: jsonEncode({
          'categories': _categories
              .map((c) => {
            'id': c.id,
            'category_code': c.categoryCode,
            'name': c.name,
            'description': c.description,
            'status': c.status,
          })
              .toList(),
          'subCategories': _subCategoriesByCategory,
          'warehouses': _warehouses
              .map((w) => {
            'id': w.id,
            'warehouse_code': w.warehouseCode,
            'name': w.name,
            'type': w.type,
            'manager_name': w.managerName,
            'max_capacity': w.maxCapacity,
            'status': w.status,
            'bins': w.bins.map(_binToPayload).toList(),
          })
              .toList(),
          'products': _products.map(_productToPayload).toList(),
          'transactions': _transactions.map(_txnToPayload).toList(),
        }),
      )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        _isBackendConnected = true;
      }
    } catch (e) {
      debugPrint('[BULK_SYNC] Skipped (backend offline): $e');
    }
  }

  bool _isStockRegisterRows(List<ParsedExcelRow> rows) {
    final int checkRows = min(rows.length, 10);
    for (int r = 0; r < checkRows; r++) {
      final int checkCols = min(rows[r].length, 30);
      for (int c = 0; c < checkCols; c++) {
        if (rows[r][c].trim().toLowerCase() == 'name of article') return true;
      }
    }
    return false;
  }

  Future<
      ({
      int categoriesAdded,
      int subCategoriesAdded,
      int warehousesAdded,
      int binsAdded,
      int productsAdded,
      int productsUpdated,
      int transactionsAdded,
      })> _importStockRegisterRows({
    required List<ParsedExcelRow> rows,
    required String fileName,
    required List<WarehouseModel> nextWarehouses,
    required List<CategoryModel> nextCategories,
    required List<ProductModel> nextProducts,
    required List<StockTransactionModel> nextTransactions,
    required int baseStamp,
  }) async {
    int categoriesAdded = 0;
    int subCategoriesAdded = 0;
    int warehousesAdded = 0;
    int binsAdded = 0;
    int productsAdded = 0;
    int productsUpdated = 0;
    int transactionsAdded = 0;

    final int scanRows = min(rows.length, 500);
    final Stopwatch regWatch = Stopwatch()..start();

    String readResolved(int r, int c, {int depth = 0}) {
      if (r < 0 || r >= rows.length || c < 0 || c >= rows[r].length) return '';
      final text = rows[r][c].trim();
      if (text.isEmpty) return '';

      if (depth < 3 && text.startsWith('=')) {
        final m = RegExp(r'^=\$?([A-Za-z]+)\$?(\d+)$').firstMatch(text);
        if (m != null) {
          final tc = _excelColLettersToIndex(m.group(1)!);
          final tr = int.parse(m.group(2)!) - 1;
          return readResolved(tr, tc, depth: depth + 1);
        }
      }
      return text;
    }

    final Map<int, String> pageToArticleName = {};
    final List<(int descCol, int pageCol)> indexPairs = [];
    int indexHeaderRow = -1;

    for (int r = 0; r < min(scanRows, 10); r++) {
      final int cols = min(rows[r].length, 15);
      final List<int> descCols = [];
      for (int c = 0; c < cols; c++) {
        if (readResolved(r, c).toLowerCase() == 'description') {
          descCols.add(c);
        }
      }
      if (descCols.isNotEmpty) {
        indexHeaderRow = r;
        for (final dc in descCols) {
          for (int pc = dc + 1; pc <= min(cols - 1, dc + 6); pc++) {
            if (readResolved(r, pc).toLowerCase().contains('page')) {
              indexPairs.add((dc, pc));
              break;
            }
          }
        }
        break;
      }
    }

    if (indexHeaderRow >= 0 && indexPairs.isNotEmpty) {
      for (int r = indexHeaderRow + 1; r < min(scanRows, 130); r++) {
        final String rowSummary = List.generate(
          min(rows[r].length, 13),
              (c) => readResolved(r, c).toLowerCase(),
        ).join(' ');
        if (rowSummary.contains('closing stock')) break;

        for (final pair in indexPairs) {
          final String desc = readResolved(r, pair.$1);
          final String pgRaw = readResolved(r, pair.$2);
          final int? pgNum = int.tryParse(
            pgRaw.replaceAll(RegExp(r'\.0+$'), ''),
          );
          if (desc.isNotEmpty &&
              desc != '0' &&
              !_looksLikeFormulaOrSummary(desc) &&
              pgNum != null &&
              pgNum > 0) {
            pageToArticleName[pgNum] = desc;
          }
        }
      }
    }

    final String upperFile = fileName.toUpperCase();
    final String titleA1 = readResolved(0, 0);

    final String cleanedTitle = titleA1
        .replaceAll(RegExp(r'life\s*pro', caseSensitive: false), '')
        .replaceAll(RegExp(r'\bstock\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\bregister\b', caseSensitive: false), '')
        .trim();

    String resolvedCategory;
    String catCodePrefix;
    if (upperFile.contains('-AS-') ||
        cleanedTitle.toLowerCase().startsWith('assets')) {
      resolvedCategory = 'Assets';
      catCodePrefix = 'AS';
    } else if (upperFile.contains('-FG-')) {
      resolvedCategory = 'Finished Goods';
      catCodePrefix = 'FG';
    } else if (upperFile.contains('-SP-')) {
      resolvedCategory = 'Spare Parts';
      catCodePrefix = 'SP';
    } else if (upperFile.contains('-PK-')) {
      resolvedCategory = 'Packaging';
      catCodePrefix = 'PK';
    } else if (upperFile.contains('-RM-')) {
      resolvedCategory = 'Raw Material';
      catCodePrefix = 'RM';
    } else if (cleanedTitle.contains(' - ')) {
      final parts = cleanedTitle.split(' - ');
      resolvedCategory = parts.first.trim();
      catCodePrefix = resolvedCategory
          .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
          .toUpperCase()
          .padRight(2, 'X')
          .substring(0, 2);
    } else {
      resolvedCategory = 'Raw Material';
      catCodePrefix = 'RM';
    }

    String resolvedSubCategory = cleanedTitle;
    final catPrefixRegex = RegExp(
      '^${RegExp.escape(resolvedCategory)}\\s*[-–:/]+\\s*',
      caseSensitive: false,
    );
    resolvedSubCategory =
        resolvedSubCategory.replaceFirst(catPrefixRegex, '').trim();

    if (resolvedSubCategory.isEmpty) {
      final parts = fileName.replaceAll('.xlsx', '').split(RegExp(r'[-_\s]+'));
      resolvedSubCategory = parts.length >= 3 ? parts[2] : 'General';
    }

    final String subPrefix = resolvedSubCategory
        .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
        .toUpperCase()
        .padRight(3, 'X')
        .substring(0, 3);

    final String fileWhPrefix = fileName.split('-').first.trim().toUpperCase();
    final String fallbackWarehouse =
    fileWhPrefix.isNotEmpty && fileWhPrefix.length <= 12
        ? fileWhPrefix
        : 'LPHC';

    final Set<int> processedPages = {};
    int itemSeq = 0;

    for (int r = 0; r < scanRows; r++) {
      await _yieldToUi(regWatch);

      final int cols = min(rows[r].length, 260);
      for (int c = 0; c < cols; c++) {
        final String label = readResolved(r, c).toLowerCase();
        if (label != 'name of article') continue;

        final String pageLabel = r > 0 ? readResolved(r - 1, c) : '';
        final String? matchedPageStr =
        RegExp(r'(\d+)').firstMatch(pageLabel)?.group(1);
        final int? pageInt =
        matchedPageStr != null ? int.tryParse(matchedPageStr) : null;

        if (pageInt != null && processedPages.contains(pageInt)) continue;

        String articleName = '';
        for (int dc = 1; dc <= 4; dc++) {
          final v = readResolved(r, c + dc);
          if (v.isNotEmpty && v != '0' && !_looksLikeFormulaOrSummary(v)) {
            articleName = v;
            break;
          }
        }

        if (articleName.isEmpty &&
            pageInt != null &&
            pageToArticleName.containsKey(pageInt)) {
          articleName = pageToArticleName[pageInt]!;
        }

        if (articleName.isEmpty) continue;

        if (pageInt != null) processedPages.add(pageInt);
        itemSeq++;
        final String pageNum = pageInt?.toString() ?? '$itemSeq';

        String rawLocation = '';
        for (int dc = 1; dc <= 4; dc++) {
          final v = readResolved(r + 1, c + dc);
          if (v.isNotEmpty && v != '0' && v.toLowerCase() != 'location') {
            rawLocation = v;
            break;
          }
        }

        String whName = fallbackWarehouse;
        String binCode = 'GEN-R01-B01';
        if (rawLocation.isNotEmpty) {
          final locParts = rawLocation
              .split('/')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (locParts.isNotEmpty) {
            whName = locParts.first;
            if (locParts.length > 1) {
              binCode = locParts.sublist(1).join('-');
            }
          }
        }

        final String uniqueTag = '${baseStamp}_reg_$itemSeq';

        final catAdded = _syncCategoryAndSubCategoryInLists(
          nextCategories,
          resolvedCategory,
          resolvedSubCategory,
          uniqueTag,
          sourceFileName: fileName,
        );
        categoriesAdded += catAdded.$1;
        subCategoriesAdded += catAdded.$2;

        final whAdded = _syncWarehouseAndBinInLists(
          nextWarehouses,
          whName,
          binCode,
          uniqueTag,
          warehouseType: 'Electronic Components & Raw Material',
        );
        warehousesAdded += whAdded.$1;
        binsAdded += whAdded.$2;

        final WarehouseModel matchedWh = nextWarehouses.firstWhere(
              (w) => w.name.toLowerCase() == whName.toLowerCase(),
          orElse: () => nextWarehouses.first,
        );
        final BinLocationModel matchedBin = matchedWh.bins.firstWhere(
              (b) => matchesBinGroup(binCode, b.fullBinCode),
          orElse: () => matchedWh.bins.first,
        );

        int runningBal = 0;
        double lastRate = 0.0;
        final List<
            ({
            bool isInward,
            DateTime timestamp,
            String particulars,
            String voucher,
            double rate,
            int qty,
            int balance,
            })> parsedTxns = [];

        final int maxTxnRow = min(rows.length, r + 56);
        for (int rr = r + 4; rr < maxTxnRow; rr++) {
          final String dtRaw = readResolved(rr, c);
          final String particulars = readResolved(rr, c + 1);
          final String voucher = readResolved(rr, c + 2);
          final String rateRaw = readResolved(rr, c + 3);
          final String recRaw = readResolved(rr, c + 4);
          final String issRaw = readResolved(rr, c + 5);

          final String dtLower = dtRaw.toLowerCase();
          final String partLower = particulars.toLowerCase();

          if (dtLower.contains('back to index') ||
              partLower.contains('closing value') ||
              dtLower.startsWith('page-') ||
              partLower == 'name of article') {
            break;
          }

          final double rowRate = _parseExcelDouble(rateRaw, fallback: 0.0);
          if (rowRate > 0) lastRate = rowRate;

          final int recQty = _parseExcelInt(recRaw, fallback: 0);
          final int issQty = _parseExcelInt(issRaw, fallback: 0);
          if (recQty <= 0 && issQty <= 0) continue;

          final DateTime txnDate = _parseExcelDateTime(dtRaw);
          final String cleanVoucher =
          (voucher.isEmpty || voucher == '-') ? 'REG-P$pageNum' : voucher;

          if (recQty > 0) {
            runningBal += recQty;
            parsedTxns.add((
            isInward: true,
            timestamp: txnDate,
            particulars:
            particulars.isNotEmpty ? particulars : 'Stock Receipt',
            voucher: cleanVoucher,
            rate: lastRate,
            qty: recQty,
            balance: runningBal,
            ));
          }
          if (issQty > 0) {
            runningBal = (runningBal - issQty).clamp(0, 99999999);
            parsedTxns.add((
            isInward: false,
            timestamp: txnDate,
            particulars:
            particulars.isNotEmpty ? particulars : 'Material Issue',
            voucher: cleanVoucher,
            rate: lastRate,
            qty: issQty,
            balance: runningBal,
            ));
          }
        }

        final String skuCode =
            '$catCodePrefix-$subPrefix-${pageNum.padLeft(2, '0')}';
        final double purchasePrice = lastRate;
        final double sellingPrice = purchasePrice > 0
            ? double.parse((purchasePrice * 1.25).toStringAsFixed(2))
            : 0.0;

        final int existingIdx = nextProducts.indexWhere(
              (p) =>
          p.skuCode.toLowerCase() == skuCode.toLowerCase() ||
              (p.productName.toLowerCase() == articleName.toLowerCase() &&
                  p.subCategory.toLowerCase() ==
                      resolvedSubCategory.toLowerCase()),
        );

        final String productId =
        existingIdx >= 0 ? nextProducts[existingIdx].id : 'PRD-$uniqueTag';

        final ProductModel productObj = ProductModel(
          id: productId,
          skuCode: skuCode,
          productName: articleName,
          category: resolvedCategory,
          subCategory: resolvedSubCategory,
          uom: 'Pcs',
          warehouseId: matchedWh.id,
          warehouseName: matchedWh.name,
          binId: matchedBin.id,
          binCode: binCode,
          purchasePrice: purchasePrice,
          sellingPrice: sellingPrice,
          minReorderLevel: 10,
          currentStock: runningBal,
        );

        if (existingIdx >= 0) {
          nextProducts[existingIdx] =
              productObj.copyWith(updatedAt: DateTime.now());
          productsUpdated++;
        } else {
          nextProducts.insert(0, productObj);
          productsAdded++;
        }

        for (int tIdx = 0; tIdx < parsedTxns.length; tIdx++) {
          final t = parsedTxns[tIdx];
          final String txnCode = 'REG-$subPrefix-P$pageNum-${tIdx + 1}';
          final txnObj = StockTransactionModel(
            id: 'TXN-${uniqueTag}_$tIdx',
            txnCode: txnCode,
            timestamp: t.timestamp,
            productId: productId,
            skuCode: skuCode,
            productName: articleName,
            uom: 'Pcs',
            warehouseId: matchedWh.id,
            warehouseName: matchedWh.name,
            binCode: binCode,
            type: t.isInward ? TxnType.inwardGrn : TxnType.materialIssue,
            quantityChanged: t.isInward ? t.qty : -t.qty,
            runningBalance: t.balance,
            unitCost: t.rate,
            referenceDocNo: t.voucher,
            supplierOrDept: t.particulars,
            requestedBy: t.isInward ? 'Store Receipt' : t.particulars,
            remarks: 'Imported from $fileName (Page-$pageNum)',
          );

          final int existingTxnIdx = nextTransactions.indexWhere(
                (existing) =>
            existing.txnCode.toLowerCase() == txnCode.toLowerCase(),
          );
          if (existingTxnIdx >= 0) {
            nextTransactions[existingTxnIdx] = txnObj;
          } else {
            nextTransactions.insert(0, txnObj);
            transactionsAdded++;
          }
        }
      }
    }

    return (
    categoriesAdded: categoriesAdded,
    subCategoriesAdded: subCategoriesAdded,
    warehousesAdded: warehousesAdded,
    binsAdded: binsAdded,
    productsAdded: productsAdded,
    productsUpdated: productsUpdated,
    transactionsAdded: transactionsAdded,
    );
  }

  static int _excelColLettersToIndex(String letters) {
    int col = 0;
    for (final codeUnit in letters.toUpperCase().codeUnits) {
      col = col * 26 + (codeUnit - 64);
    }
    return col - 1;
  }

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

  (int, int) _syncWarehouseAndBinInLists(
      List<WarehouseModel> targetWarehouses,
      String warehouseName,
      String binCode,
      String uniqueTag, {
        String? warehouseCode,
        String? warehouseType,
        String? managerName,
      }) {
    final String cleanWh = warehouseName.trim().isEmpty
        ? 'Raw Material Godown'
        : warehouseName.trim();
    final String rawCleanBin = binCode.trim();
    final String groupedBin = normalizeBinGroup(rawCleanBin);
    final bool hasValidBin =
        groupedBin.isNotEmpty && !_looksLikeFormulaOrSummary(rawCleanBin);

    int whAdded = 0;
    int binAdded = 0;

    final int whIdx = targetWarehouses.indexWhere(
          (w) => w.name.toLowerCase() == cleanWh.toLowerCase(),
    );

    BinLocationModel? buildBin(String whId) {
      if (!hasValidBin) return null;
      final parts = groupedBin
          .split('-')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final String zoneCode = parts.isNotEmpty ? parts[0] : 'Z1';
      final String rackCode = parts.length > 1 ? parts[1] : 'R01';
      final String singleBin =
      parts.length > 2 ? parts.sublist(2).join('-') : 'ALL';

      return BinLocationModel(
        id: 'BIN-$uniqueTag',
        warehouseId: whId,
        zoneCode: zoneCode,
        rackCode: rackCode,
        binCode: singleBin,
        capacityUnits: 500,
      );
    }

    if (whIdx < 0) {
      final String whId = 'WH-$uniqueTag';
      final String slug =
      cleanWh.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
      final String prefix =
      slug.isEmpty ? 'WH' : slug.substring(0, slug.length.clamp(1, 4));
      final BinLocationModel? firstBin = buildBin(whId);

      final newWh = WarehouseModel(
        id: whId,
        warehouseCode: (warehouseCode != null && warehouseCode.trim().isNotEmpty)
            ? warehouseCode.trim()
            : '$prefix-${(targetWarehouses.length + 1).toString().padLeft(2, '0')}',
        name: cleanWh,
        type: (warehouseType != null && warehouseType.trim().isNotEmpty)
            ? warehouseType.trim()
            : 'Imported Godown',
        managerName: (managerName != null && managerName.trim().isNotEmpty)
            ? managerName.trim()
            : 'Store Supervisor',
        maxCapacity: 2000,
        status: 'Active',
        bins: firstBin != null ? [firstBin] : [],
      );
      targetWarehouses.add(newWh);
      if (_selectedWarehouseId == null || _selectedWarehouseId!.isEmpty) {
        _selectedWarehouseId = whId;
      }
      whAdded = 1;
      if (firstBin != null) binAdded = 1;
    } else {
      final WarehouseModel existingWh = targetWarehouses[whIdx];
      final updatedBins = List<BinLocationModel>.from(existingWh.bins);

      if (hasValidBin) {
        final bool alreadyHas = updatedBins.any(
              (b) =>
          normalizeBinGroup(b.fullBinCode).toLowerCase() ==
              groupedBin.toLowerCase(),
        );
        if (!alreadyHas) {
          final newBin = buildBin(existingWh.id);
          if (newBin != null) {
            updatedBins.add(newBin);
            binAdded = 1;
          }
        }
      }

      targetWarehouses[whIdx] = WarehouseModel(
        id: existingWh.id,
        warehouseCode: (warehouseCode != null && warehouseCode.trim().isNotEmpty)
            ? warehouseCode.trim()
            : existingWh.warehouseCode,
        name: existingWh.name,
        type: (warehouseType != null && warehouseType.trim().isNotEmpty)
            ? warehouseType.trim()
            : existingWh.type,
        managerName: (managerName != null && managerName.trim().isNotEmpty)
            ? managerName.trim()
            : existingWh.managerName,
        maxCapacity: existingWh.maxCapacity,
        status: existingWh.status,
        bins: updatedBins,
      );
    }

    return (whAdded, binAdded);
  }

  static bool _looksLikeFormulaOrSummary(String text) {
    final t = text.trim();
    if (t.isEmpty) return false;
    final upper = t.toUpperCase();
    return t.startsWith('=') ||
        upper.startsWith('IF(') ||
        upper.startsWith('SUM(') ||
        upper.contains('!') ||
        upper.contains('CLOSING STOCK VALUE') ||
        upper.contains('CALENDAR YEAR');
  }

  (int, int) _syncCategoryAndSubCategoryInLists(
      List<CategoryModel> targetCategories,
      String categoryName,
      String subCategoryName,
      String uniqueTag, {
        String? sourceFileName,
      }) {
    final String cleanCat = categoryName.trim();
    final String cleanSub =
    subCategoryName.trim().isEmpty ? 'General' : subCategoryName.trim();
    if (cleanCat.isEmpty) return (0, 0);

    int catAdded = 0;
    int subAdded = 0;

    final int idx = targetCategories.indexWhere(
          (c) => c.name.toLowerCase() == cleanCat.toLowerCase(),
    );

    if (idx < 0) {
      final String desc =
      (sourceFileName != null && sourceFileName.trim().isNotEmpty)
          ? 'Imported from ${sourceFileName.trim()}'
          : 'Imported from Excel';
      targetCategories.add(
        CategoryModel(
          id: 'CAT-$uniqueTag',
          categoryCode: generateNextCategoryCode(targetCategories),
          name: cleanCat,
          description: desc,
          status: 'Active',
        ),
      );
      catAdded = 1;
    }

    final list =
    _subCategoriesByCategory.putIfAbsent(cleanCat.toLowerCase(), () => []);
    if (!list.any((s) => s.toLowerCase() == cleanSub.toLowerCase())) {
      list.add(cleanSub);
      subAdded = 1;
    }

    return (catAdded, subAdded);
  }

  static String _readExcelCell(CellValue? val) {
    if (val == null) return '';
    return switch (val) {
      TextCellValue(:final value) => value.toString(),
      IntCellValue(:final value) => value.toString(),
      DoubleCellValue(:final value) => value.toString(),
      BoolCellValue(:final value) => value.toString(),
      FormulaCellValue(:final formula) => formula.toString(),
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

  static DateTime? _tryParseOptionalDate(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;

    final double? serial = double.tryParse(cleaned);
    if (serial != null && serial >= 25000 && serial <= 80000) {
      final int days = serial.floor();
      final int millis = ((serial - days) * 86400000).round();
      return DateTime(1899, 12, 30).add(
        Duration(days: days, milliseconds: millis),
      );
    }

    final direct = DateTime.tryParse(cleaned);
    if (direct != null) return direct;

    final isoLike = DateTime.tryParse(cleaned.replaceFirst(' ', 'T'));
    if (isoLike != null) return isoLike;

    final m = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})$').firstMatch(cleaned);
    if (m != null) {
      final int p1 = int.parse(m.group(1)!);
      final int p2 = int.parse(m.group(2)!);
      final String yStr = m.group(3)!;
      int year = int.parse(yStr);
      if (year < 100) year += 2000;

      int day;
      int month;
      if (p1 > 12) {
        day = p1;
        month = p2;
      } else if (p2 > 12) {
        month = p1;
        day = p2;
      } else if (cleaned.contains('/') && yStr.length == 2) {
        // SheetJS default short format is m/d/yy
        month = p1;
        day = p2;
      } else {
        day = p1;
        month = p2;
      }
      if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
        return DateTime(year, month, day);
      }
    }
    return null;
  }

  static DateTime _parseExcelDateTime(String raw) {
    return _tryParseOptionalDate(raw) ?? DateTime.now();
  }

  static String _pickExcelField(Map<String, String> row, List<String> keys) {
    for (final key in keys) {
      final v = row[key];
      if (v != null && v.trim().isNotEmpty) {
        return v.trim();
      }
    }
    return '';
  }

  static int _parseExcelInt(String raw, {int fallback = 0}) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.-]'), '');
    final parsed = double.tryParse(cleaned);
    return parsed != null ? parsed.round() : fallback;
  }

  static double _parseExcelDouble(String raw, {double fallback = 0.0}) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.-]'), '');
    return double.tryParse(cleaned) ?? fallback;
  }

  // ==========================================================================
  // SUB-CATEGORY OPERATIONS
  // ==========================================================================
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
    final key = categoryName.trim().toLowerCase();
    final cleanSub = subCategoryName.trim();
    if (cleanSub.isEmpty) return;

    final list = _subCategoriesByCategory.putIfAbsent(key, () => []);
    if (!list.any((e) => e.toLowerCase() == cleanSub.toLowerCase())) {
      list.add(cleanSub);
    }
    notifyListeners();

    try {
      await http
          .post(
        Uri.parse('$_apiBaseUrl/sub-categories'),
        headers: _headers,
        body: jsonEncode({
          'category_name': categoryName.trim(),
          'sub_category_name': cleanSub,
        }),
      )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> deleteSubCategory(
      String categoryName,
      String subCategoryName,
      ) async {
    final catLower = categoryName.trim().toLowerCase();
    final subLower = subCategoryName.trim().toLowerCase();

    _subCategoriesByCategory[catLower]?.removeWhere(
          (s) => s.trim().toLowerCase() == subLower,
    );

    final Set<String> removedSkus = _products
        .where((p) =>
    p.category.trim().toLowerCase() == catLower &&
        (p.subCategory.trim().isEmpty
            ? 'general'
            : p.subCategory.trim().toLowerCase()) ==
            subLower)
        .map((p) => p.skuCode)
        .toSet();

    _products.removeWhere((p) =>
    p.category.trim().toLowerCase() == catLower &&
        (p.subCategory.trim().isEmpty
            ? 'general'
            : p.subCategory.trim().toLowerCase()) ==
            subLower);
    _transactions.removeWhere((t) => removedSkus.contains(t.skuCode));

    if (_skuLedgerFilter != null && removedSkus.contains(_skuLedgerFilter)) {
      _skuLedgerFilter = null;
    }

    notifyListeners();

    try {
      await http
          .delete(
        Uri.parse('$_apiBaseUrl/sub-categories'),
        headers: _headers,
        body: jsonEncode({
          'category_name': categoryName.trim(),
          'sub_category_name': subCategoryName.trim(),
        }),
      )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  // ==========================================================================
  // COMPUTED MIS ANALYTICS & DASHBOARD SUMMARY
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
  // AUTO CODE GENERATORS
  // ==========================================================================
  String generateAutoSku(String category) {
    final prefix = switch (category) {
      'Raw Material' => 'RM',
      'Finished Goods' => 'FG',
      'Spare Parts' => 'SP',
      'Packaging' => 'PK',
      'Assets' => 'AS',
      _ => 'GN',
    };
    final randomNum = 1000 + Random().nextInt(8999);
    return 'SKU-$prefix-$randomNum';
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
    final usedCodes = list.map((c) => c.categoryCode.trim().toUpperCase()).toSet();
    int nextNum = 1;
    while (usedCodes.contains('CAT-${nextNum.toString().padLeft(2, '0')}')) {
      nextNum++;
    }
    return 'CAT-${nextNum.toString().padLeft(2, '0')}';
  }

  // ==========================================================================
  // WAREHOUSE, BIN & CATEGORY CRUD (LIVE MYSQL)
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

      final String zoneCode = parts.isNotEmpty ? parts[0] : 'Z1';
      final String rackCode = parts.length > 1 ? parts[1] : 'R01';
      final String binCode = parts.length > 2
          ? parts.sublist(2).join('-')
          : 'B0${entry.key + 1}';

      return BinLocationModel(
        id: 'BIN-${DateTime.now().millisecondsSinceEpoch}-${entry.key}',
        warehouseId: newId,
        zoneCode: zoneCode,
        rackCode: rackCode,
        binCode: binCode,
        capacityUnits: perBinCap,
      );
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
          'bins': bins.map(_binToPayload).toList(),
        }),
      )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200 || res.statusCode == 201) {
        _isBackendConnected = true;
        await syncFromBackend();
        return;
      }
    } catch (_) {}

    final newWarehouse = WarehouseModel(
      id: newId,
      warehouseCode: warehouseCode,
      name: name,
      type: type,
      managerName: managerName,
      maxCapacity: maxCapacity,
      status: 'Active',
      bins: bins,
    );

    _warehouses.add(newWarehouse);
    _selectedWarehouseId = newWarehouse.id;
    notifyListeners();
  }

  Future<void> deleteWarehouse(String warehouseId) async {
    final int whIndex = _warehouses.indexWhere((w) => w.id == warehouseId);
    if (whIndex == -1) return;

    final WarehouseModel targetWh = _warehouses[whIndex];
    final String targetNameLower = targetWh.name.trim().toLowerCase();

    final Set<String> removedSkus = _products
        .where((p) =>
    p.warehouseId == targetWh.id ||
        p.warehouseName.trim().toLowerCase() == targetNameLower)
        .map((p) => p.skuCode)
        .toSet();

    _warehouses.removeAt(whIndex);
    _products.removeWhere((p) =>
    p.warehouseId == targetWh.id ||
        p.warehouseName.trim().toLowerCase() == targetNameLower);
    _transactions.removeWhere((t) =>
    t.warehouseName.trim().toLowerCase() == targetNameLower ||
        removedSkus.contains(t.skuCode));

    if (_selectedWarehouseId == targetWh.id) {
      _selectedWarehouseId =
      _warehouses.isNotEmpty ? _warehouses.first.id : null;
    }
    if (_productWarehouseFilter.trim().toLowerCase() == targetNameLower) {
      _productWarehouseFilter = 'All';
    }
    if (_skuLedgerFilter != null && removedSkus.contains(_skuLedgerFilter)) {
      _skuLedgerFilter = null;
    }
    notifyListeners();

    try {
      await http
          .delete(
        Uri.parse(
            '$_apiBaseUrl/warehouses/${Uri.encodeComponent(warehouseId)}'),
        headers: _headers,
      )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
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

    final WarehouseModel targetWh = _warehouses[whIndex];
    final List<BinLocationModel> updatedBins =
    List<BinLocationModel>.from(targetWh.bins);
    final List<BinLocationModel> newlyAddedBins = [];
    final int baseStamp = DateTime.now().millisecondsSinceEpoch;

    int addedCount = 0;
    int skippedCount = 0;

    for (int i = 0; i < entries.length; i++) {
      final String normalized = normalizeBinGroup(entries[i]);
      if (normalized.isEmpty) continue;

      final parts = normalized
          .split('-')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();

      final String zoneCode = parts.isNotEmpty ? parts[0] : 'Z1';
      final String rackCode = parts.length > 1 ? parts[1] : 'R01';
      final String singleBin =
      parts.length > 2 ? parts.sublist(2).join('-') : 'ALL';

      final candidate = BinLocationModel(
        id: 'BIN-${baseStamp}_$i',
        warehouseId: targetWh.id,
        zoneCode: zoneCode,
        rackCode: rackCode,
        binCode: singleBin,
        capacityUnits: capacityUnits,
      );

      final bool alreadyExists = updatedBins.any(
            (b) =>
        matchesBinGroup(b.fullBinCode, normalized) ||
            b.fullBinCode.toLowerCase() == candidate.fullBinCode.toLowerCase(),
      );

      if (alreadyExists) {
        skippedCount++;
        continue;
      }

      updatedBins.add(candidate);
      newlyAddedBins.add(candidate);
      addedCount++;
    }

    if (addedCount == 0) {
      return (
      success: false,
      message: 'Entered bin(s) already exist in ${targetWh.name}.',
      );
    }

    _warehouses[whIndex] = WarehouseModel(
      id: targetWh.id,
      warehouseCode: targetWh.warehouseCode,
      name: targetWh.name,
      type: targetWh.type,
      managerName: targetWh.managerName,
      maxCapacity: targetWh.maxCapacity,
      status: targetWh.status,
      bins: updatedBins,
    );
    notifyListeners();

    try {
      await http
          .post(
        Uri.parse(
            '$_apiBaseUrl/warehouses/${Uri.encodeComponent(warehouseId)}/bins'),
        headers: _headers,
        body: jsonEncode({
          'bins': newlyAddedBins.map(_binToPayload).toList(),
        }),
      )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}

    final String skipNote =
    skippedCount > 0 ? ' ($skippedCount duplicate skipped)' : '';
    return (
    success: true,
    message: '$addedCount bin(s) added to ${targetWh.name}$skipNote.',
    );
  }

  Future<void> deleteBinFromWarehouse(
      String warehouseId,
      String binCode,
      ) async {
    final int whIndex = _warehouses.indexWhere((w) => w.id == warehouseId);
    if (whIndex == -1) return;

    final WarehouseModel targetWh = _warehouses[whIndex];
    final String targetWhNameLower = targetWh.name.trim().toLowerCase();

    final List<String> binIdsToDelete = targetWh.bins
        .where((b) => matchesBinGroup(b.fullBinCode, binCode))
        .map((b) => b.id)
        .toList();

    targetWh.bins.removeWhere(
          (b) => matchesBinGroup(b.fullBinCode, binCode),
    );

    final Set<String> removedSkus = _products
        .where((p) =>
    (p.warehouseId == targetWh.id ||
        p.warehouseName.trim().toLowerCase() == targetWhNameLower) &&
        matchesBinGroup(p.binCode, binCode))
        .map((p) => p.skuCode)
        .toSet();

    _products.removeWhere((p) =>
    (p.warehouseId == targetWh.id ||
        p.warehouseName.trim().toLowerCase() == targetWhNameLower) &&
        matchesBinGroup(p.binCode, binCode));

    _transactions.removeWhere((t) =>
    (t.warehouseName.trim().toLowerCase() == targetWhNameLower &&
        matchesBinGroup(t.binCode, binCode)) ||
        removedSkus.contains(t.skuCode));

    if (_skuLedgerFilter != null && removedSkus.contains(_skuLedgerFilter)) {
      _skuLedgerFilter = null;
    }
    notifyListeners();

    for (final binId in binIdsToDelete) {
      try {
        await http
            .delete(
          Uri.parse('$_apiBaseUrl/bins/${Uri.encodeComponent(binId)}'),
          headers: _headers,
        )
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
  }

  Future<({bool success, String message})> updateWarehouse({
    required String warehouseId,
    required String warehouseCode,
    required String name,
    required String type,
    required String managerName,
  }) async {
    final int whIndex = _warehouses.indexWhere((w) => w.id == warehouseId);
    if (whIndex == -1) {
      return (success: false, message: 'Warehouse not found.');
    }

    final String cleanCode = warehouseCode.trim().toUpperCase();
    final String cleanName = name.trim();
    final String cleanType = type.trim();
    final String cleanManager = managerName.trim();

    if (cleanCode.isEmpty || cleanName.isEmpty) {
      return (
      success: false,
      message: 'Warehouse code and name are required.',
      );
    }

    final bool duplicateName = _warehouses.any(
          (w) =>
      w.id != warehouseId &&
          w.name.trim().toLowerCase() == cleanName.toLowerCase(),
    );
    if (duplicateName) {
      return (
      success: false,
      message: 'Another warehouse named "$cleanName" already exists.',
      );
    }

    final WarehouseModel oldWh = _warehouses[whIndex];
    final String oldNameLower = oldWh.name.trim().toLowerCase();

    _warehouses[whIndex] = WarehouseModel(
      id: oldWh.id,
      warehouseCode: cleanCode,
      name: cleanName,
      type: cleanType.isNotEmpty ? cleanType : oldWh.type,
      managerName: cleanManager.isNotEmpty ? cleanManager : oldWh.managerName,
      maxCapacity: oldWh.maxCapacity,
      status: oldWh.status,
      bins: oldWh.bins,
    );

    // Linked products ka warehouseName update karo
    for (int i = 0; i < _products.length; i++) {
      final p = _products[i];
      if (p.warehouseId == oldWh.id ||
          p.warehouseName.trim().toLowerCase() == oldNameLower) {
        _products[i] = p.copyWith(
          warehouseName: cleanName,
          updatedAt: DateTime.now(),
        );
      }
    }

    // Linked ledger transactions ka warehouseName update karo
    for (int i = 0; i < _transactions.length; i++) {
      final t = _transactions[i];
      if (t.warehouseId == oldWh.id ||
          t.warehouseName.trim().toLowerCase() == oldNameLower) {
        _transactions[i] = StockTransactionModel(
          id: t.id,
          txnCode: t.txnCode,
          timestamp: t.timestamp,
          productId: t.productId,
          skuCode: t.skuCode,
          productName: t.productName,
          uom: t.uom,
          warehouseId: t.warehouseId,
          warehouseName: cleanName,
          binCode: t.binCode,
          type: t.type,
          quantityChanged: t.quantityChanged,
          runningBalance: t.runningBalance,
          unitCost: t.unitCost,
          referenceDocNo: t.referenceDocNo,
          supplierOrDept: t.supplierOrDept,
          requestedBy: t.requestedBy,
          remarks: t.remarks,
        );
      }
    }

    if (_productWarehouseFilter.trim().toLowerCase() == oldNameLower) {
      _productWarehouseFilter = cleanName;
    }

    notifyListeners();
    await pushBulkSyncToBackend();

    return (
    success: true,
    message: 'Warehouse "$cleanName" ($cleanCode) updated successfully.',
    );
  }

  Future<({bool success, String message, String? updatedBinLabel})>
  renameBinInWarehouse({
    required String warehouseId,
    required String oldBinCode,
    required String newBinCode,
  }) async {
    final int whIndex = _warehouses.indexWhere((w) => w.id == warehouseId);
    if (whIndex == -1) {
      return (
      success: false,
      message: 'Warehouse not found.',
      updatedBinLabel: null,
      );
    }

    final String newNormalized = normalizeBinGroup(newBinCode);
    if (newNormalized.isEmpty) {
      return (
      success: false,
      message: 'Please enter a valid rack bin code.',
      updatedBinLabel: null,
      );
    }

    final WarehouseModel targetWh = _warehouses[whIndex];
    final String targetWhNameLower = targetWh.name.trim().toLowerCase();

    final bool duplicateBin = targetWh.bins.any(
          (b) =>
      !matchesBinGroup(b.fullBinCode, oldBinCode) &&
          matchesBinGroup(b.fullBinCode, newNormalized),
    );
    if (duplicateBin) {
      return (
      success: false,
      message:
      'Rack Bin "$newNormalized" already exists in ${targetWh.name}.',
      updatedBinLabel: null,
      );
    }

    final parts = newNormalized
        .split('-')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final String zoneCode = parts.isNotEmpty ? parts[0] : 'Z1';
    final String rackCode = parts.length > 1 ? parts[1] : 'R01';
    final String singleBin =
    parts.length > 2 ? parts.sublist(2).join('-') : 'ALL';

    final List<BinLocationModel> updatedBins = targetWh.bins.map((b) {
      if (matchesBinGroup(b.fullBinCode, oldBinCode)) {
        return BinLocationModel(
          id: b.id,
          warehouseId: b.warehouseId,
          zoneCode: zoneCode,
          rackCode: rackCode,
          binCode: singleBin,
          capacityUnits: b.capacityUnits,
        );
      }
      return b;
    }).toList();

    _warehouses[whIndex] = WarehouseModel(
      id: targetWh.id,
      warehouseCode: targetWh.warehouseCode,
      name: targetWh.name,
      type: targetWh.type,
      managerName: targetWh.managerName,
      maxCapacity: targetWh.maxCapacity,
      status: targetWh.status,
      bins: updatedBins,
    );

    // Linked products ka binCode update karo
    for (int i = 0; i < _products.length; i++) {
      final p = _products[i];
      if ((p.warehouseId == targetWh.id ||
          p.warehouseName.trim().toLowerCase() == targetWhNameLower) &&
          matchesBinGroup(p.binCode, oldBinCode)) {
        _products[i] = p.copyWith(
          binCode: newNormalized,
          updatedAt: DateTime.now(),
        );
      }
    }

    // Linked ledger transactions ka binCode update karo
    for (int i = 0; i < _transactions.length; i++) {
      final t = _transactions[i];
      if ((t.warehouseId == targetWh.id ||
          t.warehouseName.trim().toLowerCase() == targetWhNameLower) &&
          matchesBinGroup(t.binCode, oldBinCode)) {
        _transactions[i] = StockTransactionModel(
          id: t.id,
          txnCode: t.txnCode,
          timestamp: t.timestamp,
          productId: t.productId,
          skuCode: t.skuCode,
          productName: t.productName,
          uom: t.uom,
          warehouseId: t.warehouseId,
          warehouseName: t.warehouseName,
          binCode: newNormalized,
          type: t.type,
          quantityChanged: t.quantityChanged,
          runningBalance: t.runningBalance,
          unitCost: t.unitCost,
          referenceDocNo: t.referenceDocNo,
          supplierOrDept: t.supplierOrDept,
          requestedBy: t.requestedBy,
          remarks: t.remarks,
        );
      }
    }

    notifyListeners();
    await pushBulkSyncToBackend();

    return (
    success: true,
    message: 'Rack Bin renamed to "$newNormalized".',
    updatedBinLabel: newNormalized,
    );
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
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200 || res.statusCode == 201) {
        _isBackendConnected = true;
        await syncFromBackend();
        return;
      }
    } catch (_) {}

    final newCategory = CategoryModel(
      id: newId,
      categoryCode: categoryCode,
      name: name,
      description: description,
      status: 'Active',
    );

    _categories.add(newCategory);
    notifyListeners();
  }

  Future<void> deleteCategory(CategoryModel category) async {
    final String targetNameLower = category.name.trim().toLowerCase();

    final Set<String> removedSkus = _products
        .where((p) => p.category.trim().toLowerCase() == targetNameLower)
        .map((p) => p.skuCode)
        .toSet();

    _categories.removeWhere(
          (c) => c.name.trim().toLowerCase() == targetNameLower,
    );
    _subCategoriesByCategory.remove(targetNameLower);
    _products.removeWhere(
          (p) => p.category.trim().toLowerCase() == targetNameLower,
    );
    _transactions.removeWhere((t) => removedSkus.contains(t.skuCode));

    if (_productCategoryFilter.trim().toLowerCase() == targetNameLower) {
      _productCategoryFilter = 'All';
    }
    if (_skuLedgerFilter != null && removedSkus.contains(_skuLedgerFilter)) {
      _skuLedgerFilter = null;
    }
    notifyListeners();

    try {
      await http
          .delete(
        Uri.parse(
            '$_apiBaseUrl/categories/${Uri.encodeComponent(category.name.trim())}'),
        headers: _headers,
      )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }
  Future<({bool success, String message})> updateCategory({
    required CategoryModel category,
    required String categoryCode,
    required String name,
    required String description,
  }) async {
    final int catIndex = _categories.indexWhere(
          (c) =>
      c.id == category.id ||
          c.name.trim().toLowerCase() == category.name.trim().toLowerCase(),
    );
    if (catIndex == -1) {
      return (success: false, message: 'Category not found.');
    }

    final String cleanCode = categoryCode.trim().toUpperCase();
    final String cleanName = name.trim();
    final String cleanDesc = description.trim();

    if (cleanCode.isEmpty || cleanName.isEmpty) {
      return (
      success: false,
      message: 'Category code and name are required.',
      );
    }

    final bool duplicateName = _categories.any(
          (c) =>
      c.id != category.id &&
          c.name.trim().toLowerCase() == cleanName.toLowerCase(),
    );
    if (duplicateName) {
      return (
      success: false,
      message: 'Another category named "$cleanName" already exists.',
      );
    }

    final CategoryModel oldCat = _categories[catIndex];
    final String oldNameLower = oldCat.name.trim().toLowerCase();
    final String newNameLower = cleanName.toLowerCase();

    _categories[catIndex] = CategoryModel(
      id: oldCat.id,
      categoryCode: cleanCode,
      name: cleanName,
      description: cleanDesc,
      status: oldCat.status,
    );

    // Sub-category map key migrate karo
    if (oldNameLower != newNameLower) {
      final List<String> existingSubs =
          _subCategoriesByCategory.remove(oldNameLower) ?? <String>[];
      final List<String> targetSubs =
      _subCategoriesByCategory.putIfAbsent(newNameLower, () => <String>[]);
      for (final sub in existingSubs) {
        if (!targetSubs.any((s) => s.toLowerCase() == sub.toLowerCase())) {
          targetSubs.add(sub);
        }
      }
    }

    // Linked products ka category name update karo
    for (int i = 0; i < _products.length; i++) {
      final p = _products[i];
      if (p.category.trim().toLowerCase() == oldNameLower) {
        _products[i] = p.copyWith(
          category: cleanName,
          updatedAt: DateTime.now(),
        );
      }
    }

    if (_productCategoryFilter.trim().toLowerCase() == oldNameLower) {
      _productCategoryFilter = cleanName;
    }

    notifyListeners();
    await pushBulkSyncToBackend();

    return (
    success: true,
    message: 'Category "$cleanName" ($cleanCode) updated.',
    );
  }

  Future<({bool success, String message, String? updatedSubName})>
  renameSubCategory({
    required String categoryName,
    required String oldSubCategoryName,
    required String newSubCategoryName,
  }) async {
    final String catLower = categoryName.trim().toLowerCase();
    final String oldSubLower = oldSubCategoryName.trim().toLowerCase();
    final String cleanNewSub = newSubCategoryName.trim();

    if (cleanNewSub.isEmpty) {
      return (
      success: false,
      message: 'Sub-Category name is required.',
      updatedSubName: null,
      );
    }

    final List<String> currentSubs = getSubCategories(categoryName);
    final bool duplicateSub = currentSubs.any(
          (s) =>
      s.trim().toLowerCase() != oldSubLower &&
          s.trim().toLowerCase() == cleanNewSub.toLowerCase(),
    );
    if (duplicateSub) {
      return (
      success: false,
      message: 'Sub-Category "$cleanNewSub" already exists in $categoryName.',
      updatedSubName: null,
      );
    }

    final List<String> mapList =
    _subCategoriesByCategory.putIfAbsent(catLower, () => <String>[]);
    bool replacedInMap = false;
    for (int i = 0; i < mapList.length; i++) {
      if (mapList[i].trim().toLowerCase() == oldSubLower) {
        mapList[i] = cleanNewSub;
        replacedInMap = true;
      }
    }
    if (!replacedInMap &&
        !mapList.any((s) => s.toLowerCase() == cleanNewSub.toLowerCase())) {
      mapList.add(cleanNewSub);
    }

    // Linked products ka subCategory update karo
    for (int i = 0; i < _products.length; i++) {
      final p = _products[i];
      final String pSubLower =
      p.subCategory.trim().isEmpty ? 'general' : p.subCategory.trim().toLowerCase();
      if (p.category.trim().toLowerCase() == catLower &&
          pSubLower == oldSubLower) {
        _products[i] = p.copyWith(
          subCategory: cleanNewSub,
          updatedAt: DateTime.now(),
        );
      }
    }

    notifyListeners();
    await pushBulkSyncToBackend();

    return (
    success: true,
    message: 'Sub-Category renamed to "$cleanNewSub".',
    updatedSubName: cleanNewSub,
    );
  }

  // ==========================================================================
  // PRODUCTS, GRN, MATERIAL ISSUE & ADJUSTMENTS (LIVE MYSQL)
  // ==========================================================================
  Future<void> saveProduct(ProductModel product, {bool isEdit = false}) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/products'),
        headers: _headers,
        body: jsonEncode(_productToPayload(product)),
      )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200 || res.statusCode == 201) {
        _isBackendConnected = true;
        await syncFromBackend();
        return;
      }
    } catch (_) {}

    if (isEdit) {
      final idx = _products.indexWhere((p) => p.id == product.id);
      if (idx != -1) {
        _products[idx] = product.copyWith(updatedAt: DateTime.now());
      }
    } else {
      _products.insert(0, product);
      if (product.currentStock > 0) {
        _transactions.insert(
          0,
          StockTransactionModel(
            id: 'TXN-${DateTime.now().millisecondsSinceEpoch}',
            txnCode: 'TXN-${9100 + _transactions.length}',
            timestamp: DateTime.now(),
            productId: product.id,
            skuCode: product.skuCode,
            productName: product.productName,
            uom: product.uom,
            warehouseId: product.warehouseId,
            warehouseName: product.warehouseName,
            binCode: product.binCode,
            type: TxnType.inwardGrn,
            quantityChanged: product.currentStock,
            runningBalance: product.currentStock,
            unitCost: product.purchasePrice,
            referenceDocNo: 'OPENING-BAL',
            supplierOrDept: 'Opening Catalogue Registration',
            requestedBy: 'Inventory Admin',
            remarks: 'Initial stock balance registered in Product Master',
          ),
        );
      }
    }
    notifyListeners();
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

    WarehouseModel? matchedWh;
    for (final w in warehouses) {
      if (w.name.toLowerCase() == targetWarehouseName.toLowerCase()) {
        matchedWh = w;
        break;
      }
    }

    BinLocationModel? matchedBin;
    if (matchedWh != null) {
      for (final b in matchedWh.bins) {
        if (matchesBinGroup(targetBinCode, b.fullBinCode)) {
          matchedBin = b;
          break;
        }
      }
    }

    final resolvedWhId = matchedWh?.id ??
        (product.warehouseName.toLowerCase() ==
            targetWarehouseName.toLowerCase()
            ? product.warehouseId
            : 'WH-CUSTOM-${DateTime.now().millisecondsSinceEpoch}');

    final resolvedBinId = matchedBin?.id ??
        (product.binCode.toLowerCase() == targetBinCode.toLowerCase()
            ? product.binId
            : 'BIN-CUSTOM-${DateTime.now().millisecondsSinceEpoch}');

    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/grn-inward'),
        headers: _headers,
        body: jsonEncode({
          'product_id': product.id,
          'warehouse_id': resolvedWhId,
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
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        _isBackendConnected = true;
        await syncFromBackend();
        return;
      }
    } catch (_) {}

    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx == -1) return;

    final updatedStock = _products[idx].currentStock + qtyReceived;
    _products[idx] = _products[idx].copyWith(
      currentStock: updatedStock,
      purchasePrice: unitCost,
      warehouseId: resolvedWhId,
      warehouseName: targetWarehouseName,
      binId: resolvedBinId,
      binCode: targetBinCode,
      updatedAt: DateTime.now(),
    );

    _transactions.insert(
      0,
      StockTransactionModel(
        id: 'TXN-${DateTime.now().millisecondsSinceEpoch}',
        txnCode: 'TXN-${9100 + _transactions.length}',
        timestamp: DateTime.now(),
        productId: product.id,
        skuCode: product.skuCode,
        productName: product.productName,
        uom: product.uom,
        warehouseId: resolvedWhId,
        warehouseName: targetWarehouseName,
        binCode: targetBinCode,
        type: TxnType.inwardGrn,
        quantityChanged: qtyReceived,
        runningBalance: updatedStock,
        unitCost: unitCost,
        referenceDocNo: poReferenceNo,
        supplierOrDept: supplierName,
        requestedBy: receivedBy,
        remarks: remarks,
      ),
    );
    notifyListeners();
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

    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx == -1) {
      return (success: false, message: 'Product not found in Product Master.');
    }

    final current = _products[idx];
    final newBalance = current.currentStock + qtyDelta;
    if (newBalance < 0) {
      return (
      success: false,
      message:
      'Insufficient stock: cannot deduct ${qtyDelta.abs()} ${current.uom} from ${current.currentStock} ${current.uom}.',
      );
    }

    final parts = <String>[
      reasonType,
      if (projectName.trim().isNotEmpty) 'Project: ${projectName.trim()}',
      if (remarks.trim().isNotEmpty) remarks.trim(),
    ];

    final resolvedVoucher = voucherNo.trim().isEmpty
        ? generateNextAdjustmentSlip()
        : voucherNo.trim();
    final combinedRemarks = parts.join(' | ');
    final resolvedReporter =
    reportedBy.trim().isEmpty ? 'Store Staff' : reportedBy.trim();

    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/stock-adjustment'),
        headers: _headers,
        body: jsonEncode({
          'product_id': current.id,
          'qty_delta': qtyDelta,
          'voucher_no': resolvedVoucher,
          'reason_type': reasonType,
          'reported_by': resolvedReporter,
          'remarks': combinedRemarks,
        }),
      )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        _isBackendConnected = true;
        await syncFromBackend();
        final sign = qtyDelta > 0 ? '+$qtyDelta' : '$qtyDelta';
        return (
        success: true,
        message:
        '$reasonType posted ($sign ${current.uom}) for ${current.skuCode}. New balance: $newBalance ${current.uom}',
        );
      }
    } catch (_) {}

    _products[idx] = current.copyWith(
      currentStock: newBalance,
      updatedAt: DateTime.now(),
    );

    _transactions.insert(
      0,
      StockTransactionModel(
        id: 'TXN-ADJ-${DateTime.now().millisecondsSinceEpoch}',
        txnCode: resolvedVoucher,
        timestamp: DateTime.now(),
        productId: current.id,
        skuCode: current.skuCode,
        productName: current.productName,
        uom: current.uom,
        warehouseId: current.warehouseId,
        warehouseName: current.warehouseName,
        binCode: current.binCode,
        type: TxnType.adjustment,
        quantityChanged: qtyDelta,
        runningBalance: newBalance,
        unitCost: current.purchasePrice,
        referenceDocNo: resolvedVoucher,
        supplierOrDept: reasonType,
        requestedBy: resolvedReporter,
        remarks: combinedRemarks,
      ),
    );
    notifyListeners();

    final sign = qtyDelta > 0 ? '+$qtyDelta' : '$qtyDelta';
    return (
    success: true,
    message:
    '$reasonType posted ($sign ${current.uom}) for ${current.skuCode}. New balance: $newBalance ${current.uom}',
    );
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
    String projectName = '',
    String remarks = '',
  }) async {
    if (goodQty < 0 || damagedQty < 0) {
      return (success: false, message: 'Quantities cannot be negative.');
    }
    if (goodQty == 0 && damagedQty == 0) {
      return (
      success: false,
      message: 'Enter Good Qty or Damaged Qty greater than 0.',
      );
    }

    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx == -1) {
      return (success: false, message: 'Product not found in Product Master.');
    }

    final current = _products[idx];
    final newBalance = current.currentStock + goodQty;

    final resolvedVoucher = voucherNo.trim().isEmpty
        ? generateNextAdjustmentSlip()
        : voucherNo.trim();
    final resolvedUser =
    returnedBy.trim().isEmpty ? 'Store Staff' : returnedBy.trim();

    final details = <String>[
      'Project Return',
      'Good: $goodQty ${current.uom}',
      'Damaged: $damagedQty ${current.uom}',
      if (projectName.trim().isNotEmpty) 'Project: ${projectName.trim()}',
      if (remarks.trim().isNotEmpty) remarks.trim(),
    ];

    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/stock-adjustment'),
        headers: _headers,
        body: jsonEncode({
          'product_id': current.id,
          'qty_delta': goodQty,
          'voucher_no': resolvedVoucher,
          'reason_type': 'Project Return',
          'reported_by': resolvedUser,
          'remarks': details.join(' | '),
        }),
      )
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        if (damagedQty > 0) {
          final dmgParts = <String>[
            'Damaged on Project Return',
            'Damaged Qty: -$damagedQty ${current.uom}',
            if (projectName.trim().isNotEmpty) 'Project: ${projectName.trim()}',
            if (remarks.trim().isNotEmpty) remarks.trim(),
          ];
          await http
              .post(
            Uri.parse('$_apiBaseUrl/stock-adjustment'),
            headers: _headers,
            body: jsonEncode({
              'product_id': current.id,
              'qty_delta': 0,
              'voucher_no': '$resolvedVoucher-DMG',
              'reason_type': 'Damage / Scrap',
              'reported_by': resolvedUser,
              'remarks': dmgParts.join(' | '),
            }),
          )
              .timeout(const Duration(seconds: 5));
        }

        _isBackendConnected = true;
        await syncFromBackend();
        return (
        success: true,
        message:
        'Return posted: +$goodQty ${current.uom} added to stock, $damagedQty ${current.uom} logged as damaged. Stock: $newBalance ${current.uom}',
        );
      }
    } catch (_) {}

    _products[idx] = current.copyWith(
      currentStock: newBalance,
      updatedAt: DateTime.now(),
    );

    _transactions.insert(
      0,
      StockTransactionModel(
        id: 'TXN-RET-${DateTime.now().millisecondsSinceEpoch}',
        txnCode: resolvedVoucher,
        timestamp: DateTime.now(),
        productId: current.id,
        skuCode: current.skuCode,
        productName: current.productName,
        uom: current.uom,
        warehouseId: current.warehouseId,
        warehouseName: current.warehouseName,
        binCode: current.binCode,
        type: TxnType.adjustment,
        quantityChanged: goodQty,
        runningBalance: newBalance,
        unitCost: current.purchasePrice,
        referenceDocNo: resolvedVoucher,
        supplierOrDept: 'Project Return',
        requestedBy: resolvedUser,
        remarks: details.join(' | '),
      ),
    );

    if (damagedQty > 0) {
      final dmgParts = <String>[
        'Damaged on Project Return',
        'Damaged Qty: -$damagedQty ${current.uom}',
        if (projectName.trim().isNotEmpty) 'Project: ${projectName.trim()}',
        if (remarks.trim().isNotEmpty) remarks.trim(),
      ];
      _transactions.insert(
        0,
        StockTransactionModel(
          id: 'TXN-DMG-${DateTime.now().millisecondsSinceEpoch + 1}',
          txnCode: '$resolvedVoucher-DMG',
          timestamp: DateTime.now(),
          productId: current.id,
          skuCode: current.skuCode,
          productName: current.productName,
          uom: current.uom,
          warehouseId: current.warehouseId,
          warehouseName: current.warehouseName,
          binCode: current.binCode,
          type: TxnType.adjustment,
          quantityChanged: 0,
          runningBalance: newBalance,
          unitCost: current.purchasePrice,
          referenceDocNo: resolvedVoucher,
          supplierOrDept: 'Damage / Scrap',
          requestedBy: resolvedUser,
          remarks: dmgParts.join(' | '),
        ),
      );
    }

    notifyListeners();
    return (
    success: true,
    message:
    'Return posted: +$goodQty ${current.uom} added to stock, $damagedQty ${current.uom} logged as damaged. Stock: $newBalance ${current.uom}',
    );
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
          .timeout(const Duration(seconds: 5));

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && body['success'] == true) {
        _isBackendConnected = true;
        await syncFromBackend();
        return (
        success: true,
        message:
        'Dispatched $qtyToIssue ${product.uom} of ${product.skuCode} via slip $issueSlipNo.',
        );
      } else if (res.statusCode == 400) {
        return (
        success: false,
        message: body['message']?.toString() ?? 'Material issue failed.',
        );
      }
    } catch (_) {}

    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx == -1) {
      return (success: false, message: 'Selected SKU not found in catalogue.');
    }
    final currentAvailable = _products[idx].currentStock;
    if (qtyToIssue > currentAvailable) {
      return (
      success: false,
      message:
      'Insufficient stock in bin ${_products[idx].binCode}! Available: $currentAvailable ${_products[idx].uom}, Requested: $qtyToIssue ${_products[idx].uom}.',
      );
    }

    final newBalance = currentAvailable - qtyToIssue;
    _products[idx] = _products[idx].copyWith(
      currentStock: newBalance,
      updatedAt: DateTime.now(),
    );

    _transactions.insert(
      0,
      StockTransactionModel(
        id: 'TXN-${DateTime.now().millisecondsSinceEpoch}',
        txnCode: 'TXN-${9100 + _transactions.length}',
        timestamp: DateTime.now(),
        productId: product.id,
        skuCode: product.skuCode,
        productName: product.productName,
        uom: product.uom,
        warehouseId: product.warehouseId,
        warehouseName: product.warehouseName,
        binCode: product.binCode,
        type: TxnType.materialIssue,
        quantityChanged: -qtyToIssue,
        runningBalance: newBalance,
        unitCost: product.purchasePrice,
        referenceDocNo: issueSlipNo,
        supplierOrDept: issueToDepartment,
        requestedBy: requestedBy,
        remarks: remarks,
      ),
    );
    notifyListeners();
    return (
    success: true,
    message:
    'Dispatched $qtyToIssue ${product.uom} of ${product.skuCode} via slip $issueSlipNo.',
    );
  }

  // ==========================================================================
  // PRODUCT REQUESTS (LIVE MYSQL)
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

    _productRequests.insert(0, req);
    notifyListeners();
    await _persistProductRequest(req);

    return (
    success: true,
    message:
    'Product Request ${req.requestNo} (${req.requestedQty} ${req.uom} of ${req.skuCode}) sent to Purchase.',
    );
  }

  void updateProductRequestStatus(String requestId, RequestStatus newStatus) {
    final idx = _productRequests.indexWhere((r) => r.id == requestId);
    if (idx == -1) return;
    _productRequests[idx] = _productRequests[idx].copyWith(status: newStatus);
    notifyListeners();
    _patchProductRequestStatus(requestId, newStatus);
  }

  // ==========================================================================
  // STOCK APPROVAL REQUESTS (LIVE MYSQL)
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

    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx == -1) {
      return (success: false, message: 'Selected SKU not found in catalogue.');
    }

    final liveProduct = _products[idx];
    if (qtyToIssue > liveProduct.currentStock) {
      return (
      success: false,
      message:
      'Insufficient stock in bin ${liveProduct.binCode}! Available: ${liveProduct.currentStock} ${liveProduct.uom}, Requested: $qtyToIssue ${liveProduct.uom}.',
      );
    }

    final resolvedSlip = issueSlipNo.trim().isEmpty
        ? generateNextIssueSlip()
        : issueSlipNo.trim();

    final req = StockRequestModel(
      id: 'SREQ-${DateTime.now().microsecondsSinceEpoch}',
      voucherNo: resolvedSlip,
      type: StockRequestType.materialIssue,
      productId: liveProduct.id,
      skuCode: liveProduct.skuCode,
      productName: liveProduct.productName,
      uom: liveProduct.uom,
      warehouseId: liveProduct.warehouseId,
      warehouseName: liveProduct.warehouseName,
      binCode: liveProduct.binCode,
      quantity: qtyToIssue,
      unitCost: liveProduct.purchasePrice,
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

    _stockRequests.insert(0, req);
    notifyListeners();
    await _persistStockRequest(req);

    return (
    success: true,
    message:
    'Issue Request ${req.voucherNo} (-$qtyToIssue ${liveProduct.uom}) sent to Requests for approval.',
    );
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

    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx == -1) {
      return (success: false, message: 'Product not found in Product Master.');
    }

    final liveProduct = _products[idx];
    if (qtyToDeduct > liveProduct.currentStock) {
      return (
      success: false,
      message:
      'Insufficient stock: cannot deduct $qtyToDeduct ${liveProduct.uom} from ${liveProduct.currentStock} ${liveProduct.uom}.',
      );
    }

    final resolvedVoucher = voucherNo.trim().isEmpty
        ? generateNextAdjustmentSlip()
        : voucherNo.trim();

    final req = StockRequestModel(
      id: 'SREQ-${DateTime.now().microsecondsSinceEpoch}',
      voucherNo: resolvedVoucher,
      type: StockRequestType.damageAdjustment,
      productId: liveProduct.id,
      skuCode: liveProduct.skuCode,
      productName: liveProduct.productName,
      uom: liveProduct.uom,
      warehouseId: liveProduct.warehouseId,
      warehouseName: liveProduct.warehouseName,
      binCode: liveProduct.binCode,
      quantity: qtyToDeduct,
      unitCost: liveProduct.purchasePrice,
      partyOrDept: 'Damage / Scrap',
      requestedBy:
      reportedBy.trim().isEmpty ? 'Store Staff' : reportedBy.trim(),
      remarks: remarks.trim(),
      status: StockApprovalStatus.pending,
      createdAt: DateTime.now(),
    );

    _stockRequests.insert(0, req);
    notifyListeners();
    await _persistStockRequest(req);

    return (
    success: true,
    message:
    'Damage Adjustment ${req.voucherNo} (-$qtyToDeduct ${liveProduct.uom}) sent to Requests for approval.',
    );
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
    if (goodQty < 0 || damagedQty < 0) {
      return (success: false, message: 'Quantities cannot be negative.');
    }
    if (goodQty == 0 && damagedQty == 0) {
      return (
      success: false,
      message: 'Enter Good Qty or Damaged Qty greater than 0.',
      );
    }

    final idx = _products.indexWhere((p) => p.id == product.id);
    if (idx == -1) {
      return (success: false, message: 'Product not found in Product Master.');
    }

    final liveProduct = _products[idx];
    final resolvedVoucher = voucherNo.trim().isEmpty
        ? generateNextAdjustmentSlip()
        : voucherNo.trim();

    final req = StockRequestModel(
      id: 'SREQ-${DateTime.now().microsecondsSinceEpoch}',
      voucherNo: resolvedVoucher,
      type: StockRequestType.projectReturn,
      productId: liveProduct.id,
      skuCode: liveProduct.skuCode,
      productName: liveProduct.productName,
      uom: liveProduct.uom,
      warehouseId: liveProduct.warehouseId,
      warehouseName: liveProduct.warehouseName,
      binCode: liveProduct.binCode,
      goodQty: goodQty,
      damagedQty: damagedQty,
      unitCost: liveProduct.purchasePrice,
      partyOrDept: 'Project Return',
      requestedBy:
      returnedBy.trim().isEmpty ? 'Store Staff' : returnedBy.trim(),
      projectId: projectId,
      projectName: projectName.trim(),
      remarks: remarks.trim(),
      status: StockApprovalStatus.pending,
      createdAt: DateTime.now(),
    );

    _stockRequests.insert(0, req);
    notifyListeners();
    await _persistStockRequest(req);

    return (
    success: true,
    message:
    'Project Return ${req.voucherNo} (+$goodQty ${liveProduct.uom}) sent to Requests for approval.',
    );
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

    _stockRequests.insert(0, req);
    notifyListeners();
    await _persistStockRequest(req);

    return (
    success: true,
    message:
    'Material Request ${req.voucherNo} ($cleanName • $requestedQty ${req.uom}) sent to Inventory Manager.',
    );
  }

  Future<({bool success, String message})> forwardMaterialRequestToPurchase(
      String requestId, {
        int? updatedQty,
        double? updatedUnitPrice,
        RequestPriority? updatedPriority,
        String managerNote = '',
      }) async {
    final reqIdx = _stockRequests.indexWhere((r) => r.id == requestId);
    if (reqIdx == -1) {
      return (success: false, message: 'Request not found.');
    }

    final req = _stockRequests[reqIdx];
    if (req.type != StockRequestType.materialRequest) {
      return (
      success: false,
      message: 'Only Material Requests can be forwarded to Purchase.',
      );
    }
    if (req.status != StockApprovalStatus.pending) {
      return (
      success: false,
      message: 'Request is already ${req.status.name}.',
      );
    }

    final int finalQty = (updatedQty ?? req.quantity).clamp(1, 999999);
    final double finalPrice = (updatedUnitPrice ?? req.unitCost) < 0
        ? 0.0
        : (updatedUnitPrice ?? req.unitCost);
    final RequestPriority finalPriority = updatedPriority ?? req.priority;

    final String prNo = generateNextRequestNo();
    final List<String> noteParts = [
      'Ref: ${req.voucherNo}',
      if (req.projectName.isNotEmpty) 'Project: ${req.projectName}',
      if (req.partyOrDept.isNotEmpty) 'Dept: ${req.partyOrDept}',
      if (req.remarks.isNotEmpty) req.remarks,
      if (managerNote.trim().isNotEmpty) 'Inv Mgr: ${managerNote.trim()}',
    ];

    final purchaseReq = ProductRequestModel(
      id: 'REQ-${DateTime.now().microsecondsSinceEpoch}',
      requestNo: prNo,
      productId: req.productId.isNotEmpty
          ? req.productId
          : 'NEW-${DateTime.now().millisecondsSinceEpoch}',
      skuCode: req.skuCode,
      productName: req.productName,
      category: req.category,
      warehouseId: req.warehouseId,
      warehouseName: req.warehouseName,
      binCode: req.binCode,
      requestedQty: finalQty,
      uom: req.uom,
      estimatedUnitPrice: finalPrice,
      priority: finalPriority,
      status: RequestStatus.pending,
      requestedBy: '${req.requestedBy} (via Inventory Mgr)',
      requiredByDate:
      req.requiredByDate ?? DateTime.now().add(const Duration(days: 7)),
      createdAt: DateTime.now(),
      remarks: noteParts.join(' | '),
    );

    final updatedStockReq = req.copyWith(
      quantity: finalQty,
      unitCost: finalPrice,
      priority: finalPriority,
      remarks: managerNote.trim().isNotEmpty
          ? (req.remarks.isEmpty
          ? 'Mgr: ${managerNote.trim()}'
          : '${req.remarks} | Mgr: ${managerNote.trim()}')
          : req.remarks,
      status: StockApprovalStatus.approved,
      forwardedPrNo: prNo,
      actionedAt: DateTime.now(),
    );

    _productRequests.insert(0, purchaseReq);
    _stockRequests[reqIdx] = updatedStockReq;
    notifyListeners();

    await _persistProductRequest(purchaseReq);
    await _persistStockRequest(updatedStockReq);

    return (
    success: true,
    message:
    'Forwarded ${req.voucherNo} (${req.productName}) to Purchase Module as $prNo.',
    );
  }

  Future<({bool success, String message})> approveStockRequest(
      String requestId,
      ) async {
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

    if (req.type == StockRequestType.materialRequest) {
      return forwardMaterialRequestToPurchase(requestId);
    }

    final prodIdx = _products.indexWhere((p) => p.id == req.productId);
    if (prodIdx == -1) {
      return (
      success: false,
      message: 'Product ${req.skuCode} no longer exists in Product Master.',
      );
    }

    final liveProduct = _products[prodIdx];
    ({bool success, String message}) execResult;

    switch (req.type) {
      case StockRequestType.materialIssue:
        final String combinedRemarks = req.projectName.trim().isEmpty
            ? req.remarks
            : (req.remarks.trim().isEmpty
            ? 'Project: ${req.projectName.trim()}'
            : 'Project: ${req.projectName.trim()} | ${req.remarks.trim()}');

        execResult = await issueMaterialOutward(
          product: liveProduct,
          qtyToIssue: req.quantity,
          issueSlipNo: req.voucherNo,
          issueToDepartment: req.partyOrDept,
          requestedBy: req.requestedBy,
          remarks: combinedRemarks,
        );

        if (execResult.success &&
            req.projectId != null &&
            req.projectId!.isNotEmpty) {
          ProjectService.instance.recordIssueFromMaterialScreen(
            projectId: req.projectId!,
            slipNo: req.voucherNo,
            product: liveProduct,
            quantity: req.quantity,
            handledBy: req.requestedBy,
            remarks: req.remarks,
          );
        }
        break;

      case StockRequestType.damageAdjustment:
        execResult = await recordStockAdjustment(
          product: liveProduct,
          qtyDelta: -req.quantity,
          voucherNo: req.voucherNo,
          reasonType: 'Damage / Scrap',
          reportedBy: req.requestedBy,
          projectName: '',
          remarks: req.remarks,
        );
        break;

      case StockRequestType.projectReturn:
        execResult = await recordProjectReturn(
          product: liveProduct,
          goodQty: req.goodQty,
          damagedQty: req.damagedQty,
          voucherNo: req.voucherNo,
          returnedBy: req.requestedBy,
          projectName: req.projectName,
          remarks: req.remarks,
        );

        if (execResult.success &&
            req.projectId != null &&
            req.projectId!.isNotEmpty) {
          ProjectService.instance.recordReturnFromMaterialScreen(
            projectId: req.projectId!,
            voucherNo: req.voucherNo,
            product: liveProduct,
            goodQty: req.goodQty,
            damagedQty: req.damagedQty,
            returnedBy: req.requestedBy,
            remarks: req.remarks,
          );
        }
        break;

      case StockRequestType.materialRequest:
        return forwardMaterialRequestToPurchase(requestId);
    }

    if (!execResult.success) {
      return execResult;
    }

    final updatedIdx = _stockRequests.indexWhere((r) => r.id == requestId);
    final updatedReq = req.copyWith(
      status: StockApprovalStatus.approved,
      actionedAt: DateTime.now(),
    );
    if (updatedIdx != -1) {
      _stockRequests[updatedIdx] = updatedReq;
    }
    notifyListeners();
    await _persistStockRequest(updatedReq);

    return (
    success: true,
    message: 'Approved ${req.voucherNo}: ${execResult.message}',
    );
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

    final updatedReq = req.copyWith(
      status: StockApprovalStatus.rejected,
      rejectionReason: reason.trim(),
      actionedAt: DateTime.now(),
    );
    _stockRequests[reqIdx] = updatedReq;
    notifyListeners();
    _persistStockRequest(updatedReq);

    return (
    success: true,
    message: 'Rejected ${req.voucherNo}. Inventory stock unchanged.',
    );
  }

  // ==========================================================================
  // PRIVATE MYSQL SERIALIZATION & API HELPERS
  // ==========================================================================
  Future<void> _persistProductRequest(ProductRequestModel req) async {
    try {
      await http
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
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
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
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> _persistStockRequest(StockRequestModel req) async {
    try {
      await http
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
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Map<String, dynamic> _binToPayload(BinLocationModel b) => {
    'id': b.id,
    'warehouse_id': b.warehouseId,
    'zone_code': b.zoneCode,
    'rack_code': b.rackCode,
    'bin_code': b.binCode,
    'capacity_units': b.capacityUnits,
  };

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

  Map<String, dynamic> _txnToPayload(StockTransactionModel t) => {
    'id': t.id,
    'txn_code': t.txnCode,
    'product_id': t.productId,
    'sku_code': t.skuCode,
    'product_name': t.productName,
    'uom': t.uom,
    'warehouse_id': t.warehouseId,
    'warehouse_name': t.warehouseName,
    'bin_code': t.binCode,
    'txn_type': switch (t.type) {
      TxnType.inwardGrn => 'INWARD_GRN',
      TxnType.materialIssue => 'MATERIAL_ISSUE',
      TxnType.adjustment => 'ADJUSTMENT',
      _ => 'ADJUSTMENT',
    },
    'quantity_changed': t.quantityChanged,
    'running_balance': t.runningBalance,
    'unit_cost': t.unitCost,
    'reference_doc_no': t.referenceDocNo,
    'supplier_or_department': t.supplierOrDept,
    'requested_by': t.requestedBy,
    'remarks': t.remarks,
    'created_at': t.timestamp.toIso8601String(),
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

Excel _decodeExcelBytesIsolate(Uint8List bytes) {
  return Excel.decodeBytes(bytes);
}