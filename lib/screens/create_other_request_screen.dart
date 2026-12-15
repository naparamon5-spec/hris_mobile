import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/hris_api.dart';
import '../data/money_input.dart';
import '../data/ph_mobile.dart';
import '../theme/app_colors.dart';
import '../widgets/ui.dart';

const Color _kFieldBorder = Color(0xFFC3C9D4);
const double _kBorderWidth = 1.6;

/// One selectable Other-Request type (code + label), matching the web dropdown.
class _OtherType {
  const _OtherType(this.code, this.label, this.hint, this.icon);
  final String code;
  final String label;
  final String hint;
  final IconData icon;
}

const _otherTypes = <_OtherType>[
  _OtherType('ID', 'Company ID', 'New or replacement ID',
      Icons.badge_outlined),
  _OtherType('COE', 'Certificate of Employment', 'With or without compensation',
      Icons.description_outlined),
  _OtherType('EPP', 'Employee Purchase Program', 'Buy items via cash or charge',
      Icons.shopping_bag_outlined),
  _OtherType('COL', 'Company Loan', '5 or 10 months terms',
      Icons.payments_outlined),
  _OtherType('BUP', 'Benefits Upgrade', 'Premium or Elite plan',
      Icons.health_and_safety_outlined),
  _OtherType('ITR', 'Income Tax Return (ITR)', 'Copy of your ITR',
      Icons.receipt_long_outlined),
];

/// Rounded icon tile for a request type (picker field + sheet options).
Widget _typeIcon(IconData icon, {bool selected = false}) => Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: selected ? AppColors.brandRed : AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon,
          size: 20, color: selected ? Colors.white : AppColors.brandRed),
    );

enum _FieldKind { text, multiline, radio, dropdown }

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'
];

// Benefit-upgrade options depend on the chosen plan.
const _bupPremium = [
  'Medicine Allowance',
  'Rice Allowance',
  'Grocery Reimbursement',
  'Cash',
];
const _bupElite = [
  'Medicine Allowance',
  'Rice Allowance',
  'Grocery Reimbursement',
  'Cash',
  'Additional 5 days vacation leave valid for 1year only',
  'Enroll 1 dependent HMO (subject for approval of provider)',
  'Education/Training/Certification Reimbursement',
];

/// A field shown for a specific request type.
class _FieldDef {
  const _FieldDef(
    this.key,
    this.label, {
    this.kind = _FieldKind.text,
    this.required = false,
    this.hint,
    this.options,
    this.defaultValue,
    this.keyboard,
  });
  final String key;
  final String label;
  final _FieldKind kind;
  final bool required;
  final String? hint;
  final List<String>? options; // radio options
  final String? defaultValue; // radio default selection
  final TextInputType? keyboard;
}

/// Per-type fields, matching the web forms. Add more types as provided.
const Map<String, List<_FieldDef>> _typeFields = {
  'ID': [
    _FieldDef('reason', 'Reason',
        kind: _FieldKind.multiline,
        hint: 'Please specify i.e. lost, change of name, etc.'),
    _FieldDef('emergency_contact_name', 'Emergency Contact Name',
        required: true),
    _FieldDef('email', 'Email', keyboard: TextInputType.emailAddress),
    _FieldDef('contact_number', 'Contact Number',
        required: true, keyboard: TextInputType.phone),
    _FieldDef('relationship', 'Relationship with Employee', required: true),
    _FieldDef('address', 'Address', required: true, kind: _FieldKind.multiline),
  ],
  'COE': [
    _FieldDef(
      'reason',
      'Reason',
      kind: _FieldKind.multiline,
      hint:
          'Please specify i.e. loan application, visa application, credit card application, etc.',
    ),
    _FieldDef(
      'compensation',
      '',
      kind: _FieldKind.radio,
      options: ['Without Compensation', 'With Compensation'],
      defaultValue: 'Without Compensation',
    ),
  ],
  'EPP': [
    _FieldDef('epp_type', 'EPP Type',
        kind: _FieldKind.radio, required: true, options: ['Cash', 'Charge']),
  ],
  'COL': [
    _FieldDef(
      'reason',
      'Reason',
      kind: _FieldKind.multiline,
      hint:
          'Please specify i.e. medical emergency, death of immediate family, or natural disaster etc.',
    ),
    _FieldDef(
      'terms',
      'Terms',
      kind: _FieldKind.radio,
      options: ['5 Months', '10 Months'],
      defaultValue: '5 Months',
    ),
    _FieldDef('loan_amount', 'Loan Amount',
        required: true,
        hint: '0.00',
        keyboard: TextInputType.numberWithOptions(decimal: true)),
  ],
  'BUP': [
    _FieldDef('month', 'Choose Month',
        kind: _FieldKind.dropdown, options: _months, defaultValue: 'January'),
    _FieldDef('plan', '',
        kind: _FieldKind.radio,
        options: ['PREMIUM', 'ELITE'],
        defaultValue: 'PREMIUM'),
    // options are resolved dynamically from the chosen plan.
    _FieldDef('benefit_upgrade', 'Choose your benefit upgrade',
        kind: _FieldKind.radio, required: true, options: []),
  ],
  'ITR': [
    _FieldDef('reason', 'Reason', kind: _FieldKind.multiline),
  ],
};

/// Extra EPP fields when "Charge" is chosen — same as the website: a 3/6/9/12
/// month term, one item and its amount (deducted over the term's payrolls).
const List<_FieldDef> _eppChargeFields = [
  _FieldDef('terms', 'Terms',
      kind: _FieldKind.radio,
      required: true,
      options: ['3 Months', '6 Months', '9 Months', '12 Months'],
      defaultValue: '3 Months'),
  _FieldDef('item', 'Item Description', required: true),
  _FieldDef('amt', 'Amount', required: true, keyboard: TextInputType.number),
];

/// One EPP "Cash" item row — the website's item[] / qty[] / uprice[] / amt[].
class _EppItem {
  final item = TextEditingController();
  final qty = TextEditingController();
  final uprice = TextEditingController();
  final amt = TextEditingController();
  void dispose() {
    for (final c in [item, qty, uprice, amt]) {
      c.dispose();
    }
  }
}

/// Create Other Request — Request Type + type-specific fields, matching the web
/// layout. NOTE: submitting does NOT write to the database; the backend
/// validates and acknowledges the request only.
class CreateOtherRequestScreen extends StatefulWidget {
  const CreateOtherRequestScreen({super.key});

  @override
  State<CreateOtherRequestScreen> createState() =>
      _CreateOtherRequestScreenState();
}

class _CreateOtherRequestScreenState extends State<CreateOtherRequestScreen> {
  _OtherType _type = _otherTypes.first;
  final Map<String, TextEditingController> _fieldCtrls = {};
  final Map<String, String> _radios = {};
  bool _submitting = false;
  String? _active;

  final List<_EppItem> _eppItems = [];

  bool get _isEpp => _type.code == 'EPP';
  bool get _eppCash => _isEpp && _radios['epp_type'] == 'Cash';
  bool get _eppCharge => _isEpp && _radios['epp_type'] == 'Charge';

  List<_FieldDef> get _fields => [
        ...(_typeFields[_type.code] ?? const <_FieldDef>[]),
        if (_eppCharge) ..._eppChargeFields,
      ];

  TextEditingController _ctrl(String key) =>
      _fieldCtrls.putIfAbsent(key, () => TextEditingController());

  String? _radioValue(_FieldDef f) => _radios[f.key] ?? f.defaultValue;

  // Radio and dropdown picks live in _radios; everything else is typed text.
  bool _isChoice(_FieldDef f) =>
      f.kind == _FieldKind.radio || f.kind == _FieldKind.dropdown;

  // Info banner only when there are starred text fields (matches the web).
  bool get _hasRequired =>
      _fields.any((f) => f.required && f.kind != _FieldKind.radio);

  @override
  void dispose() {
    for (final it in _eppItems) {
      it.dispose();
    }
    for (final c in _fieldCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickType() async {
    setState(() => _active = 'type');
    final picked = await showPremiumBottomSheet<_OtherType>(
      context,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            20, 12, 20, 20 + MediaQuery.paddingOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text('Select Request Type',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            for (final t in _otherTypes) ...[
              _typeOption(ctx, t),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _type = picked);
    if (mounted) setState(() => _active = null);
  }

  Widget _typeOption(BuildContext ctx, _OtherType t) {
    final selected = t.code == _type.code;
    return Material(
      color: selected ? AppColors.dangerSoft : AppColors.fieldFill,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.pop(ctx, t),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.brandRed : AppColors.line,
              width: selected ? 1.6 : 1.3,
            ),
          ),
          child: Row(
            children: [
              _typeIcon(t.icon, selected: selected),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: selected ? AppColors.brandRed : AppColors.ink,
                        )),
                    const SizedBox(height: 2),
                    Text(t.hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.inkSoft)),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check_circle_rounded,
                    color: AppColors.brandRed, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_submitting) return;
    for (final f in _fields) {
      if (!f.required) continue;
      final empty = _isChoice(f)
          ? _radioValue(f) == null
          : _ctrl(f.key).text.trim().isEmpty;
      if (empty) {
        showToast(context, 'Please provide "${f.label}".',
            isSuccess: false, title: 'Required Field');
        return;
      }
    }

    // Company ID: the contact number must be a Philippine mobile number.
    if (_type.code == 'ID' && !isPhMobile(_ctrl('contact_number').text)) {
      showToast(context,
          'Enter a Philippine mobile number: +63, then 10 digits starting with 9.',
          isSuccess: false, title: 'Contact Number');
      return;
    }

    // Company Loan: the amount must be a number above 0 (same as the server).
    if (_type.code == 'COL') {
      final amount = double.tryParse(
          _ctrl('loan_amount').text.trim().replaceAll(',', ''));
      if (amount == null || !amount.isFinite || amount <= 0) {
        showToast(context, 'Please enter a loan amount greater than 0.',
            isSuccess: false, title: 'Loan Amount');
        return;
      }
    }

    // EPP Cash: every item row needs a description, quantity, unit price and
    // amount (same checks as the website).
    final items = <Map<String, String>>[];
    if (_eppCash) {
      double n(TextEditingController c) =>
          double.tryParse(c.text.trim().replaceAll(',', '')) ?? 0;
      for (final it in _eppItems) {
        final blank = [it.item, it.qty, it.uprice, it.amt]
            .every((c) => c.text.trim().isEmpty);
        if (blank) continue;
        String? err;
        if (it.item.text.trim().isEmpty) {
          err = 'Invalid item description';
        } else if (n(it.qty) <= 0) {
          err = 'Invalid quantity';
        } else if (n(it.uprice) <= 0) {
          err = 'Invalid unit price';
        } else if (n(it.amt) <= 0) {
          err = 'Invalid amount';
        }
        if (err != null) {
          showToast(context, err, isSuccess: false, title: 'EPP Item');
          return;
        }
        items.add({
          'item': it.item.text.trim(),
          'qty': it.qty.text.trim(),
          'uprice': it.uprice.text.trim(),
          'amt': it.amt.text.trim(),
        });
      }
      if (items.isEmpty) {
        showToast(context, 'Please provide at least 1 item.',
            isSuccess: false, title: 'EPP Item');
        return;
      }
    }

    setState(() => _submitting = true);
    showLoadingOverlay(context);
    try {
      final payload = <String, dynamic>{'request_type': _type.code};
      for (final f in _fields) {
        payload[f.key] =
            _isChoice(f) ? _radioValue(f) : _ctrl(f.key).text.trim();
      }
      if (_type.code == 'ID') {
        payload['contact_number'] =
            '+63${phMobileDigits(_ctrl('contact_number').text)}';
      }
      if (_type.code == 'COL') {
        payload['loan_amount'] = moneyPlain(_ctrl('loan_amount').text);
      }
      if (_eppCash) payload['items'] = items;
      await HrisApi.instance.createRequest('other', payload);
      if (!mounted) return;
      hideLoadingOverlay(context);
      await showSuccessDialog(
        context,
        title: 'Request Submitted',
        message: 'Your ${_type.label} request has been submitted.',
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      hideLoadingOverlay(context);
      if (mounted) {
        showToast(context, e.message, isSuccess: false, title: 'Submission Error');
      }
    } catch (_) {
      hideLoadingOverlay(context);
      if (mounted) {
        showToast(context, 'Something went wrong. Please try again.',
            isSuccess: false, title: 'Submission Error');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('Create Other Request')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          children: [
            _label('Request Type'),
            const SizedBox(height: 7),
            GestureDetector(
              onTap: _pickType,
              child: Container(
                height: 58,
                padding: const EdgeInsets.only(left: 10, right: 14),
                decoration: BoxDecoration(
                  color: AppColors.fieldFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color:
                        _active == 'type' ? AppColors.brandRed : _kFieldBorder,
                    width: _kBorderWidth,
                  ),
                ),
                child: Row(
                  children: [
                    _typeIcon(_type.icon),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(_type.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink)),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded,
                        size: 22, color: AppColors.inkSoft),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_hasRequired) ...[
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.infoSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Please fill all required fields (*) before submitting the application.',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.info),
                ),
              ),
              const SizedBox(height: 16),
            ],
            ..._fields.map(_buildField),
            if (_eppCash) _eppItemsSection(),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _submitting ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  child: const Text('Create'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // EPP Cash item rows (website: item[] / qty[] / uprice[] / amt[]).
  Widget _eppItemsSection() {
    if (_eppItems.isEmpty) _eppItems.add(_EppItem());
    InputDecoration deco(String label) =>
        InputDecoration(labelText: label, isDense: true);
    const numKb = TextInputType.numberWithOptions(decimal: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _eppItems.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.line),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Text('Item ${i + 1}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Remove item',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () {
                        if (_eppItems.length == 1) {
                          showToast(context, 'Please provide at least 1 item.',
                              isSuccess: false, title: 'EPP Item');
                          return;
                        }
                        setState(() => _eppItems.removeAt(i).dispose());
                      },
                    ),
                  ],
                ),
                TextField(
                    controller: _eppItems[i].item,
                    decoration: deco('Item Description')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                        child: TextField(
                            controller: _eppItems[i].qty,
                            keyboardType: numKb,
                            decoration: deco('Quantity'))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: TextField(
                            controller: _eppItems[i].uprice,
                            keyboardType: numKb,
                            decoration: deco('Unit Price'))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: TextField(
                            controller: _eppItems[i].amt,
                            keyboardType: numKb,
                            decoration: deco('Amount'))),
                    const SizedBox(width: 8),
                  ],
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _eppItems.add(_EppItem())),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add item'),
          ),
        ),
      ],
    );
  }

  // Options for a radio field — dynamic for the benefit upgrade (plan-based).
  List<String> _optionsFor(_FieldDef f) {
    if (f.key == 'benefit_upgrade') {
      final plan = _radios['plan'] ?? 'PREMIUM';
      return plan == 'ELITE' ? _bupElite : _bupPremium;
    }
    return f.options ?? const [];
  }

  Widget _buildField(_FieldDef f) {
    if (f.kind == _FieldKind.radio) return _radioField(f);
    if (f.kind == _FieldKind.dropdown) return _dropdownField(f);
    final isMobile = f.key == 'contact_number';
    final isMoney = f.key == 'loan_amount';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(f),
          const SizedBox(height: 7),
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            // Leaving an amount finishes it: 10,000 -> 10,000.00.
            onFocusChange: (has) {
              if (!has && isMoney) {
                _ctrl(f.key).text = moneyFixed(_ctrl(f.key).text);
              }
            },
            child: TextField(
              controller: _ctrl(f.key),
              keyboardType: f.keyboard,
              // Rebuilds so the message below follows what is typed.
              onChanged: isMobile ? (_) => setState(() {}) : null,
              inputFormatters: switch (f.key) {
                'contact_number' => const [PhMobileFormatter()],
                'loan_amount' => const [MoneyFormatter()],
                _ => null,
              },
              minLines: f.kind == _FieldKind.multiline ? 4 : 1,
              maxLines: f.kind == _FieldKind.multiline ? 6 : 1,
              textCapitalization: f.kind == _FieldKind.multiline
                  ? TextCapitalization.sentences
                  : TextCapitalization.words,
              decoration: InputDecoration(
                // Multiline (Reason) shows the hint as a caption below, like the
                // web; single-line fields use it as a placeholder.
                hintText: f.kind == _FieldKind.multiline ? null : f.hint,
                // Always shown, so only the 10 digits after +63 are typed.
                helperText: isMobile ? 'Format: +63 917-123-4567' : null,
                errorText:
                    isMobile ? phMobileError(_ctrl(f.key).text) : null,
                errorBorder: _border(AppColors.brandRed, _kBorderWidth),
                focusedErrorBorder: _border(AppColors.brandRed, 1.8),
                prefixIcon: isMobile
                    ? const Padding(
                        padding: EdgeInsets.only(left: 14, right: 8),
                        child: Text('+63',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.inkSoft)),
                      )
                    : null,
                prefixIconConstraints:
                    isMobile ? const BoxConstraints() : null,
                filled: true,
                fillColor: AppColors.fieldFill,
                enabledBorder: _border(_kFieldBorder, _kBorderWidth),
                focusedBorder: _border(AppColors.brandRed, 1.8),
              ),
            ),
          ),
          if (f.hint != null && f.kind == _FieldKind.multiline)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2),
              child: Text(f.hint!,
                  style: const TextStyle(
                      fontSize: 11.5, color: AppColors.inkFaint)),
            ),
        ],
      ),
    );
  }

  Widget _radioField(_FieldDef f) {
    final value = _radioValue(f);
    final options = _optionsFor(f);
    // Two-column layout (matches the web); long labels wrap within their cell.
    final rows = <Widget>[];
    for (var i = 0; i < options.length; i += 2) {
      final left = options[i];
      final right = i + 1 < options.length ? options[i + 1] : null;
      rows.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _radioOption(f.key, left, value == left)),
          const SizedBox(width: 12),
          Expanded(
            child: right == null
                ? const SizedBox()
                : _radioOption(f.key, right, value == right),
          ),
        ],
      ));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (f.label.isNotEmpty) ...[
            _fieldLabel(f),
            const SizedBox(height: 6),
          ],
          ...rows,
        ],
      ),
    );
  }

  Widget _radioOption(String key, String opt, bool selected) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() {
        _radios[key] = opt;
        // Changing the plan resets the benefit selection (options differ).
        if (key == 'plan') _radios.remove('benefit_upgrade');
      }),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? AppColors.brandRed : AppColors.inkFaint,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(opt,
                    style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dropdownField(_FieldDef f) {
    final value = _radioValue(f);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(f),
          const SizedBox(height: 7),
          GestureDetector(
            onTap: () => _pickOption(f),
            child: Container(
              height: 54,
              padding: const EdgeInsets.only(left: 16, right: 14),
              decoration: BoxDecoration(
                color: AppColors.fieldFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _active == f.key ? AppColors.brandRed : _kFieldBorder,
                  width: _kBorderWidth,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(value ?? 'Select',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink)),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded,
                      size: 22, color: AppColors.inkSoft),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Bottom sheet with the field's options (months) in a 3-column grid.
  Future<void> _pickOption(_FieldDef f) async {
    FocusScope.of(context).unfocus();
    final options = f.options ?? const <String>[];
    final value = _radioValue(f);
    setState(() => _active = f.key);
    final picked = await showPremiumBottomSheet<String>(
      context,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            20, 12, 20, 20 + MediaQuery.paddingOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(f.label,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            for (var i = 0; i < options.length; i += 3)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    for (var k = i; k < i + 3; k++) ...[
                      if (k > i) const SizedBox(width: 8),
                      Expanded(
                        child: k < options.length
                            ? _optionTile(ctx, options[k], options[k] == value)
                            : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (picked != null) _radios[f.key] = picked;
      _active = null;
    });
  }

  Widget _optionTile(BuildContext ctx, String option, bool selected) {
    return Material(
      color: selected ? AppColors.dangerSoft : AppColors.fieldFill,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.pop(ctx, option),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.brandRed : AppColors.line,
              width: selected ? 1.6 : 1.3,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(option,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.brandRed : AppColors.ink,
                )),
          ),
        ),
      ),
    );
  }

  Widget _fieldLabel(_FieldDef f) => Row(
        children: [
          Flexible(
            child: Text(f.label,
                style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppColors.ink)),
          ),
          if (f.required)
            Text(' *',
                style: TextStyle(
                    color: AppColors.brandRed,
                    fontWeight: FontWeight.w900,
                    fontSize: 14)),
        ],
      );

  Widget _label(String t) => Text(t,
      style: const TextStyle(
          fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.ink));

  static OutlineInputBorder _border(Color color, double width) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
}
