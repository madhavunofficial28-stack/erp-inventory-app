enum ProjectStatus { active, onHold, completed }

enum ProjectTxnType { materialIssue, projectReturn }

class ProjectModel {
  final String id;
  final String projectCode;
  final String name;
  final String clientOrSite;
  final String managerName;
  final DateTime startDate;
  final ProjectStatus status;
  final String remarks;

  const ProjectModel({
    required this.id,
    required this.projectCode,
    required this.name,
    required this.clientOrSite,
    required this.managerName,
    required this.startDate,
    this.status = ProjectStatus.active,
    this.remarks = '',
  });

  ProjectModel copyWith({
    String? name,
    String? clientOrSite,
    String? managerName,
    DateTime? startDate,
    ProjectStatus? status,
    String? remarks,
  }) {
    return ProjectModel(
      id: id,
      projectCode: projectCode,
      name: name ?? this.name,
      clientOrSite: clientOrSite ?? this.clientOrSite,
      managerName: managerName ?? this.managerName,
      startDate: startDate ?? this.startDate,
      status: status ?? this.status,
      remarks: remarks ?? this.remarks,
    );
  }
}

class ProjectMaterialLogModel {
  final String id;
  final String txnNo;
  final String projectId;
  final ProjectTxnType type;
  final String productId;
  final String skuCode;
  final String productName;
  final String uom;
  final int quantity;
  final double unitCost;
  final String handledBy;
  final DateTime date;
  final String remarks;

  const ProjectMaterialLogModel({
    required this.id,
    required this.txnNo,
    required this.projectId,
    required this.type,
    required this.productId,
    required this.skuCode,
    required this.productName,
    required this.uom,
    required this.quantity,
    required this.unitCost,
    required this.handledBy,
    required this.date,
    this.remarks = '',
  });

  double get totalValue => quantity * unitCost;
}

class ProjectMaterialSummary {
  final int totalIssuedQty;
  final double totalIssuedValue;
  final int totalReturnedQty;
  final double totalReturnedValue;

  const ProjectMaterialSummary({
    required this.totalIssuedQty,
    required this.totalIssuedValue,
    required this.totalReturnedQty,
    required this.totalReturnedValue,
  });

  int get netQty => (totalIssuedQty - totalReturnedQty).clamp(0, 999999999);
  double get netValue =>
      (totalIssuedValue - totalReturnedValue).clamp(0.0, double.infinity);
}