import 'dart:math';
import 'package:flutter/material.dart';
import '../models/inventory_models.dart';
import '../services/inventory_service.dart';
import '../theme/inventory_theme.dart';
import '../theme/erp_confirm_popup.dart';

class StockRequestsScreen extends StatefulWidget {
  final InventoryService service;

  const StockRequestsScreen({super.key, required this.service});

  @override
  State<StockRequestsScreen> createState() => _StockRequestsScreenState();
}

class _StockRequestsScreenState extends State<StockRequestsScreen> {
  String _statusFilter = 'Pending'; // All | Pending | Approved | Rejected
  String _typeFilter =
      'All'; // All | Material Issue | Damage / Scrap | Project Return | Material Request

  InventoryService get _service => widget.service;

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _formatDateTime(DateTime dt) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$d ${_months[local.month - 1]} ${local.year}, $h:$m';
  }

  String _formatDateOnly(DateTime dt) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    final d = local.day.toString().padLeft(2, '0');
    return '$d ${_months[local.month - 1]} ${local.year}';
  }

  int _getLiveStock(StockRequestModel req) {
    for (final p in _service.products) {
      if (p.id == req.productId) return p.currentStock;
    }
    return 0;
  }

  Future<void> _handleApprove(StockRequestModel req) async {
    if (req.type == StockRequestType.materialRequest) {
      await _showSendToPurchaseDialog(req);
      return;
    }
    final res = await _service.approveStockRequest(req.id);
    if (!mounted) return;
    await ErpConfirmPopup.show(
      context,
      title: res.success ? 'Request Approved!' : 'Approval Failed',
      message: res.message,
      isSuccess: res.success,
      details: res.success
          ? {
        'Voucher No.': req.voucherNo,
        'Type': req.typeLabel,
        'Product': '${req.skuCode} • ${req.productName}',
        'Quantity': req.type == StockRequestType.projectReturn
            ? '+${req.goodQty} ${req.uom}${req.damagedQty > 0 ? ' (Dmg: ${req.damagedQty})' : ''}'
            : '${req.signedStockDelta} ${req.uom}',
        'Requested By': req.requestedBy,
      }
          : null,
    );
  }

  Future<void> _showSendToPurchaseDialog(StockRequestModel req) async {
    final palette = _service.palette;
    final qtyCtrl = TextEditingController(text: '${req.quantity}');
    final priceCtrl = TextEditingController(
      text: req.unitCost > 0
          ? req.unitCost.toStringAsFixed(
        req.unitCost == req.unitCost.roundToDouble() ? 0 : 2,
      )
          : '',
    );
    final noteCtrl = TextEditingController();
    RequestPriority selectedPriority = req.priority;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: ErpColors.skySoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.shopping_cart_checkout_rounded,
                  color: ErpColors.sky,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Send ${req.voucherNo} to Purchase?',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.cardElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          req.productName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Category: ${req.category}  •  By: ${req.requestedBy}',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textSecondary,
                          ),
                        ),
                        if (req.projectName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Project: ${req.projectName}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: InvPalette.primaryIndigo,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Order Qty (${req.uom})',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Est. Unit Price (₹)',
                            hintText: '0',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<RequestPriority>(
                    value: selectedPriority,
                    dropdownColor: palette.cardBg,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Purchase Priority',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: RequestPriority.normal,
                        child: Text('Normal'),
                      ),
                      DropdownMenuItem(
                        value: RequestPriority.urgent,
                        child: Text('Urgent'),
                      ),
                      DropdownMenuItem(
                        value: RequestPriority.critical,
                        child: Text('Critical'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() => selectedPriority = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: noteCtrl,
                    maxLines: 2,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Inventory Manager Note for Purchase (Optional)',
                      hintText: 'e.g. Preferred vendor or urgent spec note',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.primaryIndigo,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('Forward to Purchase'),
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final parsedQty = int.tryParse(qtyCtrl.text.trim()) ?? req.quantity;
      final finalQty = parsedQty > 0 ? parsedQty : req.quantity;
      final parsedPrice =
          double.tryParse(priceCtrl.text.trim()) ?? req.unitCost;
      final res = await _service.forwardMaterialRequestToPurchase(
        req.id,
        updatedQty: finalQty,
        updatedUnitPrice: parsedPrice,
        updatedPriority: selectedPriority,
        managerNote: noteCtrl.text.trim(),
      );
      if (mounted) {
        final String priorityLabel = switch (selectedPriority) {
          RequestPriority.critical => 'Critical',
          RequestPriority.urgent => 'Urgent',
          RequestPriority.normal => 'Normal',
        };
        await ErpConfirmPopup.show(
          context,
          title: res.success ? 'Forwarded to Purchase!' : 'Forward Failed',
          message: res.message,
          isSuccess: res.success,
          details: res.success
              ? {
            'Request No.': req.voucherNo,
            'Item': req.productName,
            'Order Qty': '$finalQty ${req.uom}',
            'Priority': priorityLabel,
            'Requested By': req.requestedBy,
          }
              : null,
        );
      }
    }

    qtyCtrl.dispose();
    priceCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _showRejectDialog(StockRequestModel req) async {
    final palette = _service.palette;
    final reasonCtrl = TextEditingController();

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: palette.rosePillBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.cancel_outlined,
                color: palette.rosePillText,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Reject ${req.voucherNo}?',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${req.typeLabel} • ${req.skuCode} — ${req.productName}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: reasonCtrl,
                autofocus: true,
                maxLines: 2,
                style: TextStyle(fontSize: 13, color: palette.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Rejection Reason (Optional)',
                  hintText: 'e.g. Incorrect quantity / Alternate item in stock',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.rosePillText,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            icon: const Icon(Icons.close_rounded, size: 17),
            label: const Text('Reject Request'),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final reasonText = reasonCtrl.text.trim();
      final res = _service.rejectStockRequest(
        req.id,
        reason: reasonText,
      );
      if (mounted) {
        await ErpConfirmPopup.show(
          context,
          title: 'Request Rejected',
          message: res.message,
          isSuccess: false,
          details: {
            'Voucher No.': req.voucherNo,
            'Type': req.typeLabel,
            'Item': req.productName,
            if (reasonText.isNotEmpty) 'Reason': reasonText,
          },
        );
      }
    }
    reasonCtrl.dispose();
  }

  Widget _buildTypeBadge(StockRequestModel req, InvPalette palette) {
    return switch (req.type) {
      StockRequestType.materialIssue => GlowingStatusBadge(
        label: 'Material Issue (-)',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      ),
      StockRequestType.damageAdjustment => GlowingStatusBadge(
        label: 'Damage / Scrap (-)',
        textColor: palette.amberPillText,
        bgColor: palette.amberPillBg,
      ),
      StockRequestType.projectReturn => GlowingStatusBadge(
        label: 'Project Return (+)',
        textColor: palette.emeraldPillText,
        bgColor: palette.emeraldPillBg,
      ),
      StockRequestType.materialRequest => const GlowingStatusBadge(
        label: 'Material Request',
        textColor: ErpColors.sky,
        bgColor: ErpColors.skySoft,
      ),
    };
  }

  Widget _buildStatusBadge(StockRequestModel req, InvPalette palette) {
    return switch (req.status) {
      StockApprovalStatus.pending => GlowingStatusBadge(
        label: 'Pending',
        textColor: palette.amberPillText,
        bgColor: palette.amberPillBg,
      ),
      StockApprovalStatus.approved =>
      req.type == StockRequestType.materialRequest
          ? const GlowingStatusBadge(
        label: 'Sent to Purchase',
        textColor: ErpColors.sky,
        bgColor: ErpColors.skySoft,
      )
          : GlowingStatusBadge(
        label: 'Approved',
        textColor: palette.emeraldPillText,
        bgColor: palette.emeraldPillBg,
      ),
      StockApprovalStatus.rejected => GlowingStatusBadge(
        label: 'Rejected',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      ),
    };
  }

  Widget _buildFilterChip(
      String label,
      bool active,
      InvPalette palette,
      VoidCallback onTap,
      ) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? InvPalette.primaryIndigo : palette.cardElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? InvPalette.primaryIndigo : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : palette.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildDeltaWidget(StockRequestModel req, InvPalette palette) {
    if (req.type == StockRequestType.materialRequest) {
      final String priorityText = switch (req.priority) {
        RequestPriority.critical => 'Critical',
        RequestPriority.urgent => 'Urgent',
        RequestPriority.normal => 'Normal',
      };
      final String subText = req.forwardedPrNo != null
          ? 'PO Ref: ${req.forwardedPrNo}'
          : (req.requiredByDate != null
          ? '$priorityText • By ${_formatDateOnly(req.requiredByDate!)}'
          : 'Priority: $priorityText');

      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Need ${req.quantity} ${req.uom}',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: ErpColors.sky,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subText,
            style: TextStyle(
              fontSize: 11,
              fontWeight: req.forwardedPrNo != null
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: req.forwardedPrNo != null
                  ? InvPalette.primaryIndigo
                  : palette.textSecondary,
            ),
          ),
        ],
      );
    }

    final int liveStock = _getLiveStock(req);
    final int delta = req.signedStockDelta;
    final bool isPositive = delta > 0;
    final bool isInsufficient = req.status == StockApprovalStatus.pending &&
        delta < 0 &&
        delta.abs() > liveStock;

    final String deltaLabel = req.type == StockRequestType.projectReturn
        ? '+${req.goodQty} ${req.uom}${req.damagedQty > 0 ? ' (Dmg: ${req.damagedQty})' : ''}'
        : '$delta ${req.uom}';

    final Color deltaColor = isInsufficient
        ? palette.rosePillText
        : (isPositive
        ? palette.emeraldPillText
        : (req.type == StockRequestType.damageAdjustment
        ? palette.amberPillText
        : palette.rosePillText));

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          deltaLabel,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: deltaColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          req.status == StockApprovalStatus.pending
              ? 'Live Stock: $liveStock ${req.uom}${isInsufficient ? ' (Low!)' : ''}'
              : 'Val: ${InvFormatters.formatInrFull(req.estimatedValue)}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: isInsufficient ? FontWeight.w700 : FontWeight.w500,
            color: isInsufficient ? palette.rosePillText : palette.textSecondary,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;
    final allRequests = _service.stockRequests;
    final query = _service.globalSearchQuery.toLowerCase();

    final int pendingCount = allRequests
        .where((r) => r.status == StockApprovalStatus.pending)
        .length;
    final int approvedCount = allRequests
        .where((r) => r.status == StockApprovalStatus.approved)
        .length;
    final int rejectedCount = allRequests
        .where((r) => r.status == StockApprovalStatus.rejected)
        .length;

    final filtered = allRequests.where((r) {
      if (_statusFilter == 'Pending' &&
          r.status != StockApprovalStatus.pending) {
        return false;
      }
      if (_statusFilter == 'Approved' &&
          r.status != StockApprovalStatus.approved) {
        return false;
      }
      if (_statusFilter == 'Rejected' &&
          r.status != StockApprovalStatus.rejected) {
        return false;
      }

      if (_typeFilter == 'Material Issue' &&
          r.type != StockRequestType.materialIssue) {
        return false;
      }
      if (_typeFilter == 'Damage / Scrap' &&
          r.type != StockRequestType.damageAdjustment) {
        return false;
      }
      if (_typeFilter == 'Project Return' &&
          r.type != StockRequestType.projectReturn) {
        return false;
      }
      if (_typeFilter == 'Material Request' &&
          r.type != StockRequestType.materialRequest) {
        return false;
      }

      if (query.isNotEmpty) {
        final match = r.voucherNo.toLowerCase().contains(query) ||
            r.skuCode.toLowerCase().contains(query) ||
            r.productName.toLowerCase().contains(query) ||
            r.category.toLowerCase().contains(query) ||
            r.requestedBy.toLowerCase().contains(query) ||
            r.partyOrDept.toLowerCase().contains(query) ||
            r.projectName.toLowerCase().contains(query) ||
            (r.forwardedPrNo?.toLowerCase().contains(query) ?? false);
        if (!match) return false;
      }
      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 680;
        final bool isWide = constraints.maxWidth >= 980;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // KPI STRIP
              LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth < 620 ? 1 : 3;
                  const gap = 14.0;
                  final w = (box.maxWidth - (gap * (cols - 1))) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      SizedBox(
                        width: w,
                        child: _kpiTile(
                          palette: palette,
                          title: 'Pending Review',
                          value: '$pendingCount Request(s)',
                          subtitle: 'Approve stock or forward to Purchase',
                          color: palette.amberPillText,
                          bg: palette.amberPillBg,
                          icon: Icons.pending_actions_rounded,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: _kpiTile(
                          palette: palette,
                          title: 'Approved / Sent to Purchase',
                          value: '$approvedCount Request(s)',
                          subtitle: 'Posted to ledger or Purchase Queue',
                          color: palette.emeraldPillText,
                          bg: palette.emeraldPillBg,
                          icon: Icons.check_circle_outline_rounded,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: _kpiTile(
                          palette: palette,
                          title: 'Rejected',
                          value: '$rejectedCount Request(s)',
                          subtitle: 'Declined with no stock impact',
                          color: palette.rosePillText,
                          bg: palette.rosePillBg,
                          icon: Icons.cancel_outlined,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              // FILTER BAR
              BentoCard(
                palette: palette,
                padding: const EdgeInsets.all(14),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildFilterChip(
                          'Pending ($pendingCount)',
                          _statusFilter == 'Pending',
                          palette,
                              () => setState(() => _statusFilter = 'Pending'),
                        ),
                        _buildFilterChip(
                          'Approved ($approvedCount)',
                          _statusFilter == 'Approved',
                          palette,
                              () => setState(() => _statusFilter = 'Approved'),
                        ),
                        _buildFilterChip(
                          'Rejected ($rejectedCount)',
                          _statusFilter == 'Rejected',
                          palette,
                              () => setState(() => _statusFilter = 'Rejected'),
                        ),
                        _buildFilterChip(
                          'All (${allRequests.length})',
                          _statusFilter == 'All',
                          palette,
                              () => setState(() => _statusFilter = 'All'),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            color: palette.cardElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: palette.border),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _typeFilter,
                              dropdownColor: palette.cardBg,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'All',
                                  child: Text('Type: All'),
                                ),
                                DropdownMenuItem(
                                  value: 'Material Issue',
                                  child: Text('Type: Material Issue (-)'),
                                ),
                                DropdownMenuItem(
                                  value: 'Damage / Scrap',
                                  child: Text('Type: Damage / Scrap (-)'),
                                ),
                                DropdownMenuItem(
                                  value: 'Project Return',
                                  child: Text('Type: Project Return (+)'),
                                ),
                                DropdownMenuItem(
                                  value: 'Material Request',
                                  child: Text('Type: Material Request (PO)'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _typeFilter = val);
                                }
                              },
                            ),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _service.navigateToTab(3),
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label: const Text('New Request'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: InvPalette.primaryIndigo,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // EMPTY STATE OR DATA LIST
              if (filtered.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(42),
                  child: Column(
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 44,
                        color: palette.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        allRequests.isEmpty
                            ? 'No Stock or Material Requests Yet'
                            : 'No requests match "$_statusFilter" filter.',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Submit a Material Issue, Adjustment, or Material Request to review it here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else if (isWide)
                BentoCard(
                  palette: palette,
                  padding: EdgeInsets.zero,
                  child: LayoutBuilder(
                    builder: (context, tableBox) => SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: max(1160.0, tableBox.maxWidth),
                        ),
                        child: DataTable(
                          headingRowColor:
                          WidgetStateProperty.all(palette.cardElevated),
                          headingTextStyle: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textSecondary,
                          ),
                          dataRowMinHeight: 64,
                          dataRowMaxHeight: 78,
                          columns: const [
                            DataColumn(label: Text('VOUCHER NO.')),
                            DataColumn(label: Text('TYPE')),
                            DataColumn(label: Text('ITEM & LOCATION')),
                            DataColumn(label: Text('QTY / IMPACT')),
                            DataColumn(label: Text('PROJECT / DEPT')),
                            DataColumn(label: Text('REQUESTED BY')),
                            DataColumn(label: Text('STATUS')),
                            DataColumn(label: Text('ACTION')),
                          ],
                          rows: filtered.map((req) {
                            final bool isMatReq =
                                req.type == StockRequestType.materialRequest;
                            return DataRow(
                              cells: [
                                DataCell(
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        req.voucherNo,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                          color: InvPalette.primaryIndigo,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _formatDateTime(req.createdAt),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: palette.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(_buildTypeBadge(req, palette)),
                                DataCell(
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        req.productName,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isMatReq
                                            ? '${req.category} • Not in Inventory'
                                            : '${req.skuCode} • ${req.warehouseName} (${req.binCode})',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(_buildDeltaWidget(req, palette)),
                                DataCell(
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        req.projectName.isNotEmpty
                                            ? req.projectName
                                            : req.partyOrDept,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                      if (req.remarks.isNotEmpty)
                                        Text(
                                          req.remarks,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: palette.textSecondary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                    ],
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    req.requestedBy,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      _buildStatusBadge(req, palette),
                                      if (req.status ==
                                          StockApprovalStatus.rejected &&
                                          req.rejectionReason.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          req.rejectionReason,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: palette.rosePillText,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                DataCell(
                                  req.status == StockApprovalStatus.pending
                                      ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ElevatedButton.icon(
                                        onPressed: () =>
                                            _handleApprove(req),
                                        icon: Icon(
                                          isMatReq
                                              ? Icons
                                              .shopping_cart_checkout_rounded
                                              : Icons.check_rounded,
                                          size: 15,
                                        ),
                                        label: Text(
                                          isMatReq
                                              ? 'Send to Purchase'
                                              : 'Approve',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: isMatReq
                                              ? InvPalette.primaryIndigo
                                              : InvPalette.emeraldText,
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          padding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 11,
                                            vertical: 8,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                            BorderRadius.circular(8),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      OutlinedButton.icon(
                                        onPressed: () =>
                                            _showRejectDialog(req),
                                        icon: Icon(
                                          Icons.close_rounded,
                                          size: 15,
                                          color: palette.rosePillText,
                                        ),
                                        label: Text(
                                          'Reject',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: palette.rosePillText,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          side: BorderSide(
                                            color: palette.rosePillText
                                                .withValues(alpha: 0.4),
                                          ),
                                          padding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                            BorderRadius.circular(8),
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                      : Text(
                                    req.actionedAt != null
                                        ? _formatDateTime(req.actionedAt!)
                                        : '—',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: palette.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                )
              else
                Column(
                  children: filtered.map((req) {
                    final bool isMatReq =
                        req.type == StockRequestType.materialRequest;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: BentoCard(
                        palette: palette,
                        padding: const EdgeInsets.all(15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  req.voucherNo,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: InvPalette.primaryIndigo,
                                  ),
                                ),
                                _buildStatusBadge(req, palette),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _buildTypeBadge(req, palette),
                                if (!isMatReq)
                                  BinLocationTag(
                                    warehouseName: req.warehouseName,
                                    binCode: req.binCode,
                                    palette: palette,
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.cardElevated,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: palette.border),
                                    ),
                                    child: Text(
                                      req.category,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: palette.textSecondary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              isMatReq
                                  ? req.productName
                                  : '${req.skuCode} — ${req.productName}',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _buildDeltaWidget(req, palette),
                            const SizedBox(height: 6),
                            Text(
                              'By: ${req.requestedBy}  •  ${req.projectName.isNotEmpty ? 'Project: ${req.projectName}' : req.partyOrDept}',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                            if (req.remarks.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                'Remarks: ${req.remarks}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.textMuted,
                                ),
                              ),
                            ],
                            if (req.status == StockApprovalStatus.rejected &&
                                req.rejectionReason.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Rejected Reason: ${req.rejectionReason}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: palette.rosePillText,
                                ),
                              ),
                            ],
                            if (req.status == StockApprovalStatus.pending) ...[
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _showRejectDialog(req),
                                      icon: Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: palette.rosePillText,
                                      ),
                                      label: Text(
                                        'Reject',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: palette.rosePillText,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(
                                          color: palette.rosePillText
                                              .withValues(alpha: 0.4),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () => _handleApprove(req),
                                      icon: Icon(
                                        isMatReq
                                            ? Icons
                                            .shopping_cart_checkout_rounded
                                            : Icons.check_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        isMatReq
                                            ? 'Send to Purchase'
                                            : 'Approve',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: isMatReq
                                            ? InvPalette.primaryIndigo
                                            : InvPalette.emeraldText,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _kpiTile({
    required InvPalette palette,
    required String title,
    required String value,
    required String subtitle,
    required Color color,
    required Color bg,
    required IconData icon,
  }) {
    return BentoCard(
      palette: palette,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(ErpRadius.md),
            ),
            child: Icon(icon, color: color, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}