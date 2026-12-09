enum PurchaseMode { popOffline, online }

enum AccountsApprovalStatus { pending, approved, rejected }

enum PurchaseOrderStage {
  awaitingApproval,
  approvedOrdered,
  receivedInInventory,
  rejected,
}
class VendorModel {
  final String id;
  final String vendorCode;
  final String name;
  final String contactPerson;
  final String phone;
  final String email;
  final String gstin;
  final String address;
  final String pincode; // e.g. 390016
  final String status;

  const VendorModel({
    required this.id,
    required this.vendorCode,
    required this.name,
    required this.contactPerson,
    required this.phone,
    this.email = '',
    this.gstin = '',
    this.address = '',
    this.pincode = '',
    this.status = 'Active',
  });

  VendorModel copyWith({
    String? name,
    String? contactPerson,
    String? phone,
    String? email,
    String? gstin,
    String? address,
    String? pincode,
    String? status,
  }) {
    return VendorModel(
      id: id,
      vendorCode: vendorCode,
      name: name ?? this.name,
      contactPerson: contactPerson ?? this.contactPerson,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      gstin: gstin ?? this.gstin,
      address: address ?? this.address,
      pincode: pincode ?? this.pincode,
      status: status ?? this.status,
    );
  }
}

class PurchaseOrderModel {
  final String id;
  final String poNumber;
  final String? linkedRequestId;
  final String? linkedRequestNo;

  // Product info (linked with Inventory Product Master)
  final String productId;
  final String skuCode;
  final String productName;
  final String category;
  final String warehouseName;
  final String binCode;
  final int quantity;
  final String uom;

  // Purchase Screen fields
  final PurchaseMode purchaseMode; // POP / Offline vs Online
  final double popPrice;
  final double onlinePrice;
  final double finalUnitCost;
  final String companyOrStoreName;
  final String productLink; // URL for online purchase
  final String recipientName;
  final DateTime expectedArrivalDate;
  final DateTime createdAt;
  final String remarks;

  // Accounts & Inventory Action fields
  final AccountsApprovalStatus approvalStatus;
  final DateTime? approvalDate;
  final String rejectionReason;
  final bool isReceivedInInventory;
  final DateTime? receivedDate;

  // Inventory-side rejection tracking
  final bool isRejectedByInventory;
  final String inventoryRejectedBy;
  final String inventoryRejectionReason;
  final DateTime? inventoryRejectionDate;

  const PurchaseOrderModel({
    required this.id,
    required this.poNumber,
    this.linkedRequestId,
    this.linkedRequestNo,
    required this.productId,
    required this.skuCode,
    required this.productName,
    required this.category,
    required this.warehouseName,
    required this.binCode,
    required this.quantity,
    required this.uom,
    required this.purchaseMode,
    required this.popPrice,
    required this.onlinePrice,
    required this.finalUnitCost,
    required this.companyOrStoreName,
    this.productLink = '',
    required this.recipientName,
    required this.expectedArrivalDate,
    required this.createdAt,
    this.remarks = '',
    this.approvalStatus = AccountsApprovalStatus.pending,
    this.approvalDate,
    this.rejectionReason = '',
    this.isReceivedInInventory = false,
    this.receivedDate,
    this.isRejectedByInventory = false,
    this.inventoryRejectedBy = '',
    this.inventoryRejectionReason = '',
    this.inventoryRejectionDate,
  });

  double get totalPrice => quantity * finalUnitCost;

  PurchaseOrderStage get stage {
    if (isReceivedInInventory) return PurchaseOrderStage.receivedInInventory;
    if (isRejectedByInventory ||
        approvalStatus == AccountsApprovalStatus.rejected) {
      return PurchaseOrderStage.rejected;
    }
    if (approvalStatus == AccountsApprovalStatus.approved) {
      return PurchaseOrderStage.approvedOrdered;
    }
    return PurchaseOrderStage.awaitingApproval;
  }

  PurchaseOrderModel copyWith({
    AccountsApprovalStatus? approvalStatus,
    DateTime? approvalDate,
    DateTime? expectedArrivalDate,
    String? rejectionReason,
    bool? isReceivedInInventory,
    DateTime? receivedDate,
    String? remarks,
    bool? isRejectedByInventory,
    String? inventoryRejectedBy,
    String? inventoryRejectionReason,
    DateTime? inventoryRejectionDate,
  }) {
    return PurchaseOrderModel(
      id: id,
      poNumber: poNumber,
      linkedRequestId: linkedRequestId,
      linkedRequestNo: linkedRequestNo,
      productId: productId,
      skuCode: skuCode,
      productName: productName,
      category: category,
      warehouseName: warehouseName,
      binCode: binCode,
      quantity: quantity,
      uom: uom,
      purchaseMode: purchaseMode,
      popPrice: popPrice,
      onlinePrice: onlinePrice,
      finalUnitCost: finalUnitCost,
      companyOrStoreName: companyOrStoreName,
      productLink: productLink,
      recipientName: recipientName,
      expectedArrivalDate: expectedArrivalDate ?? this.expectedArrivalDate,
      createdAt: createdAt,
      remarks: remarks ?? this.remarks,
      approvalStatus: approvalStatus ?? this.approvalStatus,
      approvalDate: approvalDate ?? this.approvalDate,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      isReceivedInInventory:
      isReceivedInInventory ?? this.isReceivedInInventory,
      receivedDate: receivedDate ?? this.receivedDate,
      isRejectedByInventory:
      isRejectedByInventory ?? this.isRejectedByInventory,
      inventoryRejectedBy: inventoryRejectedBy ?? this.inventoryRejectedBy,
      inventoryRejectionReason:
      inventoryRejectionReason ?? this.inventoryRejectionReason,
      inventoryRejectionDate:
      inventoryRejectionDate ?? this.inventoryRejectionDate,
    );
  }
}

class PurchaseDashboardSummary {
  final double totalApprovedSpend;
  final double pendingApprovalValue;
  final int pendingRequisitions;
  final int pendingAccountsAction;
  final int approvedInTransit;
  final int completedGrnCount;
  final int activeVendors;

  const PurchaseDashboardSummary({
    required this.totalApprovedSpend,
    required this.pendingApprovalValue,
    required this.pendingRequisitions,
    required this.pendingAccountsAction,
    required this.approvedInTransit,
    required this.completedGrnCount,
    required this.activeVendors,
  });
}