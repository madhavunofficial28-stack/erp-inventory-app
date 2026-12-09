import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/project_models.dart';
import '../services/inventory_service.dart';
import '../services/project_service.dart';
import '../theme/inventory_theme.dart';
import '../theme/erp_confirm_popup.dart';

class ProjectManagementScreen extends StatefulWidget {
  final InventoryService service;

  const ProjectManagementScreen({super.key, required this.service});

  static void showAddProjectModal(
      BuildContext context,
      InventoryService invService,
      ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _AddProjectDialog(palette: invService.palette),
    );
  }

  @override
  State<ProjectManagementScreen> createState() =>
      _ProjectManagementScreenState();
}

class _ProjectManagementScreenState extends State<ProjectManagementScreen> {
  final ProjectService _projectService = ProjectService.instance;

  String _statusFilter = 'All'; // All | Active | On Hold | Completed
  String? _selectedProjectId; // null = Project Grid, non-null = Project Detail
  String _detailLogTab = 'All'; // All | Material Issue | Project Return
  bool _isImporting = false;

  InventoryService get _invService => widget.service;

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _projectService.addListener(_onChanged);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _projectService.removeListener(_onChanged);
    super.dispose();
  }

  Future<void> _handleImportFile() async {
    if (_isImporting) return;
    setState(() => _isImporting = true);
    try {
      final FilePickerResult? picked = await FilePicker.platform.pickFiles(
        type: kIsWeb ? FileType.custom : FileType.any,
        allowedExtensions: kIsWeb ? const ['xlsx'] : null,
        withData: true,
      );

      if (picked == null || picked.files.isEmpty) return;
      final PlatformFile file = picked.files.first;
      final Uint8List? bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Unable to read "${file.name}".');
      }

      final result = await _projectService.importProjectsFromExcelBytes(
        bytes,
        fileName: file.name,
      );

      if (!mounted) return;
      setState(() => _isImporting = false);

      await ErpConfirmPopup.show(
        context,
        title: 'Projects Imported Successfully!',
        message: result.message,
        isSuccess: true,
        details: {
          'File Name': file.name,
          'Total Projects': '${_projectService.projects.length}',
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isImporting = false);
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');

      await ErpConfirmPopup.show(
        context,
        title: 'Import Failed',
        message: cleanMsg,
        isSuccess: false,
      );
    } finally {
      if (mounted && _isImporting) {
        setState(() => _isImporting = false);
      }
    }
  }

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')} ${_months[dt.month - 1]} ${dt.year}';

  String _statusLabel(ProjectStatus status) {
    return switch (status) {
      ProjectStatus.active => 'Active',
      ProjectStatus.onHold => 'On Hold',
      ProjectStatus.completed => 'Completed',
    };
  }

  ProjectModel? _findSelectedProject() =>
      _projectService.findById(_selectedProjectId);

  Widget _buildProjectStatusBadge(ProjectStatus status, InvPalette palette) {
    return switch (status) {
      ProjectStatus.active => GlowingStatusBadge(
        label: 'Active',
        textColor: palette.emeraldPillText,
        bgColor: palette.emeraldPillBg,
      ),
      ProjectStatus.onHold => GlowingStatusBadge(
        label: 'On Hold',
        textColor: palette.amberPillText,
        bgColor: palette.amberPillBg,
      ),
      ProjectStatus.completed => const GlowingStatusBadge(
        label: 'Completed',
        textColor: ErpColors.sky,
        bgColor: ErpColors.skySoft,
      ),
    };
  }

  Widget _buildTabChip(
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

  @override
  Widget build(BuildContext context) {
    final palette = _invService.palette;
    final selectedProject = _findSelectedProject();

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 680;
        final bool isWide = constraints.maxWidth >= 960;

        if (selectedProject != null) {
          return _buildProjectDetailView(
            context,
            palette: palette,
            project: selectedProject,
            isMobile: isMobile,
            isWide: isWide,
          );
        }

        return _buildProjectsDirectoryView(
          context,
          palette: palette,
          isMobile: isMobile,
        );
      },
    );
  }

  // ==========================================================================
  // VIEW 1: ALL PROJECTS DIRECTORY
  // ==========================================================================
  Widget _buildProjectsDirectoryView(
      BuildContext context, {
        required InvPalette palette,
        required bool isMobile,
      }) {
    final q = _invService.globalSearchQuery.toLowerCase();
    final allProjects = _projectService.projects;

    final filtered = allProjects.where((p) {
      final matchesSearch = q.isEmpty ||
          p.projectCode.toLowerCase().contains(q) ||
          p.name.toLowerCase().contains(q) ||
          p.clientOrSite.toLowerCase().contains(q) ||
          p.managerName.toLowerCase().contains(q);
      if (!matchesSearch) return false;

      if (_statusFilter == 'Active') return p.status == ProjectStatus.active;
      if (_statusFilter == 'On Hold') return p.status == ProjectStatus.onHold;
      if (_statusFilter == 'Completed') {
        return p.status == ProjectStatus.completed;
      }
      return true;
    }).toList();

    final activeCount =
        allProjects.where((p) => p.status == ProjectStatus.active).length;
    final holdCount =
        allProjects.where((p) => p.status == ProjectStatus.onHold).length;
    final doneCount =
        allProjects.where((p) => p.status == ProjectStatus.completed).length;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                    _buildTabChip(
                      'All (${allProjects.length})',
                      _statusFilter == 'All',
                      palette,
                          () => setState(() => _statusFilter = 'All'),
                    ),
                    _buildTabChip(
                      'Active ($activeCount)',
                      _statusFilter == 'Active',
                      palette,
                          () => setState(() => _statusFilter = 'Active'),
                    ),
                    _buildTabChip(
                      'On Hold ($holdCount)',
                      _statusFilter == 'On Hold',
                      palette,
                          () => setState(() => _statusFilter = 'On Hold'),
                    ),
                    _buildTabChip(
                      'Completed ($doneCount)',
                      _statusFilter == 'Completed',
                      palette,
                          () => setState(() => _statusFilter = 'Completed'),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isImporting ? null : _handleImportFile,
                      icon: _isImporting
                          ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                          : const Icon(Icons.upload_file_rounded, size: 17),
                      label:
                      Text(_isImporting ? 'Importing...' : 'Import File'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: InvPalette.primaryIndigo,
                        side: const BorderSide(color: InvPalette.primaryIndigo),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () =>
                          ProjectManagementScreen.showAddProjectModal(
                            context,
                            _invService,
                          ),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Add Project'),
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

          if (filtered.isEmpty)
            BentoCard(
              palette: palette,
              padding: const EdgeInsets.all(42),
              child: Column(
                children: [
                  Icon(
                    Icons.folder_copy_outlined,
                    size: 44,
                    color: palette.textMuted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    allProjects.isEmpty
                        ? 'No Projects Created Yet'
                        : 'No projects match "$_statusFilter".',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Click "Add Project" or "Import File" to load projects and their issued materials.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            LayoutBuilder(
              builder: (context, box) {
                final int cols =
                box.maxWidth < 680 ? 1 : (box.maxWidth < 1100 ? 2 : 3);
                const double gap = 16.0;
                final double cardW = (box.maxWidth - (gap * (cols - 1))) / cols;

                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: filtered.map((project) {
                    final summary =
                    _projectService.getProjectSummary(project.id);
                    return SizedBox(
                      width: cardW,
                      child: BentoCard(
                        palette: palette,
                        topStripeColor: InvPalette.primaryIndigo,
                        padding: const EdgeInsets.all(18),
                        onTap: () => setState(() {
                          _selectedProjectId = project.id;
                          _detailLogTab = 'All';
                        }),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  project.projectCode,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: InvPalette.primaryIndigo,
                                  ),
                                ),
                                _buildProjectStatusBadge(
                                  project.status,
                                  palette,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              project.name,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${project.clientOrSite}  •  Lead: ${project.managerName}',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: _miniStatBox(
                                    palette: palette,
                                    label: 'ISSUED',
                                    value: '${summary.totalIssuedQty}',
                                    sub: InvFormatters.formatInrCompact(
                                      summary.totalIssuedValue,
                                    ),
                                    color: palette.rosePillText,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _miniStatBox(
                                    palette: palette,
                                    label: 'RETURNED',
                                    value: '${summary.totalReturnedQty}',
                                    sub: InvFormatters.formatInrCompact(
                                      summary.totalReturnedValue,
                                    ),
                                    color: palette.emeraldPillText,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _miniStatBox(
                                    palette: palette,
                                    label: 'NET USED',
                                    value: '${summary.netQty}',
                                    sub: InvFormatters.formatInrCompact(
                                      summary.netValue,
                                    ),
                                    color: InvPalette.primaryIndigo,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Start: ${_formatDate(project.startDate)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: palette.textMuted,
                                  ),
                                ),
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Open Project',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: InvPalette.primaryIndigo,
                                      ),
                                    ),
                                    SizedBox(width: 3),
                                    Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 14,
                                      color: InvPalette.primaryIndigo,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _miniStatBox({
    required InvPalette palette,
    required String label,
    required String value,
    required String sub,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: palette.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            sub,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // VIEW 2: SINGLE PROJECT DETAIL (READ-ONLY TRACKER SYNCED WITH MATERIAL ISSUE)
  // ==========================================================================
  Widget _buildProjectDetailView(
      BuildContext context, {
        required InvPalette palette,
        required ProjectModel project,
        required bool isMobile,
        required bool isWide,
      }) {
    final summary = _projectService.getProjectSummary(project.id);
    final allLogs = _projectService.getLogsForProject(project.id);
    final issueLogs = allLogs
        .where((l) => l.type == ProjectTxnType.materialIssue)
        .toList();
    final returnLogs = allLogs
        .where((l) => l.type == ProjectTxnType.projectReturn)
        .toList();

    final visibleLogs = _detailLogTab == 'Material Issue'
        ? issueLogs
        : _detailLogTab == 'Project Return'
        ? returnLogs
        : allLogs;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BentoCard(
            palette: palette,
            topStripeColor: InvPalette.primaryIndigo,
            padding: const EdgeInsets.all(18),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _selectedProjectId = null),
                      icon: const Icon(Icons.arrow_back_rounded, size: 16),
                      label: const Text('All Projects'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.textPrimary,
                        side: BorderSide(color: palette.border),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${project.projectCode} • ${project.name}',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            _buildProjectStatusBadge(project.status, palette),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Site: ${project.clientOrSite}  •  Lead: ${project.managerName}  •  Started: ${_formatDate(project.startDate)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: palette.cardElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<ProjectStatus>(
                      value: project.status,
                      dropdownColor: palette.cardBg,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: ProjectStatus.active,
                          child: Text('Status: Active'),
                        ),
                        DropdownMenuItem(
                          value: ProjectStatus.onHold,
                          child: Text('Status: On Hold'),
                        ),
                        DropdownMenuItem(
                          value: ProjectStatus.completed,
                          child: Text('Status: Completed'),
                        ),
                      ],
                      onChanged: (val) async {
                        if (val == null || val == project.status) return;
                        _projectService.updateProjectStatus(project.id, val);
                        if (!context.mounted) return;
                        await ErpConfirmPopup.show(
                          context,
                          title: 'Project Status Updated!',
                          message:
                          '${project.name} is now marked as ${_statusLabel(val)}.',
                          isSuccess: true,
                          details: {
                            'Project Code': project.projectCode,
                            'Project': project.name,
                            'New Status': _statusLabel(val),
                          },
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth < 680 ? 1 : 3;
              const gap = 14.0;
              final w = (box.maxWidth - (gap * (cols - 1))) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  SizedBox(
                    width: w,
                    child: _detailKpiCard(
                      palette: palette,
                      title: 'Total Material Issued',
                      qtyText: '${summary.totalIssuedQty} Units',
                      valueText: InvFormatters.formatInrFull(
                        summary.totalIssuedValue,
                      ),
                      color: palette.rosePillText,
                      bg: palette.rosePillBg,
                      icon: Icons.outbox_outlined,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _detailKpiCard(
                      palette: palette,
                      title: 'Total Project Return',
                      qtyText: '${summary.totalReturnedQty} Units',
                      valueText: InvFormatters.formatInrFull(
                        summary.totalReturnedValue,
                      ),
                      color: palette.emeraldPillText,
                      bg: palette.emeraldPillBg,
                      icon: Icons.assignment_return_outlined,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: _detailKpiCard(
                      palette: palette,
                      title: 'Net Consumed in Project',
                      qtyText: '${summary.netQty} Units',
                      valueText: InvFormatters.formatInrFull(summary.netValue),
                      color: InvPalette.primaryIndigo,
                      bg: InvPalette.primaryIndigoSoft,
                      icon: Icons.analytics_outlined,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),

          BentoCard(
            palette: palette,
            padding: const EdgeInsets.all(14),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildTabChip(
                      'All (${allLogs.length})',
                      _detailLogTab == 'All',
                      palette,
                          () => setState(() => _detailLogTab = 'All'),
                    ),
                    _buildTabChip(
                      'Material Issue (${issueLogs.length})',
                      _detailLogTab == 'Material Issue',
                      palette,
                          () => setState(() => _detailLogTab = 'Material Issue'),
                    ),
                    _buildTabChip(
                      'Project Return (${returnLogs.length})',
                      _detailLogTab == 'Project Return',
                      palette,
                          () => setState(() => _detailLogTab = 'Project Return'),
                    ),
                  ],
                ),
                Text(
                  'Showing ${visibleLogs.length} Record(s)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (visibleLogs.isEmpty)
            BentoCard(
              palette: palette,
              padding: const EdgeInsets.all(36),
              child: Center(
                child: Text(
                  'No "$_detailLogTab" entries yet for ${project.name}. Post from the Material Issue screen to see records here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            )
          else if (isWide)
            BentoCard(
              palette: palette,
              padding: EdgeInsets.zero,
              child: LayoutBuilder(
                builder: (context, tableConstraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: max(1020.0, tableConstraints.maxWidth),
                    ),
                    child: DataTable(
                      headingRowColor:
                      WidgetStateProperty.all(palette.cardElevated),
                      headingTextStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textSecondary,
                      ),
                      dataRowMinHeight: 58,
                      dataRowMaxHeight: 68,
                      columns: const [
                        DataColumn(label: Text('SLIP NO.')),
                        DataColumn(label: Text('TYPE')),
                        DataColumn(label: Text('PRODUCT / SKU')),
                        DataColumn(label: Text('QTY')),
                        DataColumn(label: Text('VALUE')),
                        DataColumn(label: Text('HANDLED BY')),
                        DataColumn(label: Text('DATE')),
                        DataColumn(label: Text('REMARKS')),
                      ],
                      rows: visibleLogs.map((log) {
                        final isIssue =
                            log.type == ProjectTxnType.materialIssue;
                        return DataRow(
                          cells: [
                            DataCell(Text(
                              log.txnNo,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: InvPalette.primaryIndigo,
                              ),
                            )),
                            DataCell(GlowingStatusBadge(
                              label: isIssue
                                  ? 'Material Issue'
                                  : 'Project Return',
                              textColor: isIssue
                                  ? palette.rosePillText
                                  : palette.emeraldPillText,
                              bgColor: isIssue
                                  ? palette.rosePillBg
                                  : palette.emeraldPillBg,
                            )),
                            DataCell(Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  log.productName,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  log.skuCode,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            )),
                            DataCell(Text(
                              '${isIssue ? '-' : '+'}${log.quantity} ${log.uom}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: isIssue
                                    ? palette.rosePillText
                                    : palette.emeraldPillText,
                              ),
                            )),
                            DataCell(Text(
                              InvFormatters.formatInrFull(log.totalValue),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            )),
                            DataCell(Text(log.handledBy)),
                            DataCell(Text(_formatDate(log.date))),
                            DataCell(Text(
                              log.remarks.isEmpty ? '—' : log.remarks,
                              style: TextStyle(color: palette.textSecondary),
                            )),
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
              children: visibleLogs.map((log) {
                final isIssue = log.type == ProjectTxnType.materialIssue;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: BentoCard(
                    palette: palette,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              log.txnNo,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: InvPalette.primaryIndigo,
                              ),
                            ),
                            GlowingStatusBadge(
                              label:
                              isIssue ? 'Material Issue' : 'Project Return',
                              textColor: isIssue
                                  ? palette.rosePillText
                                  : palette.emeraldPillText,
                              bgColor: isIssue
                                  ? palette.rosePillBg
                                  : palette.emeraldPillBg,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${log.skuCode} — ${log.productName}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Qty: ${isIssue ? '-' : '+'}${log.quantity} ${log.uom}  •  ${InvFormatters.formatInrFull(log.totalValue)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isIssue
                                ? palette.rosePillText
                                : palette.emeraldPillText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'By: ${log.handledBy}  •  ${_formatDate(log.date)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _detailKpiCard({
    required InvPalette palette,
    required String title,
    required String qtyText,
    required String valueText,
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
                const SizedBox(height: 3),
                Text(
                  '$qtyText  •  $valueText',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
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

// ============================================================================
// ADD PROJECT MODAL DIALOG
// ============================================================================
class _AddProjectDialog extends StatefulWidget {
  final InvPalette palette;

  const _AddProjectDialog({required this.palette});

  @override
  State<_AddProjectDialog> createState() => _AddProjectDialogState();
}

class _AddProjectDialogState extends State<_AddProjectDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _siteCtrl = TextEditingController();
  final _managerCtrl = TextEditingController();
  final _remarksCtrl = TextEditingController();
  final DateTime _startDate = DateTime.now();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _siteCtrl.dispose();
    _managerCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return AlertDialog(
      backgroundColor: palette.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: InvPalette.primaryIndigoSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.folder_copy_outlined,
                  color: InvPalette.primaryIndigo,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Add New Project',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
          IconButton(
            onPressed: _isSubmitting ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: palette.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameCtrl,
                  style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: InputDecoration(
                    labelText: 'Project Name *',
                    hintText: 'e.g. Gorwa Plant Automation',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _siteCtrl,
                  style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: InputDecoration(
                    labelText: 'Client / Site Location *',
                    hintText: 'e.g. Vadodara Unit-2',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _managerCtrl,
                  style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
                  decoration: InputDecoration(
                    labelText: 'Project Manager / Engineer *',
                    hintText: 'e.g. Rahul Patel',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _remarksCtrl,
                  style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Remarks (Optional)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: InvPalette.primaryIndigo,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          icon: _isSubmitting
              ? const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(Icons.check_rounded, size: 17),
          label: Text(_isSubmitting ? 'Creating...' : 'Create Project'),
          onPressed: _isSubmitting
              ? null
              : () async {
            if (!_formKey.currentState!.validate()) return;
            setState(() => _isSubmitting = true);

            final name = _nameCtrl.text.trim();
            final site = _siteCtrl.text.trim();
            final manager = _managerCtrl.text.trim();

            final res = ProjectService.instance.addProject(
              name: name,
              clientOrSite: site,
              managerName: manager,
              startDate: _startDate,
              remarks: _remarksCtrl.text.trim(),
            );

            if (!context.mounted) return;

            if (res.success) {
              await ErpConfirmPopup.popAndShow(
                context,
                title: 'Project Created!',
                message: res.message,
                isSuccess: true,
                details: {
                  'Project Name': name,
                  'Client / Site': site,
                  'Project Lead': manager,
                },
              );
            } else {
              setState(() => _isSubmitting = false);
              await ErpConfirmPopup.show(
                context,
                title: 'Could Not Create Project',
                message: res.message,
                isSuccess: false,
              );
            }
          },
        ),
      ],
    );
  }
}