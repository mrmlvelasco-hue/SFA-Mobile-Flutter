import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import '../auth/auth_state.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';
import 'call_state.dart';

/// Receivable document types a payment can be applied to (the RN app's documentTypes).
const receivableDocTypes = ['RV', 'RC', 'DR', 'D'];

/// One cash or check payment (the RN AddPaymentScreen's form).
class PaymentEntry {
  PaymentEntry.cash(this.amount)
      : mode = 'cash',
        bank = '',
        branch = '',
        accountNumber = '',
        chequeNumber = '',
        chequeDate = null;

  PaymentEntry.check({
    required this.amount,
    required this.bank,
    required this.branch,
    required this.accountNumber,
    required this.chequeNumber,
    required this.chequeDate,
  }) : mode = 'check';

  final String mode;
  final num amount;
  final String bank;
  final String branch;
  final String accountNumber;
  final String chequeNumber;
  final DateTime? chequeDate;

  bool get isCash => mode == 'cash';

  /// As route/add-payment's `collection` entries.
  Map<String, dynamic> toJson() => isCash
      ? {'mode': 'cash', 'amount': amount}
      : {
          'mode': 'check',
          'bank': bank,
          'branch': branch,
          'account_number': accountNumber,
          'cheque_amount': amount,
          'cheque_number': chequeNumber,
          'cheque_date': chequeDate == null ? '' : DateFormat('yyyy-MM-dd').format(chequeDate!),
        };
}

/// An open receivable of the customer (download's `receivables`) and the amount applied to it.
class AppliedInvoice {
  AppliedInvoice({required this.docNumber, required this.docType, required this.amount, this.dueDate, this.applied = 0});

  final String docNumber;
  final String docType;
  final num amount;
  final String? dueDate;
  num applied;
}

/// The customer's open invoices, oldest due date first.
List<AppliedInvoice> openInvoicesFor(Map<String, dynamic> data, String customerNumber) {
  final list = data['receivables'];
  if (list is! List) return [];
  final out = <AppliedInvoice>[];
  for (final r in list.whereType<Map>()) {
    if ((r['customer_number'] ?? '').toString() != customerNumber) continue;
    final amount = asNum(r['amount']) ?? 0;
    if (amount <= 0 || !receivableDocTypes.contains((r['doc_type'] ?? '').toString())) continue;
    out.add(AppliedInvoice(
      docNumber: (r['doc_number'] ?? '').toString(),
      docType: (r['doc_type'] ?? '').toString(),
      amount: amount,
      dueDate: (r['date_netdue'] ?? r['date_baseline'] ?? '').toString(),
    ));
  }
  out.sort((a, b) => (a.dueDate ?? '').compareTo(b.dueDate ?? ''));
  return out;
}

/// Spreads [total] over the invoices in order (the RN InvoiceScreen's auto-apply).
void autoApply(List<AppliedInvoice> invoices, num total) {
  var left = total;
  for (final i in invoices) {
    final take = left <= 0 ? 0 : (left >= i.amount ? i.amount : left);
    i.applied = take;
    left -= take;
  }
}

/// What is wrong with the collection, or null when it can be sent (the RN form + backend rules).
String? paymentProblem({required String orNumber, required List<PaymentEntry> payments, required List<AppliedInvoice> invoices}) {
  if (orNumber.trim().isEmpty) return 'Enter the receipt (OR) number.';
  if (!RegExp(r'^\d+$').hasMatch(orNumber.trim())) return 'The receipt number should have digits only.';
  if (payments.isEmpty) return 'Add at least one cash or check payment.';
  if (payments.where((p) => p.isCash).length > 1) return 'Only one cash payment is allowed per collection.';
  for (final i in invoices) {
    if (i.applied < 0) return 'Applied amounts cannot be negative.';
    if (i.applied > i.amount) return 'The amount applied to ${i.docNumber} is more than its balance.';
  }
  final total = payments.fold<num>(0, (s, p) => s + p.amount);
  final applied = invoices.fold<num>(0, (s, i) => s + i.applied);
  if (applied > total + 0.001) return 'The total applied to invoices cannot be more than the total payment.';
  return null;
}

/// route/add-payment's body.
Map<String, dynamic> paymentPayload({
  required String employeeId,
  required Map<String, dynamic> routeCall,
  required String orNumber,
  required DateTime orDate,
  required List<PaymentEntry> payments,
  required List<AppliedInvoice> invoices,
}) =>
    {
      'employee_id': employeeId,
      'call_date': routeCall['call_date'],
      'control_number': routeCall['control_number'],
      'customer_number': routeCall['customer_number'],
      'sales_office': routeCall['sales_office'],
      'or_number': orNumber.trim(),
      'or_date': DateFormat('yyyy-MM-dd').format(orDate),
      'collection': [
        for (final p in payments) p.toJson(),
        for (final i in invoices)
          if (i.applied > 0) {'mode': 'invoice', 'invoice_amount': i.applied, 'invoice': i.docNumber},
      ],
    };

/// Payment Collection -- the RN PaymentCollectionScreen: receipt number, cash / check payments,
/// applied to the customer's open invoices, sent to route/add-payment (queued when offline).
class PaymentCollectionScreen extends StatefulWidget {
  const PaymentCollectionScreen({super.key, required this.ctx});
  final CallContext ctx;

  @override
  State<PaymentCollectionScreen> createState() => _PaymentCollectionScreenState();
}

class _PaymentCollectionScreenState extends State<PaymentCollectionScreen> {
  final _or = TextEditingController();
  final List<PaymentEntry> _payments = [];
  late final List<AppliedInvoice> _invoices;
  final Map<String, TextEditingController> _appliedFields = {};
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _invoices = openInvoicesFor(context.read<MasterDataState>().data, widget.ctx.customerNumber);
    for (final i in _invoices) {
      _appliedFields[i.docNumber] = TextEditingController();
    }
  }

  @override
  void dispose() {
    _or.dispose();
    for (final c in _appliedFields.values) {
      c.dispose();
    }
    super.dispose();
  }

  num get _total => _payments.fold<num>(0, (s, p) => s + p.amount);
  num get _applied => _invoices.fold<num>(0, (s, i) => s + i.applied);

  void _autoApply() {
    setState(() {
      autoApply(_invoices, _total);
      for (final i in _invoices) {
        _appliedFields[i.docNumber]!.text = i.applied == 0 ? '' : i.applied.toStringAsFixed(2);
      }
    });
  }

  Future<void> _addPayment() async {
    final hasCash = _payments.any((p) => p.isCash);
    final entry = await showModalBottomSheet<PaymentEntry>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddPaymentSheet(allowCash: !hasCash),
    );
    if (entry != null) setState(() => _payments.add(entry));
  }

  Future<void> _save() async {
    final problem = paymentProblem(orNumber: _or.text, payments: _payments, invoices: _invoices);
    if (problem != null) {
      await messageDialog(context, 'Payment collection', problem);
      return;
    }
    if (!await confirmDialog(context, 'Payment collection',
        'Save the collection of ₱ ${numberWithDecimals(_total)} under OR ${_or.text.trim()}?',
        ok: 'Save')) {
      return;
    }
    if (!mounted) return;
    setState(() => _sending = true);
    final body = paymentPayload(
      employeeId: context.read<AuthState>().user?.employeeId ?? '',
      routeCall: widget.ctx.raw,
      orNumber: _or.text,
      orDate: DateTime.now(),
      payments: _payments,
      invoices: _invoices,
    );
    final result = await context
        .read<CallState>()
        .sendActivity(widget.ctx.customerNumber, CallActivity.payment, 'Payment collection', '/api/v1/route/add-payment', body);
    if (!mounted) return;
    setState(() => _sending = false);
    if (result == null) return;
    if (result.queued) {
      await messageDialog(context, 'Payment collection',
          'No connection -- the collection is saved and will be sent automatically.');
    } else if (!result.envelope.isSuccess) {
      await messageDialog(context, 'Payment collection', result.envelope.message);
      return;
    } else {
      final request = result.envelope.data is Map ? (result.envelope.data as Map)['request'] : null;
      final sapOk = request is! Map || request['sap_success'] != false;
      await messageDialog(context, 'Payment collection',
          sapOk ? 'Collection saved.' : 'Saved, but SAP answered: ${request['sap_response']}');
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final previous = _previousCollections(context.read<MasterDataState>().data, widget.ctx.customerNumber);
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Payment collection',
            subtitle: '${widget.ctx.text('outlet_name')} · ${widget.ctx.customerNumber}',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                TextField(
                  key: const Key('orNumber'),
                  controller: _or,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Receipt (OR) number'),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(child: Text('Cash / check', style: AppText.section)),
                    TextButton.icon(
                      key: const Key('addPayment'),
                      onPressed: _addPayment,
                      icon: const Icon(Icons.add),
                      label: const Text('Add payment'),
                    ),
                  ],
                ),
                if (_payments.isEmpty)
                  const SfaCard(child: Text('No payment yet.', style: AppText.caption))
                else
                  for (var i = 0; i < _payments.length; i++) ...[
                    SfaCard(
                      child: Row(
                        children: [
                          TagBadge(_payments[i].isCash ? 'CA' : 'CK'),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_payments[i].isCash ? 'Cash' : 'Check ${_payments[i].chequeNumber}', style: AppText.strong),
                                if (!_payments[i].isCash)
                                  Text(
                                      '${_payments[i].bank} · ${_payments[i].branch} · '
                                      '${_payments[i].chequeDate == null ? '' : DateFormat('d MMM yyyy').format(_payments[i].chequeDate!)}',
                                      style: AppText.caption),
                              ],
                            ),
                          ),
                          Text('₱ ${numberWithDecimals(_payments[i].amount)}', style: AppText.strong),
                          IconButton(
                            tooltip: 'Remove payment',
                            onPressed: () => setState(() => _payments.removeAt(i)),
                            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: Text('Apply to invoices (${_invoices.length})', style: AppText.section)),
                    if (_invoices.isNotEmpty)
                      TextButton(key: const Key('autoApply'), onPressed: _total > 0 ? _autoApply : null, child: const Text('Auto apply')),
                  ],
                ),
                if (_invoices.isEmpty)
                  const SfaCard(child: Text('No open invoices for this customer in today\'s download.', style: AppText.caption))
                else
                  for (final inv in _invoices) ...[
                    SfaCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${inv.docType} ${inv.docNumber}', style: AppText.strong),
                                Text('Balance ₱ ${numberWithDecimals(inv.amount)}'
                                    '${(inv.dueDate ?? '').isEmpty ? '' : ' · due ${inv.dueDate!.split(' ').first}'}',
                                    style: AppText.caption),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: TextField(
                              key: Key('apply-${inv.docNumber}'),
                              controller: _appliedFields[inv.docNumber],
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textAlign: TextAlign.right,
                              decoration: const InputDecoration(hintText: '0.00', isDense: true),
                              onChanged: (v) => setState(() => inv.applied = num.tryParse(v.replaceAll(',', '')) ?? 0),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                if (previous.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('Collections already recorded', style: AppText.section),
                  const SizedBox(height: 8),
                  for (final p in previous) ...[
                    SfaCard(
                      child: Row(
                        children: [
                          Expanded(child: Text('OR ${p.$1}', style: AppText.strong)),
                          Text('₱ ${numberWithDecimals(p.$2)}', style: AppText.caption),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Applied ₱ ${numberWithDecimals(_applied)}', style: AppText.caption)),
                Text('Total ₱ ${numberWithDecimals(_total)}', key: const Key('paymentTotal'), style: AppText.display(18)),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton(
              key: const Key('savePayment'),
              onPressed: _sending ? null : _save,
              child: Text(_sending ? 'Saving...' : 'Save collection'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Collections the server already has for this customer (download's `collections`), by OR.
List<(String, num)> _previousCollections(Map<String, dynamic> data, String customerNumber) {
  final list = data['collections'];
  if (list is! List) return const [];
  final byOr = <String, num>{};
  for (final c in list.whereType<Map>()) {
    if ((c['customer_number'] ?? '').toString() != customerNumber) continue;
    final or = (c['or_number'] ?? '').toString();
    if (or.isEmpty || (c['mode'] ?? '').toString() == 'invoice') continue;
    byOr[or] = (byOr[or] ?? 0) + (asNum(c['amount']) ?? 0) + (asNum(c['cheque_amount']) ?? 0);
  }
  return [for (final e in byOr.entries) (e.key, e.value)];
}

class _AddPaymentSheet extends StatefulWidget {
  const _AddPaymentSheet({required this.allowCash});
  final bool allowCash;

  @override
  State<_AddPaymentSheet> createState() => _AddPaymentSheetState();
}

class _AddPaymentSheetState extends State<_AddPaymentSheet> {
  late bool _cash = widget.allowCash;
  final _amount = TextEditingController();
  final _bank = TextEditingController();
  final _branch = TextEditingController();
  final _account = TextEditingController();
  final _number = TextEditingController();
  DateTime? _date;
  String? _error;

  @override
  void dispose() {
    for (final c in [_amount, _bank, _branch, _account, _number]) {
      c.dispose();
    }
    super.dispose();
  }

  void _add() {
    final amount = num.tryParse(_amount.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter the amount.');
      return;
    }
    if (_cash) {
      Navigator.of(context).pop(PaymentEntry.cash(amount));
      return;
    }
    final missing = [
      if (_bank.text.trim().isEmpty) 'bank',
      if (_branch.text.trim().isEmpty) 'branch',
      if (_account.text.trim().isEmpty) 'account number',
      if (_number.text.trim().isEmpty) 'check number',
      if (_date == null) 'check date',
    ];
    if (missing.isNotEmpty) {
      setState(() => _error = 'Enter the ${missing.join(', ')}.');
      return;
    }
    Navigator.of(context).pop(PaymentEntry.check(
      amount: amount,
      bank: _bank.text.trim(),
      branch: _branch.text.trim(),
      accountNumber: _account.text.trim(),
      chequeNumber: _number.text.trim(),
      chequeDate: _date,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Add payment', style: AppText.section),
            const SizedBox(height: 12),
            Row(
              children: [
                if (widget.allowCash) ...[
                  FilterPill(label: 'Cash', selected: _cash, onTap: () => setState(() => _cash = true)),
                  const SizedBox(width: 8),
                ],
                FilterPill(label: 'Check', selected: !_cash, onTap: () => setState(() => _cash = false)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('paymentAmount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount'),
            ),
            if (!_cash) ...[
              const SizedBox(height: 10),
              TextField(controller: _bank, decoration: const InputDecoration(labelText: 'Bank name')),
              const SizedBox(height: 10),
              TextField(controller: _branch, decoration: const InputDecoration(labelText: 'Branch')),
              const SizedBox(height: 10),
              TextField(
                  controller: _account, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Account number')),
              const SizedBox(height: 10),
              TextField(
                  controller: _number, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Check number')),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                      context: context, initialDate: _date ?? now, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 1));
                  if (picked != null) setState(() => _date = picked);
                },
                icon: const Icon(Icons.event),
                label: Text(_date == null ? 'Check date' : DateFormat('d MMM yyyy').format(_date!)),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
            ],
            const SizedBox(height: 14),
            FilledButton(key: const Key('paymentAdd'), onPressed: _add, child: const Text('Add')),
          ],
        ),
      ),
    );
  }
}
