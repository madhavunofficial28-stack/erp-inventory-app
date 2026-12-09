enum StockHealth { inStock, lowStock, outOfStock }

enum TxnType { inwardGrn, materialIssue, adjustment, transfer }

enum RequestPriority { normal, urgent, critical }

enum RequestStatus { pending, poCreated, received, rejected }
enum StockRequestType {
  materialIssue,
  damageAdjustment,
  projectReturn,
  materialRequest,
}

enum StockApprovalStatus { pending, approved, rejected }

class StockRequestModel {
  final String id;
  final String voucherNo;
  final StockRequestType type;
  final String productId;
  final String skuCode;
  final String productName;
  final String category;
  final String uom;
  final String warehouseId;
  final String warehouseName;
  final String binCode;
  final int quantity; // Material Issue (-), Damage (-), or Material Request Qty
  final int goodQty; // Project Return (+)
  final int damagedQty; // Project Return (logged damaged count)
  final double unitCost;
  final RequestPriority priority;
  final DateTime? requiredByDate;
  final String partyOrDept;
  final String requestedBy;
  final String? projectId;
  final String projectName;
  final String remarks;
  final StockApprovalStatus status;
  final String rejectionReason;
  final String? forwardedPrNo; // Filled once sent to Purchase Module
  final DateTime createdAt;
  final DateTime? actionedAt;

  const StockRequestModel({
    required this.id,
    required this.voucherNo,
    required this.type,
    required this.productId,
    required this.skuCode,
    required this.productName,
    this.category = 'Raw Material',
    required this.uom,
    required this.warehouseId,
    required this.warehouseName,
    required this.binCode,
    this.quantity = 0,
    this.goodQty = 0,
    this.damagedQty = 0,
    required this.unitCost,
    this.priority = RequestPriority.normal,
    this.requiredByDate,
    this.partyOrDept = '',
    required this.requestedBy,
    this.projectId,
    this.projectName = '',
    this.remarks = '',
    this.status = StockApprovalStatus.pending,
    this.rejectionReason = '',
    this.forwardedPrNo,
    required this.createdAt,
    this.actionedAt,
  });

  /// Net stock change once approved (- for Issue/Damage, + for Project Return, 0 for Purchase Request)
  int get signedStockDelta => switch (type) {
    StockRequestType.materialIssue => -quantity,
    StockRequestType.damageAdjustment => -quantity,
    StockRequestType.projectReturn => goodQty,
    StockRequestType.materialRequest => 0,
  };

  String get typeLabel => switch (type) {
    StockRequestType.materialIssue => 'Material Issue',
    StockRequestType.damageAdjustment => 'Damage / Scrap',
    StockRequestType.projectReturn => 'Project Return',
    StockRequestType.materialRequest => 'Material Request',
  };

  double get estimatedValue {
    final int qty = type == StockRequestType.projectReturn ? goodQty : quantity;
    return qty * unitCost;
  }

  StockRequestModel copyWith({
    int? quantity,
    double? unitCost,
    RequestPriority? priority,
    String? remarks,
    StockApprovalStatus? status,
    String? rejectionReason,
    String? forwardedPrNo,
    DateTime? actionedAt,
  }) {
    return StockRequestModel(
      id: id,
      voucherNo: voucherNo,
      type: type,
      productId: productId,
      skuCode: skuCode,
      productName: productName,
      category: category,
      uom: uom,
      warehouseId: warehouseId,
      warehouseName: warehouseName,
      binCode: binCode,
      quantity: quantity ?? this.quantity,
      goodQty: goodQty,
      damagedQty: damagedQty,
      unitCost: unitCost ?? this.unitCost,
      priority: priority ?? this.priority,
      requiredByDate: requiredByDate,
      partyOrDept: partyOrDept,
      requestedBy: requestedBy,
      projectId: projectId,
      projectName: projectName,
      remarks: remarks ?? this.remarks,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      forwardedPrNo: forwardedPrNo ?? this.forwardedPrNo,
      createdAt: createdAt,
      actionedAt: actionedAt ?? this.actionedAt,
    );
  }
}

class BinLocationModel {
  final String id;
  final String warehouseId;
  final String zoneCode;
  final String rackCode;
  final String binCode;
  final int capacityUnits;

  const BinLocationModel({
    required this.id,
    required this.warehouseId,
    required this.zoneCode,
    required this.rackCode,
    required this.binCode,
    required this.capacityUnits,
  });

  String get fullBinCode => '$zoneCode-$rackCode-$binCode';

  factory BinLocationModel.fromJson(Map<String, dynamic> json) {
    return BinLocationModel(
      id: json['id']?.toString() ?? '',
      warehouseId: json['warehouse_id']?.toString() ?? '',
      zoneCode: json['zone_code']?.toString() ?? 'Z1',
      rackCode: json['rack_code']?.toString() ?? 'R01',
      binCode: json['bin_code']?.toString() ?? 'B01',
      capacityUnits:
      int.tryParse(json['capacity_units']?.toString() ?? '500') ?? 500,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'warehouse_id': warehouseId,
    'zone_code': zoneCode,
    'rack_code': rackCode,
    'bin_code': binCode,
    'capacity_units': capacityUnits,
  };
}

class WarehouseModel {
  final String id;
  final String warehouseCode;
  final String name;
  final String type;
  final String managerName;
  final int maxCapacity;
  final String status;
  final List<BinLocationModel> bins;

  const WarehouseModel({
    required this.id,
    required this.warehouseCode,
    required this.name,
    required this.type,
    required this.managerName,
    required this.maxCapacity,
    this.status = 'Active',
    required this.bins,
  });

  factory WarehouseModel.fromJson(Map<String, dynamic> json) {
    final rawBins = (json['bins'] as List<dynamic>?) ?? [];
    return WarehouseModel(
      id: json['id']?.toString() ?? '',
      warehouseCode: json['warehouse_code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      type: json['type']?.toString() ?? 'General Store',
      managerName: json['manager_name']?.toString() ?? '',
      maxCapacity:
      int.tryParse(json['max_capacity']?.toString() ?? '2000') ?? 2000,
      status: json['status']?.toString() ?? 'Active',
      bins: rawBins
          .map((b) => BinLocationModel.fromJson(b as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'warehouse_code': warehouseCode,
    'name': name,
    'type': type,
    'manager_name': managerName,
    'max_capacity': maxCapacity,
    'status': status,
    'bins': bins.map((b) => b.toJson()).toList(),
  };
}

class ProductModel {
  final String id;
  String skuCode;
  String productName;
  String category; // Raw Material, Finished Goods, Spare Parts, Packaging
  String subCategory; // e.g. Resistor, Capacitor, Metals & Coils
  String uom; // Pcs, Kg, Box, Ltr, Mtr
  String warehouseId;
  String warehouseName;
  String binId;
  String binCode;
  double purchasePrice;
  double sellingPrice;
  int minReorderLevel;
  int currentStock;
  final DateTime? expiryDate;
  DateTime updatedAt;

  ProductModel({
    required this.id,
    required this.skuCode,
    required this.productName,
    required this.category,
    this.subCategory = 'General',
    required this.uom,
    required this.warehouseId,
    required this.warehouseName,
    required this.binId,
    required this.binCode,
    required this.purchasePrice,
    required this.sellingPrice,
    required this.minReorderLevel,
    required this.currentStock,
    this.expiryDate,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  StockHealth get health {
    if (currentStock <= 0) return StockHealth.outOfStock;
    if (currentStock <= minReorderLevel) return StockHealth.lowStock;
    return StockHealth.inStock;
  }

  double get totalValuation => currentStock * purchasePrice;

  double get unitMargin => sellingPrice - purchasePrice;

  double get marginPercent => purchasePrice > 0
      ? ((sellingPrice - purchasePrice) / purchasePrice) * 100
      : 0.0;

  ProductModel copyWith({
    String? id,
    String? skuCode,
    String? productName,
    String? category,
    String? subCategory,
    String? uom,
    String? warehouseId,
    String? warehouseName,
    String? binId,
    String? binCode,
    double? purchasePrice,
    double? sellingPrice,
    int? minReorderLevel,
    int? currentStock,
    DateTime? expiryDate,
    bool clearExpiryDate = false,
    DateTime? updatedAt,
  }) {
    return ProductModel(
      id: id ?? this.id,
      skuCode: skuCode ?? this.skuCode,
      productName: productName ?? this.productName,
      category: category ?? this.category,
      subCategory: subCategory ?? this.subCategory,
      uom: uom ?? this.uom,
      warehouseId: warehouseId ?? this.warehouseId,
      warehouseName: warehouseName ?? this.warehouseName,
      binId: binId ?? this.binId,
      binCode: binCode ?? this.binCode,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      minReorderLevel: minReorderLevel ?? this.minReorderLevel,
      currentStock: currentStock ?? this.currentStock,
      expiryDate: clearExpiryDate ? null : (expiryDate ?? this.expiryDate),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id']?.toString() ?? '',
      skuCode: json['sku_code']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      category: json['category']?.toString() ?? 'Raw Material',
      subCategory: json['sub_category']?.toString() ?? 'General',
      uom: json['uom']?.toString() ?? 'Pcs',
      warehouseId: json['warehouse_id']?.toString() ?? '',
      warehouseName: json['warehouse_name']?.toString() ?? '',
      binId: json['bin_id']?.toString() ?? '',
      binCode: json['bin_code']?.toString() ?? '',
      purchasePrice:
      double.tryParse(json['purchase_price']?.toString() ?? '0') ?? 0.0,
      sellingPrice:
      double.tryParse(json['selling_price']?.toString() ?? '0') ?? 0.0,
      minReorderLevel:
      int.tryParse(json['min_reorder_level']?.toString() ?? '10') ?? 10,
      currentStock:
      int.tryParse(json['current_stock']?.toString() ?? '0') ?? 0,
      expiryDate: json['expiry_date'] != null &&
          json['expiry_date'].toString().isNotEmpty
          ? DateTime.tryParse(json['expiry_date'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sku_code': skuCode,
    'product_name': productName,
    'category': category,
    'sub_category': subCategory,
    'uom': uom,
    'warehouse_id': warehouseId,
    'warehouse_name': warehouseName,
    'bin_id': binId,
    'bin_code': binCode,
    'purchase_price': purchasePrice,
    'selling_price': sellingPrice,
    'min_reorder_level': minReorderLevel,
    'current_stock': currentStock,
    'expiry_date': expiryDate?.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };
}

class StockTransactionModel {
  final String id;
  final String txnCode;
  final DateTime timestamp;
  final String productId;
  final String skuCode;
  final String productName;
  final String uom;
  final String warehouseId;
  final String warehouseName;
  final String binCode;
  final TxnType type;
  final int quantityChanged; // Positive for GRN, Negative for Issue
  final int runningBalance;
  final double unitCost;
  final String referenceDocNo;
  final String supplierOrDept;
  final String requestedBy;
  final String remarks;

  const StockTransactionModel({
    required this.id,
    required this.txnCode,
    required this.timestamp,
    required this.productId,
    required this.skuCode,
    required this.productName,
    required this.uom,
    required this.warehouseId,
    required this.warehouseName,
    required this.binCode,
    required this.type,
    required this.quantityChanged,
    required this.runningBalance,
    required this.unitCost,
    required this.referenceDocNo,
    required this.supplierOrDept,
    required this.requestedBy,
    this.remarks = '',
  });

  factory StockTransactionModel.fromJson(Map<String, dynamic> json) {
    final rawType = json['txn_type']?.toString().toUpperCase() ?? 'INWARD_GRN';
    TxnType parsedType = TxnType.inwardGrn;
    if (rawType.contains('ISSUE') || rawType.contains('OUT')) {
      parsedType = TxnType.materialIssue;
    } else if (rawType.contains('ADJUST')) {
      parsedType = TxnType.adjustment;
    } else if (rawType.contains('TRANSFER')) {
      parsedType = TxnType.transfer;
    }

    return StockTransactionModel(
      id: json['id']?.toString() ?? '',
      txnCode: json['txn_code']?.toString() ?? '',
      timestamp: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      productId: json['product_id']?.toString() ?? '',
      skuCode: json['sku_code']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      uom: json['uom']?.toString() ?? 'Pcs',
      warehouseId: json['warehouse_id']?.toString() ?? '',
      warehouseName: json['warehouse_name']?.toString() ?? '',
      binCode: json['bin_code']?.toString() ?? '',
      type: parsedType,
      quantityChanged:
      int.tryParse(json['quantity_changed']?.toString() ?? '0') ?? 0,
      runningBalance:
      int.tryParse(json['running_balance']?.toString() ?? '0') ?? 0,
      unitCost: double.tryParse(json['unit_cost']?.toString() ?? '0') ?? 0.0,
      referenceDocNo: json['reference_doc_no']?.toString() ?? '',
      supplierOrDept: json['supplier_or_department']?.toString() ?? '',
      requestedBy: json['requested_by']?.toString() ?? '',
      remarks: json['remarks']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'txn_code': txnCode,
    'created_at': timestamp.toIso8601String(),
    'product_id': productId,
    'sku_code': skuCode,
    'product_name': productName,
    'uom': uom,
    'warehouse_id': warehouseId,
    'warehouse_name': warehouseName,
    'bin_code': binCode,
    'txn_type': type == TxnType.inwardGrn
        ? 'INWARD_GRN'
        : type == TxnType.materialIssue
        ? 'MATERIAL_ISSUE'
        : type == TxnType.transfer
        ? 'TRANSFER'
        : 'ADJUSTMENT',
    'quantity_changed': quantityChanged,
    'running_balance': runningBalance,
    'unit_cost': unitCost,
    'reference_doc_no': referenceDocNo,
    'supplier_or_department': supplierOrDept,
    'requested_by': requestedBy,
    'remarks': remarks,
  };
}

class MonthlyMovementMetric {
  final String month;
  final int inwardUnits;
  final int outwardUnits;
  final double inwardValuation;
  final double outwardValuation;

  const MonthlyMovementMetric({
    required this.month,
    required this.inwardUnits,
    required this.outwardUnits,
    required this.inwardValuation,
    required this.outwardValuation,
  });
}

class CategoryValuationMetric {
  final String category;
  final int skuCount;
  final int totalUnits;
  final double totalValue;
  final double percentage;

  const CategoryValuationMetric({
    required this.category,
    required this.skuCount,
    required this.totalUnits,
    required this.totalValue,
    required this.percentage,
  });
}

class MisDashboardSummary {
  final double totalValuation;
  final int totalSkus;
  final int healthySkus;
  final int lowStockCount;
  final int outOfStockCount;
  final int todayInwardCount;
  final int todayOutwardCount;
  final List<MonthlyMovementMetric> monthlyTrends;
  final List<CategoryValuationMetric> categoryBreakdown;

  const MisDashboardSummary({
    required this.totalValuation,
    required this.totalSkus,
    required this.healthySkus,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.todayInwardCount,
    required this.todayOutwardCount,
    required this.monthlyTrends,
    required this.categoryBreakdown,
  });
}

class CategoryModel {
  final String id;
  final String categoryCode;
  final String name;
  final String description;
  final String status;

  const CategoryModel({
    required this.id,
    required this.categoryCode,
    required this.name,
    required this.description,
    this.status = 'Active',
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id']?.toString() ?? '',
      categoryCode: json['category_code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      status: json['status']?.toString() ?? 'Active',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'category_code': categoryCode,
    'name': name,
    'description': description,
    'status': status,
  };
}

class ProductRequestModel {
  final String id;
  final String requestNo;
  final String productId;
  final String skuCode;
  final String productName;
  final String category;
  final String warehouseId;
  final String warehouseName;
  final String binCode;
  final int requestedQty;
  final String uom;
  final double estimatedUnitPrice;
  final RequestPriority priority;
  final RequestStatus status;
  final String requestedBy;
  final DateTime requiredByDate;
  final DateTime createdAt;
  final String remarks;

  const ProductRequestModel({
    required this.id,
    required this.requestNo,
    required this.productId,
    required this.skuCode,
    required this.productName,
    required this.category,
    required this.warehouseId,
    required this.warehouseName,
    required this.binCode,
    required this.requestedQty,
    required this.uom,
    required this.estimatedUnitPrice,
    this.priority = RequestPriority.normal,
    this.status = RequestStatus.pending,
    required this.requestedBy,
    required this.requiredByDate,
    required this.createdAt,
    this.remarks = '',
  });

  double get estimatedTotal => requestedQty * estimatedUnitPrice;

  ProductRequestModel copyWith({
    RequestStatus? status,
    String? remarks,
  }) {
    return ProductRequestModel(
      id: id,
      requestNo: requestNo,
      productId: productId,
      skuCode: skuCode,
      productName: productName,
      category: category,
      warehouseId: warehouseId,
      warehouseName: warehouseName,
      binCode: binCode,
      requestedQty: requestedQty,
      uom: uom,
      estimatedUnitPrice: estimatedUnitPrice,
      priority: priority,
      status: status ?? this.status,
      requestedBy: requestedBy,
      requiredByDate: requiredByDate,
      createdAt: createdAt,
      remarks: remarks ?? this.remarks,
    );
  }

  factory ProductRequestModel.fromJson(Map<String, dynamic> json) {
    final rawPriority = json['priority']?.toString().toLowerCase() ?? 'normal';
    final priority = rawPriority == 'critical'
        ? RequestPriority.critical
        : rawPriority == 'urgent'
        ? RequestPriority.urgent
        : RequestPriority.normal;

    final rawStatus = json['status']?.toString().toLowerCase() ?? 'pending';
    final status = rawStatus == 'pocreated' || rawStatus == 'po_created'
        ? RequestStatus.poCreated
        : rawStatus == 'received'
        ? RequestStatus.received
        : rawStatus == 'rejected'
        ? RequestStatus.rejected
        : RequestStatus.pending;

    return ProductRequestModel(
      id: json['id']?.toString() ?? '',
      requestNo: json['request_no']?.toString() ?? '',
      productId: json['product_id']?.toString() ?? '',
      skuCode: json['sku_code']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      warehouseId: json['warehouse_id']?.toString() ?? '',
      warehouseName: json['warehouse_name']?.toString() ?? '',
      binCode: json['bin_code']?.toString() ?? '',
      requestedQty:
      int.tryParse(json['requested_qty']?.toString() ?? '0') ?? 0,
      uom: json['uom']?.toString() ?? 'Pcs',
      estimatedUnitPrice:
      double.tryParse(json['estimated_unit_price']?.toString() ?? '0') ??
          0.0,
      priority: priority,
      status: status,
      requestedBy: json['requested_by']?.toString() ?? '',
      requiredByDate: json['required_by_date'] != null
          ? DateTime.tryParse(json['required_by_date'].toString()) ??
          DateTime.now().add(const Duration(days: 7))
          : DateTime.now().add(const Duration(days: 7)),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      remarks: json['remarks']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'request_no': requestNo,
    'product_id': productId,
    'sku_code': skuCode,
    'product_name': productName,
    'category': category,
    'warehouse_id': warehouseId,
    'warehouse_name': warehouseName,
    'bin_code': binCode,
    'requested_qty': requestedQty,
    'uom': uom,
    'estimated_unit_price': estimatedUnitPrice,
    'priority': priority.name,
    'status': status.name,
    'requested_by': requestedBy,
    'required_by_date': requiredByDate.toIso8601String(),
    'created_at': createdAt.toIso8601String(),
    'remarks': remarks,
  };
}