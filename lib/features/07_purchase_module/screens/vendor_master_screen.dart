import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../06_inventory_module/theme/erp_confirm_popup.dart';
import '../models/purchase_models.dart';
import '../services/purchase_service.dart';
import '../theme/purchase_theme.dart';

class VendorMasterScreen extends StatefulWidget {
  final PurchaseService service;

  const VendorMasterScreen({super.key, required this.service});

  static void showVendorFormModal(
      BuildContext context,
      PurchaseService service, {
        VendorModel? existingVendor,
      }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _VendorFormDialog(
        service: service,
        existingVendor: existingVendor,
      ),
    );
  }

  @override
  State<VendorMasterScreen> createState() => _VendorMasterScreenState();
}

class _VendorMasterScreenState extends State<VendorMasterScreen> {
  static final _pincodeRegex = RegExp(r'^\d{6}$');

  PurchaseService get _service => widget.service;

  List<VendorModel> _getFilteredVendors() {
    final q = _service.globalSearchQuery.toLowerCase();
    if (q.isEmpty) return _service.vendors;
    return _service.vendors.where((v) {
      return v.name.toLowerCase().contains(q) ||
          v.vendorCode.toLowerCase().contains(q) ||
          v.contactPerson.toLowerCase().contains(q) ||
          v.phone.toLowerCase().contains(q) ||
          v.gstin.toLowerCase().contains(q) ||
          v.pincode.toLowerCase().contains(q);
    }).toList();
  }

  void _confirmDelete(BuildContext context, InvPalette palette, VendorModel v) {
    bool isDeleting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: palette.rosePillText.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: palette.rosePillText,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Delete Vendor?',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
          content: Text(
            'Remove "${v.name}" (${v.vendorCode}) from Vendor Master?',
            style: TextStyle(fontSize: 13, color: palette.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: isDeleting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.roseText,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              icon: isDeleting
                  ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.delete_forever_rounded, size: 17),
              label: Text(isDeleting ? 'Deleting...' : 'Delete'),
              onPressed: isDeleting
                  ? null
                  : () async {
                setDialogState(() => isDeleting = true);
                _service.deleteVendor(v.id);
                if (!ctx.mounted) return;
                await ErpConfirmPopup.popAndShow(
                  ctx,
                  title: 'Vendor Deleted!',
                  message:
                  '"${v.name}" has been removed from Vendor Master.',
                  isSuccess: true,
                  details: {
                    'Vendor Code': v.vendorCode,
                    'Supplier': v.name,
                    'Contact': v.contactPerson,
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;
    final vendors = _getFilteredVendors();

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 620;
        int cols = 3;
        if (constraints.maxWidth < 680) {
          cols = 1;
        } else if (constraints.maxWidth < 1100) {
          cols = 2;
        }

        const double gap = 16.0;
        final double pad = isMobile ? 16.0 : 24.0;
        final double cardW =
            (constraints.maxWidth - (pad * 2) - (gap * (cols - 1))) / cols;

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BentoCard(
                palette: palette,
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: InvPalette.primaryIndigoSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.storefront_outlined,
                            color: InvPalette.primaryIndigo,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Approved Vendor Directory',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              '${vendors.length} active supplier(s) & stores',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (vendors.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(
                        Icons.store_mall_directory_outlined,
                        size: 42,
                        color: palette.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No vendors added yet.',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Click "Add Vendor" to register suppliers, GSTIN, and pincode.',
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
                Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: vendors.map((v) {
                    final String pinVal = v.pincode.trim();
                    final bool hasValidPin = _pincodeRegex.hasMatch(pinVal);

                    return SizedBox(
                      width: cardW,
                      child: BentoCard(
                        palette: palette,
                        topStripeColor: InvPalette.amberText,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: InvPalette.primaryIndigoSoft,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    v.vendorCode,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: InvPalette.primaryIndigo,
                                    ),
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (hasValidPin)
                                      GlowingStatusBadge(
                                        label: 'PIN: $pinVal',
                                        textColor: palette.emeraldPillText,
                                        bgColor: palette.emeraldPillBg,
                                      ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: 'Edit Vendor',
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        Icons.edit_outlined,
                                        size: 17,
                                        color: palette.textSecondary,
                                      ),
                                      onPressed: () =>
                                          VendorMasterScreen.showVendorFormModal(
                                            context,
                                            _service,
                                            existingVendor: v,
                                          ),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete Vendor',
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 17,
                                        color: palette.rosePillText,
                                      ),
                                      onPressed: () =>
                                          _confirmDelete(context, palette, v),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              v.name,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Contact: ${v.contactPerson} • ${v.phone}',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                            if (v.email.isNotEmpty)
                              Text(
                                v.email,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.textMuted,
                                ),
                              ),
                            if (v.gstin.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'GSTIN: ${v.gstin}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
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
}

class _CountryDialOption {
  final String iso;
  final String flag;
  final String name;
  final String dialCode;

  const _CountryDialOption({
    required this.iso,
    required this.flag,
    required this.name,
    required this.dialCode,
  });
}

class _VendorFormDialog extends StatefulWidget {
  final PurchaseService service;
  final VendorModel? existingVendor;

  const _VendorFormDialog({
    required this.service,
    this.existingVendor,
  });

  @override
  State<_VendorFormDialog> createState() => _VendorFormDialogState();
}

class _VendorFormDialogState extends State<_VendorFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _codeCtrl;
  late TextEditingController _pincodeCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _contactCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _gstinCtrl;
  late TextEditingController _addressCtrl;

  _CountryDialOption _selectedCountry = _countries.first; // Default: India (+91)
  bool _hasSubmitted = false;
  bool _isSaving = false;

  bool get _isEdit => widget.existingVendor != null;

  static const List<_CountryDialOption> _countries = [
    _CountryDialOption(iso: 'IN', flag: '🇮🇳', name: 'India', dialCode: '+91'),
    _CountryDialOption(iso: 'US', flag: '🇺🇸', name: 'United States', dialCode: '+1'),
    _CountryDialOption(iso: 'GB', flag: '🇬🇧', name: 'United Kingdom', dialCode: '+44'),
    _CountryDialOption(iso: 'AE', flag: '🇦🇪', name: 'United Arab Emirates', dialCode: '+971'),
    _CountryDialOption(iso: 'SG', flag: '🇸🇬', name: 'Singapore', dialCode: '+65'),
    _CountryDialOption(iso: 'AU', flag: '🇦🇺', name: 'Australia', dialCode: '+61'),
    _CountryDialOption(iso: 'CA', flag: '🇨🇦', name: 'Canada', dialCode: '+1'),
    _CountryDialOption(iso: 'DE', flag: '🇩🇪', name: 'Germany', dialCode: '+49'),
    _CountryDialOption(iso: 'FR', flag: '🇫🇷', name: 'France', dialCode: '+33'),
    _CountryDialOption(iso: 'CN', flag: '🇨🇳', name: 'China', dialCode: '+86'),
    _CountryDialOption(iso: 'JP', flag: '🇯🇵', name: 'Japan', dialCode: '+81'),
    _CountryDialOption(iso: 'SA', flag: '🇸🇦', name: 'Saudi Arabia', dialCode: '+966'),
    _CountryDialOption(iso: 'MY', flag: '🇲🇾', name: 'Malaysia', dialCode: '+60'),
    _CountryDialOption(iso: 'NP', flag: '🇳🇵', name: 'Nepal', dialCode: '+977'),
    _CountryDialOption(iso: 'BD', flag: '🇧🇩', name: 'Bangladesh', dialCode: '+880'),
    _CountryDialOption(iso: 'LK', flag: '🇱🇰', name: 'Sri Lanka', dialCode: '+94'),
  ];

  static final _pincodeRegex = RegExp(r'^\d{6}$');
  static final _indiaPhoneRegex = RegExp(r'^\d{10}$');
  static final _intlPhoneRegex = RegExp(r'^\d{7,15}$');
  static final _emailRegex = RegExp(r'^[\w\.\-]+@([\w\-]+\.)+[a-zA-Z]{2,}$');
  static final _gstinRegex =
  RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$');

  @override
  void initState() {
    super.initState();
    final v = widget.existingVendor;
    final rawPin = v?.pincode.trim() ?? '';

    String initialPhone = v?.phone.trim() ?? '';
    for (final c in _countries) {
      if (initialPhone.startsWith(c.dialCode)) {
        _selectedCountry = c;
        initialPhone = initialPhone.substring(c.dialCode.length).trim();
        break;
      }
    }
    initialPhone = initialPhone.replaceAll(RegExp(r'\D'), '');

    _codeCtrl = TextEditingController(
      text: v?.vendorCode ?? widget.service.generateNextVendorCode(),
    );
    _pincodeCtrl = TextEditingController(
      text: _pincodeRegex.hasMatch(rawPin) ? rawPin : '',
    );
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _contactCtrl = TextEditingController(text: v?.contactPerson ?? '');
    _phoneCtrl = TextEditingController(text: initialPhone);
    _emailCtrl = TextEditingController(text: v?.email ?? '');
    _gstinCtrl = TextEditingController(text: v?.gstin ?? '');
    _addressCtrl = TextEditingController(text: v?.address ?? '');
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _pincodeCtrl.dispose();
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _gstinCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCountryPicker(InvPalette palette) async {
    final searchCtrl = TextEditingController();
    final picked = await showDialog<_CountryDialOption>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final q = searchCtrl.text.trim().toLowerCase();
            final filtered = q.isEmpty
                ? _countries
                : _countries.where((c) {
              return c.name.toLowerCase().contains(q) ||
                  c.dialCode.contains(q) ||
                  c.iso.toLowerCase().contains(q);
            }).toList();

            return Dialog(
              backgroundColor: palette.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: palette.border),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 340,
                  maxHeight: 380,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                      child: TextField(
                        controller: searchCtrl,
                        autofocus: true,
                        onChanged: (_) => setModalState(() {}),
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search country or code...',
                          hintStyle: TextStyle(
                            fontSize: 12.5,
                            color: palette.textMuted,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: palette.textSecondary,
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(color: palette.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(color: palette.border),
                          ),
                        ),
                      ),
                    ),
                    Divider(height: 1, color: palette.border),
                    Flexible(
                      child: filtered.isEmpty
                          ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No country found',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: palette.textSecondary,
                          ),
                        ),
                      )
                          : ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final c = filtered[idx];
                          final bool isSelected =
                              c.iso == _selectedCountry.iso &&
                                  c.dialCode == _selectedCountry.dialCode;
                          return ListTile(
                            dense: true,
                            selected: isSelected,
                            selectedTileColor: InvPalette.primaryIndigo
                                .withValues(alpha: 0.08),
                            leading: Text(
                              c.flag,
                              style: const TextStyle(fontSize: 18),
                            ),
                            title: Text(
                              c.name,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: isSelected
                                    ? InvPalette.primaryIndigo
                                    : palette.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Text(
                              c.dialCode,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: isSelected
                                    ? InvPalette.primaryIndigo
                                    : palette.textSecondary,
                              ),
                            ),
                            onTap: () => Navigator.pop(ctx, c),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    searchCtrl.dispose();
    if (picked != null && mounted) {
      setState(() => _selectedCountry = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;
    final bool isIndia = _selectedCountry.dialCode == '+91';

    return AlertDialog(
      backgroundColor: palette.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            _isEdit ? 'Edit Vendor Details' : 'Register New Vendor',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          IconButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: palette.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: Form(
          key: _formKey,
          autovalidateMode: _hasSubmitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildField(
                        palette,
                        _codeCtrl,
                        'Vendor Code *',
                        requiredField: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        palette,
                        _pincodeCtrl,
                        'Pincode *',
                        hint: 'e.g. 390016',
                        requiredField: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        validator: (v) {
                          final val = (v ?? '').trim();
                          if (val.isEmpty) return 'Required';
                          if (!_pincodeRegex.hasMatch(val)) {
                            return 'Enter 6-digit pincode';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildField(
                  palette,
                  _nameCtrl,
                  'Company / Supplier Name *',
                  requiredField: true,
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildField(
                        palette,
                        _contactCtrl,
                        'Contact Person *',
                        requiredField: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(isIndia ? 10 : 15),
                        ],
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        validator: (v) {
                          final val = (v ?? '').trim();
                          if (val.isEmpty) return 'Required';
                          if (isIndia && !_indiaPhoneRegex.hasMatch(val)) {
                            return 'Enter 10-digit number';
                          }
                          if (!isIndia && !_intlPhoneRegex.hasMatch(val)) {
                            return 'Enter valid phone';
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          labelText: 'Phone *',
                          hintText: isIndia ? '9876543210' : 'Phone number',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          prefixIcon: InkWell(
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(8),
                            ),
                            onTap: _isSaving
                                ? null
                                : () => _showCountryPicker(palette),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 10, right: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _selectedCountry.flag,
                                    style: const TextStyle(fontSize: 15),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _selectedCountry.dialCode,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: palette.textSecondary,
                                  ),
                                  Container(
                                    width: 1,
                                    height: 20,
                                    margin: const EdgeInsets.only(left: 4),
                                    color: palette.border,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 0,
                            minHeight: 0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildField(
                        palette,
                        _emailCtrl,
                        'Email (Optional)',
                        keyboardType: TextInputType.emailAddress,
                        validator: (v) {
                          final val = (v ?? '').trim();
                          if (val.isEmpty) return null;
                          if (!_emailRegex.hasMatch(val)) {
                            return 'Enter valid email';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        palette,
                        _gstinCtrl,
                        'GSTIN (Optional)',
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'[a-zA-Z0-9]'),
                          ),
                          LengthLimitingTextInputFormatter(15),
                        ],
                        validator: (v) {
                          final val = (v ?? '').trim().toUpperCase();
                          if (val.isEmpty) return null;
                          if (!_gstinRegex.hasMatch(val)) {
                            return 'Invalid 15-char GSTIN';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildField(palette, _addressCtrl, 'Address (Optional)'),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: InvPalette.primaryIndigo,
            foregroundColor: Colors.white,
          ),
          icon: _isSaving
              ? const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(Icons.check_rounded, size: 17),
          label: Text(
            _isSaving
                ? 'Saving...'
                : (_isEdit ? 'Save Changes' : 'Save Vendor'),
          ),
          onPressed: _isSaving
              ? null
              : () async {
            if (!_hasSubmitted) {
              setState(() => _hasSubmitted = true);
            }
            if (!_formKey.currentState!.validate()) return;
            setState(() => _isSaving = true);

            final fullPhone =
                '${_selectedCountry.dialCode} ${_phoneCtrl.text.trim()}';

            final vendor = VendorModel(
              id: widget.existingVendor?.id ??
                  'VND-${DateTime.now().millisecondsSinceEpoch}',
              vendorCode: _codeCtrl.text.trim().toUpperCase(),
              name: _nameCtrl.text.trim(),
              contactPerson: _contactCtrl.text.trim(),
              phone: fullPhone,
              email: _emailCtrl.text.trim(),
              gstin: _gstinCtrl.text.trim().toUpperCase(),
              address: _addressCtrl.text.trim(),
              pincode: _pincodeCtrl.text.trim(),
            );

            widget.service.saveVendor(vendor, isEdit: _isEdit);
            if (!context.mounted) return;

            await ErpConfirmPopup.popAndShow(
              context,
              title: _isEdit ? 'Vendor Updated!' : 'Vendor Registered!',
              message: _isEdit
                  ? '${vendor.name} details have been updated successfully.'
                  : '${vendor.name} has been added to Approved Vendor Directory.',
              isSuccess: true,
              details: {
                'Vendor Code': vendor.vendorCode,
                'Supplier': vendor.name,
                'Contact': '${vendor.contactPerson} • ${vendor.phone}',
                'Pincode': vendor.pincode,
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildField(
      InvPalette palette,
      TextEditingController ctrl,
      String label, {
        String? hint,
        bool requiredField = false,
        TextInputType? keyboardType,
        List<TextInputFormatter>? inputFormatters,
        String? Function(String?)? validator,
        TextCapitalization textCapitalization = TextCapitalization.none,
      }) {
    return TextFormField(
      controller: ctrl,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textCapitalization: textCapitalization,
      style: TextStyle(fontSize: 13, color: palette.textPrimary),
      validator: validator ??
          (requiredField
              ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
              : null),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
    );
  }
}