import 'package:flutter/material.dart';
import 'features/06_inventory_module/screens/inventory_hub_screen.dart';
import 'features/06_inventory_module/theme/erp_theme.dart';
import 'features/07_purchase_module/screens/purchase_hub_screen.dart';

void main() {
  runApp(const ErpCombinedApp());
}

class ErpCombinedApp extends StatelessWidget {
  const ErpCombinedApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ERP Inventory & Purchase',
      debugShowCheckedModeBanner: false,
      theme: ErpTheme.light(),
      home: const _ErpModuleSwitcherShell(),
    );
  }
}

class _ErpModuleSwitcherShell extends StatefulWidget {
  const _ErpModuleSwitcherShell();

  @override
  State<_ErpModuleSwitcherShell> createState() =>
      _ErpModuleSwitcherShellState();
}

class _ErpModuleSwitcherShellState extends State<_ErpModuleSwitcherShell> {
  int _selectedModule = 0; // 0 = Inventory, 1 = Purchase

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // Top ERP Module Switcher Bar (ErpColors.sidebar Theme)
          Container(
            decoration: const BoxDecoration(
              color: ErpColors.sidebar,
              border: Border(
                bottom: BorderSide(color: Color(0xFF1E3A2B)),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 48,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final bool isCompact = constraints.maxWidth < 520;
                    return Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 10 : 16,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.hub_rounded,
                            color: ErpColors.mint,
                            size: 20,
                          ),
                          SizedBox(width: isCompact ? 6 : 8),
                          Text(
                            isCompact ? 'ERP' : 'ERP Suite',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(width: isCompact ? 10 : 24),
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _buildTabButton(
                                    label: isCompact
                                        ? 'Inventory'
                                        : 'Inventory Module',
                                    icon: Icons.inventory_2_outlined,
                                    active: _selectedModule == 0,
                                    compact: isCompact,
                                    onTap: () =>
                                        setState(() => _selectedModule = 0),
                                  ),
                                  SizedBox(width: isCompact ? 6 : 8),
                                  _buildTabButton(
                                    label: isCompact
                                        ? 'Purchase'
                                        : 'Purchase Module',
                                    icon: Icons.shopping_bag_outlined,
                                    active: _selectedModule == 1,
                                    compact: isCompact,
                                    onTap: () =>
                                        setState(() => _selectedModule = 1),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          // Keep both modules alive & synced in the same app instance
          Expanded(
            child: IndexedStack(
              index: _selectedModule,
              children: const [
                InventoryHubScreen(),
                PurchaseHubScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required String label,
    required IconData icon,
    required bool active,
    required bool compact,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(ErpRadius.sm),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: active ? ErpColors.teal : Colors.transparent,
          borderRadius: BorderRadius.circular(ErpRadius.sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? Colors.white : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : Colors.white70,
                fontSize: compact ? 12 : 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}