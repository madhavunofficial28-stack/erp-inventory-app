import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../06_inventory_module/models/inventory_models.dart';
import '../../06_inventory_module/services/inventory_service.dart';
import '../models/purchase_models.dart';
import '../theme/purchase_theme.dart';

class PurchaseService extends ChangeNotifier {
  static PurchaseService? _instance;
  static PurchaseService get instance =>
      _instance ??= PurchaseService._internal();
  factory PurchaseService() => instance;

  PurchaseService._internal() {
    _inventory.addListener(_onInventoryChanged);
  }

  final InventoryService _inventory = InventoryService.instance;

  void _onInventoryChanged() {
    notifyListeners();
  }

  String get _apiBaseUrl => '${_inventory.rootApiBaseUrl}/purchase';
  Map<String, String> get _headers => _inventory.authHeaders;

  bool _isBackendConnected = false;
  bool _isSyncing = false;
  bool get isBackendConnected => _isBackendConnected;
  bool get isSyncing => _isSyncing;

  // Theme sync with Inventory Module
  bool get isDarkMode => _inventory.isDarkMode;
  InvPalette get palette => _inventory.palette;
  void toggleTheme() => _inventory.toggleTheme();

  // Navigation & Search State
  int _activeTabIndex = 0;
  int get activeTabIndex => _activeTabIndex;

  String _globalSearchQuery = '';
  String get globalSearchQuery => _globalSearchQuery;

  // Live MySQL Mode by default (toggle ON for standalone offline testing)
  bool _useDummyTestMode = false;
  bool get useDummyTestMode => _useDummyTestMode;

  void toggleDummyTestMode(bool val) {
    _useDummyTestMode = val;
    notifyListeners();
    if (!val) {
      syncFromBackend();
    }
  }

  // Core Purchase Data Lists
  final List<VendorModel> _vendors = [];
  final List<PurchaseOrderModel> _purchaseOrders = [];
  final List<ProductRequestModel> _purchaseQueue = [];
  final Map<String, ({String rejectedBy, String reason})>
  _rejectedRequestDetails = {};

  List<VendorModel> get vendors => List.unmodifiable(_vendors);
  List<PurchaseOrderModel> get purchaseOrders =>
      List.unmodifiable(_purchaseOrders);
  List<ProductRequestModel> get purchaseQueue =>
      List.unmodifiable(_purchaseQueue);

  // Directly linked to Inventory Module's Product Requests & Low Stock
  List<ProductRequestModel> get inventoryRequests => _inventory.productRequests;
  List<ProductModel> get inventoryProducts => _inventory.products;
  List<ProductModel> get lowStockProducts => _inventory.criticalWatchlist;

  ({String rejectedBy, String reason})? getRejectionDetails(String requestId) =>
      _rejectedRequestDetails[requestId];

  /// Fetches Vendors, Purchase Orders, Queue & Rejections from MySQL (`/api/purchase/state`)
  Future<void> syncFromBackend() async {
    if (_useDummyTestMode || _isSyncing) return;
    _isSyncing = true;
    await Future<void>.delayed(Duration.zero);
    notifyListeners();

    try {
      final res = await http
          .get(Uri.parse('$_apiBaseUrl/state'), headers: _headers)
          .timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          _vendors
            ..clear()
            ..addAll((data['vendors'] as List<dynamic>? ?? [])
                .map((e) => _vendorFromJson(e as Map<String, dynamic>)));

          _purchaseOrders
            ..clear()
            ..addAll((data['purchaseOrders'] as List<dynamic>? ?? [])
                .map((e) => _orderFromJson(e as Map<String, dynamic>)));

          _purchaseQueue
            ..clear()
            ..addAll((data['purchaseQueue'] as List<dynamic>? ?? [])
                .map((e) => _queueItemFromJson(e as Map<String, dynamic>)));

          _rejectedRequestDetails.clear();
          for (final item in (data['rejections'] as List<dynamic>? ?? [])) {
            final j = item as Map<String, dynamic>;
            final reqId = (j['request_id'] ?? '').toString();
            if (reqId.isNotEmpty) {
              _rejectedRequestDetails[reqId] = (
              rejectedBy: (j['rejected_by'] ?? 'Staff').toString(),
              reason: (j['reason'] ?? '').toString(),
              );
            }
          }

          _isBackendConnected = true;
        }
      } else {
        _isBackendConnected = false;
      }
    } catch (e) {
      debugPrint('[PURCHASE_SYNC] Offline or error: $e');
      _isBackendConnected = false;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  void navigateToTab(int index) {
    _activeTabIndex = index;
    notifyListeners();
  }

  void setGlobalSearch(String query) {
    _globalSearchQuery = query.trim();
    notifyListeners();
  }

  String generateNextPoNumber() {
    final year = DateTime.now().year;
    int seq = 1001 + _purchaseOrders.length;
    String code = 'PO-$year-$seq';
    while (_purchaseOrders.any((o) => o.poNumber == code)) {
      seq++;
      code = 'PO-$year-$seq';
    }
    return code;
  }

  String generateNextVendorCode() {
    int seq = 101 + _vendors.length;
    String code = 'VND-$seq';
    while (_vendors.any((v) => v.vendorCode == code)) {
      seq++;
      code = 'VND-$seq';
    }
    return code;
  }

  // ==========================================================================
  // DASHBOARD KPI SUMMARY
  // ==========================================================================
  PurchaseDashboardSummary getDashboardSummary() {
    final pendingReqs = inventoryRequests
        .where((r) => r.status == RequestStatus.pending)
        .length;

    final pendingAction = _purchaseOrders
        .where((o) => o.approvalStatus == AccountsApprovalStatus.pending)
        .toList();

    final approvedOrders = _purchaseOrders
        .where((o) => o.approvalStatus == AccountsApprovalStatus.approved)
        .toList();

    final inTransit = approvedOrders
        .where((o) => !o.isReceivedInInventory && !o.isRejectedByInventory)
        .length;

    final completed =
        approvedOrders.where((o) => o.isReceivedInInventory).length;

    final double totalSpend = approvedOrders.fold(
      0.0,
          (sum, o) => sum + o.totalPrice,
    );
    final double pendingVal = pendingAction.fold(
      0.0,
          (sum, o) => sum + o.totalPrice,
    );

    return PurchaseDashboardSummary(
      totalApprovedSpend: totalSpend,
      pendingApprovalValue: pendingVal,
      pendingRequisitions: pendingReqs,
      pendingAccountsAction: pendingAction.length,
      approvedInTransit: inTransit,
      completedGrnCount: completed,
      activeVendors: _vendors.length,
    );
  }

  // ==========================================================================
  // 1. QUEUE & REQUISITION ACTIONS (ATOMIC NODE.JS ENDPOINTS)
  // ==========================================================================
  void sendRequestToPurchase(ProductRequestModel req) {
    final alreadyQueued = _purchaseQueue.any((r) => r.id == req.id);
    if (!alreadyQueued) {
      _purchaseQueue.insert(0, req);
    }
    if (_useDummyTestMode) {
      _inventory.updateProductRequestStatus(req.id, RequestStatus.poCreated);
      notifyListeners();
      return;
    }
    notifyListeners();
    _postQueueAndSync(req);
  }

  void sendLowStockToPurchase(ProductModel product) {
    final alreadyQueued = _purchaseQueue.any(
          (r) => r.productId == product.id && r.requestNo.startsWith('LOW-'),
    );
    if (alreadyQueued) return;

    final int suggestedQty =
    (product.minReorderLevel - product.currentStock) > 0
        ? (product.minReorderLevel - product.currentStock)
        : 10;

    final req = ProductRequestModel(
      id: 'LOW-${product.id}-${DateTime.now().millisecondsSinceEpoch}',
      requestNo: 'LOW-${product.skuCode}',
      productId: product.id,
      skuCode: product.skuCode,
      productName: product.productName,
      category: product.category,
      warehouseId: product.warehouseId,
      warehouseName: product.warehouseName,
      binCode: product.binCode,
      requestedQty: suggestedQty,
      uom: product.uom,
      estimatedUnitPrice: product.purchasePrice,
      priority: product.currentStock <= 0
          ? RequestPriority.critical
          : RequestPriority.urgent,
      status: RequestStatus.poCreated,
      requestedBy: 'Low-Stock Alert',
      requiredByDate: DateTime.now().add(const Duration(days: 3)),
      createdAt: DateTime.now(),
      remarks: 'Auto-queued from Low Stock Reorder Watchlist',
    );

    _purchaseQueue.insert(0, req);
    notifyListeners();
    if (!_useDummyTestMode) {
      _postQueueAndSync(req);
    }
  }

  void rejectInventoryRequest(
      String requestId, {
        required String rejectedBy,
        required String reason,
      }) {
    final cleanBy = rejectedBy.trim();
    final cleanReason = reason.trim();
    _rejectedRequestDetails[requestId] = (
    rejectedBy: cleanBy,
    reason: cleanReason,
    );
    if (_useDummyTestMode) {
      _inventory.updateProductRequestStatus(requestId, RequestStatus.rejected);
      notifyListeners();
      return;
    }
    notifyListeners();
    _postRejectionAndSync(requestId, cleanBy, cleanReason);
  }

  // ==========================================================================
  // 2. VENDOR CRUD (WITH PROPER PINCODE FIELD)
  // ==========================================================================
  void saveVendor(VendorModel vendor, {bool isEdit = false}) {
    if (isEdit) {
      final idx = _vendors.indexWhere((v) => v.id == vendor.id);
      if (idx != -1) _vendors[idx] = vendor;
    } else {
      _vendors.insert(0, vendor);
    }
    notifyListeners();
    if (!_useDummyTestMode) {
      _persistVendor(vendor);
    }
  }

  void deleteVendor(String vendorId) {
    _vendors.removeWhere((v) => v.id == vendorId);
    notifyListeners();
    if (!_useDummyTestMode) {
      _deleteVendorRemote(vendorId);
    }
  }

  // ==========================================================================
  // 3. CREATE PURCHASE ORDER (ATOMIC ON NODE.JS)
  // ==========================================================================
  ({bool success, String message}) createPurchaseOrder({
    ProductRequestModel? sourceRequest,
    ProductModel? directProduct,
    required PurchaseMode purchaseMode,
    required double popPrice,
    required double onlinePrice,
    required double finalUnitCost,
    required int quantity,
    required String companyOrStoreName,
    String productLink = '',
    required String recipientName,
    required DateTime expectedArrivalDate,
    String remarks = '',
  }) {
    if (quantity <= 0) {
      return (success: false, message: 'Quantity must be greater than 0.');
    }
    if (sourceRequest == null && directProduct == null) {
      return (success: false, message: 'Please select a product.');
    }

    final po = PurchaseOrderModel(
      id: 'PO-${DateTime.now().millisecondsSinceEpoch}',
      poNumber: generateNextPoNumber(),
      linkedRequestId: sourceRequest?.id,
      linkedRequestNo: sourceRequest?.requestNo,
      productId: sourceRequest?.productId ?? directProduct!.id,
      skuCode: sourceRequest?.skuCode ?? directProduct!.skuCode,
      productName: sourceRequest?.productName ?? directProduct!.productName,
      category: sourceRequest?.category ?? directProduct!.category,
      warehouseName:
      sourceRequest?.warehouseName ?? directProduct!.warehouseName,
      binCode: sourceRequest?.binCode ?? directProduct!.binCode,
      quantity: quantity,
      uom: sourceRequest?.uom ?? directProduct!.uom,
      purchaseMode: purchaseMode,
      popPrice: popPrice,
      onlinePrice: onlinePrice,
      finalUnitCost: finalUnitCost,
      companyOrStoreName: companyOrStoreName.trim(),
      productLink: productLink.trim(),
      recipientName: recipientName.trim(),
      expectedArrivalDate: expectedArrivalDate,
      createdAt: DateTime.now(),
      remarks: remarks.trim(),
      approvalStatus: AccountsApprovalStatus.approved,
      approvalDate: DateTime.now(),
    );

    _purchaseOrders.insert(0, po);
    if (sourceRequest != null) {
      _purchaseQueue.removeWhere((r) => r.id == sourceRequest.id);
      if (_useDummyTestMode) {
        _inventory.updateProductRequestStatus(
          sourceRequest.id,
          RequestStatus.poCreated,
        );
      }
    }
    notifyListeners();

    if (!_useDummyTestMode) {
      _postOrderAndSync(po);
    }

    return (
    success: true,
    message:
    '${po.poNumber} approved & ordered! Sent to Inventory for Delivery Done.',
    );
  }

  // ==========================================================================
  // 4. ACCOUNTS APPROVE & INVENTORY REJECT (ATOMIC NODE.JS ENDPOINTS)
  // ==========================================================================
  void approvePurchaseOrder(
      String poId, {
        DateTime? updatedArrivalDate,
      }) {
    final idx = _purchaseOrders.indexWhere((o) => o.id == poId);
    if (idx == -1) return;

    final updated = _purchaseOrders[idx].copyWith(
      approvalStatus: AccountsApprovalStatus.approved,
      approvalDate: DateTime.now(),
      expectedArrivalDate:
      updatedArrivalDate ?? _purchaseOrders[idx].expectedArrivalDate,
      rejectionReason: '',
    );
    _purchaseOrders[idx] = updated;
    notifyListeners();

    if (!_useDummyTestMode) {
      _approveOrderRemote(poId, updatedArrivalDate);
    }
  }

  void rejectOrderByInventory(
      String poId, {
        required String rejectedBy,
        required String reason,
      }) {
    final idx = _purchaseOrders.indexWhere((o) => o.id == poId);
    if (idx == -1) return;

    final po = _purchaseOrders[idx];
    _purchaseOrders[idx] = po.copyWith(
      isRejectedByInventory: true,
      inventoryRejectedBy: rejectedBy.trim(),
      inventoryRejectionReason: reason.trim(),
      inventoryRejectionDate: DateTime.now(),
    );
    if (_useDummyTestMode && po.linkedRequestId != null) {
      _inventory.updateProductRequestStatus(
        po.linkedRequestId!,
        RequestStatus.rejected,
      );
    }
    notifyListeners();

    if (!_useDummyTestMode) {
      _rejectOrderByInventoryRemote(poId, rejectedBy.trim(), reason.trim());
    }
  }

  // ==========================================================================
  // 5. RECEIVE ORDER INTO INVENTORY (SINGLE ATOMIC MYSQL TRANSACTION)
  // ==========================================================================
  Future<({bool success, String message})> receiveOrderIntoInventory(
      String poId, {
        required String receivedBy,
        ProductModel? linkedProduct,
      }) async {
    final idx = _purchaseOrders.indexWhere((o) => o.id == poId);
    if (idx == -1) {
      return (success: false, message: 'Purchase Order not found.');
    }

    final po = _purchaseOrders[idx];
    final cleanReceiver =
    receivedBy.trim().isEmpty ? po.recipientName : receivedBy.trim();

    if (!_useDummyTestMode) {
      try {
        final res = await http
            .post(
          Uri.parse(
              '$_apiBaseUrl/orders/${Uri.encodeComponent(poId)}/receive'),
          headers: _headers,
          body: jsonEncode({
            'received_by': cleanReceiver,
            if (linkedProduct != null) 'product_id': linkedProduct.id,
            if (linkedProduct != null) 'sku_code': linkedProduct.skuCode,
          }),
        )
            .timeout(const Duration(seconds: 10));

        final body = jsonDecode(res.body) as Map<String, dynamic>;
        if (res.statusCode == 200 && body['success'] == true) {
          _isBackendConnected = true;
          await Future.wait([
            syncFromBackend(),
            _inventory.syncFromBackend(),
          ]);

          // If newly registered item wasn't matched by backend (e.g. PO had NEW-ITEM),
          // add the delivered quantity via GRN so stock is exact and never 0 or doubled.
          if (linkedProduct != null) {
            ProductModel? syncedProd;
            for (final p in _inventory.products) {
              if (p.id == linkedProduct.id ||
                  p.skuCode.toLowerCase() ==
                      linkedProduct.skuCode.toLowerCase()) {
                syncedProd = p;
                break;
              }
            }
            if (syncedProd != null && syncedProd.currentStock == 0) {
              await _inventory.receiveStockGrn(
                product: syncedProd,
                qtyReceived: po.quantity,
                unitCost: po.finalUnitCost,
                supplierName: po.companyOrStoreName,
                poReferenceNo: po.poNumber,
                targetWarehouseName: syncedProd.warehouseName,
                targetBinCode: syncedProd.binCode,
                receivedBy: cleanReceiver,
                remarks:
                'Auto-GRN from Purchase Module (${po.purchaseMode == PurchaseMode.online ? 'Online' : 'POP'} | ${po.poNumber})',
              );
            }
          }

          return (
          success: true,
          message: body['message']?.toString() ??
              '${po.poNumber} received! +${po.quantity} ${po.uom} auto-added to Inventory stock.',
          );
        }
        return (
        success: false,
        message: body['message']?.toString() ?? 'Failed to receive order.',
        );
      } catch (e) {
        return (
        success: false,
        message: 'Server unreachable. Unable to receive ${po.poNumber}: $e',
        );
      }
    }

    // Standalone Dummy Test Mode fallback only
    if (po.approvalStatus != AccountsApprovalStatus.approved) {
      return (
      success: false,
      message: 'Only Accounts-approved orders can be received into stock.',
      );
    }
    if (po.isReceivedInInventory) {
      return (success: false, message: 'Already received into Inventory.');
    }

    ProductModel? matchedProduct = linkedProduct;
    if (matchedProduct == null) {
      for (final p in _inventory.products) {
        if (p.id == po.productId ||
            p.skuCode.toLowerCase() == po.skuCode.toLowerCase()) {
          matchedProduct = p;
          break;
        }
      }
    }

    if (matchedProduct != null) {
      await _inventory.receiveStockGrn(
        product: matchedProduct,
        qtyReceived: po.quantity,
        unitCost: po.finalUnitCost,
        supplierName: po.companyOrStoreName,
        poReferenceNo: po.poNumber,
        targetWarehouseName: matchedProduct.warehouseName,
        targetBinCode: matchedProduct.binCode,
        receivedBy: cleanReceiver,
        remarks:
        'Auto-GRN from Purchase Module (${po.purchaseMode == PurchaseMode.online ? 'Online' : 'POP'} | ${po.poNumber})',
      );
    }

    _purchaseOrders[idx] = po.copyWith(
      isReceivedInInventory: true,
      receivedDate: DateTime.now(),
    );
    if (po.linkedRequestId != null) {
      _inventory.updateProductRequestStatus(
        po.linkedRequestId!,
        RequestStatus.received,
      );
    }
    notifyListeners();

    return (
    success: true,
    message:
    '${po.poNumber} received! +${po.quantity} ${po.uom} auto-added to Inventory stock.',
    );
  }

  // ==========================================================================
  // PRIVATE API CALLS
  // ==========================================================================
  Future<void> _persistVendor(VendorModel v) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/vendors'),
        headers: _headers,
        body: jsonEncode({
          'id': v.id,
          'vendor_code': v.vendorCode,
          'name': v.name,
          'contact_person': v.contactPerson,
          'phone': v.phone,
          'email': v.email,
          'gstin': v.gstin,
          'address': v.address,
          'pincode': v.pincode,
          'payment_terms': 'Net 30',
          'status': v.status,
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 || res.statusCode == 201) {
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[PURCHASE_VENDOR_SAVE] Error: $e');
    }
  }

  Future<void> _deleteVendorRemote(String vendorId) async {
    try {
      await http
          .delete(
        Uri.parse('$_apiBaseUrl/vendors/${Uri.encodeComponent(vendorId)}'),
        headers: _headers,
      )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('[PURCHASE_VENDOR_DELETE] Error: $e');
    }
  }

  Future<void> _postQueueAndSync(ProductRequestModel req) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/queue'),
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
      if (res.statusCode == 200 || res.statusCode == 201) {
        await Future.wait([syncFromBackend(), _inventory.syncFromBackend()]);
      }
    } catch (e) {
      debugPrint('[PURCHASE_QUEUE_ADD] Error: $e');
    }
  }

  Future<void> _postOrderAndSync(PurchaseOrderModel o) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/orders'),
        headers: _headers,
        body: jsonEncode({
          'id': o.id,
          'po_number': o.poNumber,
          'linked_request_id': o.linkedRequestId,
          'linked_request_no': o.linkedRequestNo,
          'product_id': o.productId,
          'sku_code': o.skuCode,
          'product_name': o.productName,
          'category': o.category,
          'warehouse_name': o.warehouseName,
          'bin_code': o.binCode,
          'quantity': o.quantity,
          'uom': o.uom,
          'purchase_mode': o.purchaseMode.name,
          'pop_price': o.popPrice,
          'online_price': o.onlinePrice,
          'final_unit_cost': o.finalUnitCost,
          'company_or_store_name': o.companyOrStoreName,
          'product_link': o.productLink,
          'recipient_name': o.recipientName,
          'expected_arrival_date': o.expectedArrivalDate.toIso8601String(),
          'created_at': o.createdAt.toIso8601String(),
          'remarks': o.remarks,
          'approval_status': o.approvalStatus.name,
          'approval_date': o.approvalDate?.toIso8601String(),
          'rejection_reason': o.rejectionReason,
          'is_received_in_inventory': o.isReceivedInInventory,
          'received_date': o.receivedDate?.toIso8601String(),
          'is_rejected_by_inventory': o.isRejectedByInventory,
          'inventory_rejected_by': o.inventoryRejectedBy,
          'inventory_rejection_reason': o.inventoryRejectionReason,
          'inventory_rejection_date':
          o.inventoryRejectionDate?.toIso8601String(),
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 || res.statusCode == 201) {
        await Future.wait([syncFromBackend(), _inventory.syncFromBackend()]);
      }
    } catch (e) {
      debugPrint('[PURCHASE_ORDER_SAVE] Error: $e');
    }
  }

  Future<void> _approveOrderRemote(
      String poId,
      DateTime? updatedArrivalDate,
      ) async {
    try {
      final res = await http
          .patch(
        Uri.parse(
            '$_apiBaseUrl/orders/${Uri.encodeComponent(poId)}/approve'),
        headers: _headers,
        body: jsonEncode({
          'expected_arrival_date': updatedArrivalDate?.toIso8601String(),
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        await syncFromBackend();
      }
    } catch (e) {
      debugPrint('[PURCHASE_ORDER_APPROVE] Error: $e');
    }
  }

  Future<void> _rejectOrderByInventoryRemote(
      String poId,
      String rejectedBy,
      String reason,
      ) async {
    try {
      final res = await http
          .post(
        Uri.parse(
            '$_apiBaseUrl/orders/${Uri.encodeComponent(poId)}/inventory-reject'),
        headers: _headers,
        body: jsonEncode({
          'rejected_by': rejectedBy,
          'reason': reason,
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        await Future.wait([syncFromBackend(), _inventory.syncFromBackend()]);
      }
    } catch (e) {
      debugPrint('[PURCHASE_ORDER_INV_REJECT] Error: $e');
    }
  }

  Future<void> _postRejectionAndSync(
      String requestId,
      String rejectedBy,
      String reason,
      ) async {
    try {
      final res = await http
          .post(
        Uri.parse('$_apiBaseUrl/rejections'),
        headers: _headers,
        body: jsonEncode({
          'request_id': requestId,
          'rejected_by': rejectedBy,
          'reason': reason,
        }),
      )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 || res.statusCode == 201) {
        await Future.wait([syncFromBackend(), _inventory.syncFromBackend()]);
      }
    } catch (e) {
      debugPrint('[PURCHASE_REJECTION_SAVE] Error: $e');
    }
  }

  // ==========================================================================
  // JSON DESERIALIZATION HELPERS
  // ==========================================================================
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

  static bool _asBool(dynamic v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    final s = '${v ?? ''}'.trim().toLowerCase();
    return s == '1' || s == 'true';
  }

  static DateTime? _asDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }

  VendorModel _vendorFromJson(Map<String, dynamic> j) => VendorModel(
    id: (j['id'] ?? '').toString(),
    vendorCode: (j['vendor_code'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    contactPerson: (j['contact_person'] ?? '').toString(),
    phone: (j['phone'] ?? '').toString(),
    email: (j['email'] ?? '').toString(),
    gstin: (j['gstin'] ?? '').toString(),
    address: (j['address'] ?? '').toString(),
    pincode: (j['pincode'] ?? j['payment_terms'] ?? '').toString(),
    status: (j['status'] ?? 'Active').toString(),
  );

  ProductRequestModel _queueItemFromJson(Map<String, dynamic> j) {
    final prioStr = (j['priority'] ?? 'normal').toString();
    final statStr = (j['status'] ?? 'poCreated').toString();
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
        orElse: () => RequestStatus.poCreated,
      ),
      requestedBy: (j['requested_by'] ?? 'Staff').toString(),
      requiredByDate: _asDate(j['required_by_date']) ?? DateTime.now(),
      createdAt: _asDate(j['created_at']) ?? DateTime.now(),
      remarks: (j['remarks'] ?? '').toString(),
    );
  }

  PurchaseOrderModel _orderFromJson(Map<String, dynamic> j) {
    final modeStr = (j['purchase_mode'] ?? 'popOffline').toString();
    final statusStr = (j['approval_status'] ?? 'approved').toString();
    return PurchaseOrderModel(
      id: (j['id'] ?? '').toString(),
      poNumber: (j['po_number'] ?? '').toString(),
      linkedRequestId: j['linked_request_id']?.toString(),
      linkedRequestNo: j['linked_request_no']?.toString(),
      productId: (j['product_id'] ?? '').toString(),
      skuCode: (j['sku_code'] ?? '').toString(),
      productName: (j['product_name'] ?? '').toString(),
      category: (j['category'] ?? 'Raw Material').toString(),
      warehouseName: (j['warehouse_name'] ?? '').toString(),
      binCode: (j['bin_code'] ?? '').toString(),
      quantity: _asInt(j['quantity'], 1),
      uom: (j['uom'] ?? 'Pcs').toString(),
      purchaseMode: PurchaseMode.values.firstWhere(
            (e) => e.name.toLowerCase() == modeStr.toLowerCase(),
        orElse: () => PurchaseMode.values.first,
      ),
      popPrice: _asDouble(j['pop_price']),
      onlinePrice: _asDouble(j['online_price']),
      finalUnitCost: _asDouble(j['final_unit_cost']),
      companyOrStoreName: (j['company_or_store_name'] ?? '').toString(),
      productLink: (j['product_link'] ?? '').toString(),
      recipientName: (j['recipient_name'] ?? '').toString(),
      expectedArrivalDate:
      _asDate(j['expected_arrival_date']) ?? DateTime.now(),
      createdAt: _asDate(j['created_at']) ?? DateTime.now(),
      remarks: (j['remarks'] ?? '').toString(),
      approvalStatus: AccountsApprovalStatus.values.firstWhere(
            (e) => e.name.toLowerCase() == statusStr.toLowerCase(),
        orElse: () => AccountsApprovalStatus.approved,
      ),
      approvalDate: _asDate(j['approval_date']),
      rejectionReason: (j['rejection_reason'] ?? '').toString(),
      isReceivedInInventory: _asBool(j['is_received_in_inventory']),
      receivedDate: _asDate(j['received_date']),
      isRejectedByInventory: _asBool(j['is_rejected_by_inventory']),
      inventoryRejectedBy: (j['inventory_rejected_by'] ?? '').toString(),
      inventoryRejectionReason:
      (j['inventory_rejection_reason'] ?? '').toString(),
      inventoryRejectionDate: _asDate(j['inventory_rejection_date']),
    );
  }
}