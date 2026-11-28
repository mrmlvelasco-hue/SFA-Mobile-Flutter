import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/outbox.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';
import 'call_state.dart';
import 'outlet_inventory_screen.dart' show SkuPicker;

/// One SKU line of Empties Pullout or Sales Return.
class StockLine {
  StockLine({
    this.id = 0,
    required this.sapNumber,
    required this.description,
    required this.caseConfig,
    required this.unitPrice,
    required this.quantity,
    this.reason = '',
  });

  /// The server row's id (sales return); 0 for a line added on the phone.
  final int id;
  final String sapNumber;
  final String description;
  final String caseConfig;
  final dynamic unitPrice;
  int quantity;
  String reason;

  StockLine copy() => StockLine(
      id: id,
      sapNumber: sapNumber,
      description: description,
      caseConfig: caseConfig,
      unitPrice: unitPrice,
      quantity: quantity,
      reason: reason);

  static StockLine fromServer(Map m) => StockLine(
        id: jsParseInt(m['id']),
        sapNumber: (m['sap_number'] ?? m['materials_id'] ?? '').toString(),
        description: (m['product_description'] ?? m['desc'] ?? '').toString(),
        caseConfig: (m['case_config'] ?? '').toString(),
        unitPrice: m['unit_price'],
        quantity: jsParseInt(m['quantity']),
        reason: (m['reason'] ?? '').toString(),
      );
}

/// The customer's empties at the outlet (download's `empties_pullout_tab`).
List<StockLine> emptiesFor(Map<String, dynamic> data, String customerNumber) {
  final tab = data['empties_pullout_tab'];
  if (tab is! List) return [];
  for (final c in tab.whereType<Map>()) {
    if ((c['customer_number'] ?? '').toString() != customerNumber) continue;
    final list = c['empties_pullout'];
    return list is List ? list.whereType<Map>().map(StockLine.fromServer).toList() : [];
  }
  return [];
}

/// The customer's open sales returns (download's `sales_returns`).
List<StockLine> salesReturnsFor(Map<String, dynamic> data, String customerNumber) {
  final list = data['sales_returns'];
  if (list is! List) return [];
  return list
      .whereType<Map>()
      .where((m) => (m['customer_number'] ?? '').toString() == customerNumber)
      .map(StockLine.fromServer)
      .toList();
}

/// empties_pullout/save's body: changed/added lines and removed SKUs (EmptiesPulloutServices).
Map<String, dynamic> emptiesPayload(String customerNumber, List<StockLine> before, List<StockLine> after) {
  final old = {for (final l in before) l.sapNumber: l};
  final now = {for (final l in after) l.sapNumber};
  return {
    'customer_data': [
      {
        'customer_number': customerNumber,
        'empties_pullout': [
          for (final l in after)
            if (old[l.sapNumber] == null || old[l.sapNumber]!.quantity != l.quantity)
              {'materials_id': l.sapNumber, 'quantity': l.quantity, 'unit_price': l.unitPrice ?? 0},
        ],
        'empties_deleted': [
          for (final l in before)
            if (!now.contains(l.sapNumber)) {'materials_id': l.sapNumber},
        ],
      }
    ],
  };
}

/// sales-return/save's body (SalesReturnServices::salesReturnAdd).
Map<String, dynamic> salesReturnPayload(String customerNumber, List<StockLine> before, List<StockLine> after) {
  final old = {for (final l in before) l.id: l};
  final kept = {for (final l in after) l.id};
  return {
    'customer_number': customerNumber,
    'save_products': [
      for (final l in after)
        if (l.id == 0 || old[l.id] == null || old[l.id]!.quantity != l.quantity || old[l.id]!.reason != l.reason)
          {
            'id': l.id,
            'materials_id': l.sapNumber,
            'unit_price': l.unitPrice ?? 0,
            'case_config': l.caseConfig,
            'quantity': l.quantity,
            'reason': l.reason,
          },
    ],
    'remove_items': [
      for (final l in before)
        if (l.id != 0 && !kept.contains(l.id)) {'materials_id': l.sapNumber, 'id': l.id},
    ],
  };
}

/// Empties Pullout -- the empty bottles/cases picked up at the outlet (RN EmptiesPulloutScreen).
class EmptiesPulloutScreen extends StatelessWidget {
  const EmptiesPulloutScreen({super.key, required this.ctx});
  final CallContext ctx;

  @override
  Widget build(BuildContext context) => _StockActivityScreen(
        ctx: ctx,
        title: 'Empties pullout',
        empties: true,
        initial: emptiesFor(context.read<MasterDataState>().data, ctx.customerNumber),
        emptyText: 'No empties recorded for this outlet. Add the empty SKUs being pulled out.',
        send: (calls, before, after) {
          final body = emptiesPayload(ctx.customerNumber, before, after);
          final c = (body['customer_data'] as List).first as Map;
          if ((c['empties_pullout'] as List).isEmpty && (c['empties_deleted'] as List).isEmpty) return null;
          return calls.sendActivity(ctx.customerNumber, CallActivity.empties, 'Empties pullout', '/api/v1/empties_pullout/save', body);
        },
      );
}

/// Sales Return -- SKUs returned by the outlet, each with a reason (RN SalesReturn).
class SalesReturnScreen extends StatelessWidget {
  const SalesReturnScreen({super.key, required this.ctx});
  final CallContext ctx;

  @override
  Widget build(BuildContext context) => _StockActivityScreen(
        ctx: ctx,
        title: 'Sales return',
        empties: false,
        withReason: true,
        initial: salesReturnsFor(context.read<MasterDataState>().data, ctx.customerNumber),
        emptyText: 'No sales return for this outlet. Add the SKUs being returned and the reason.',
        send: (calls, before, after) {
          final body = salesReturnPayload(ctx.customerNumber, before, after);
          if ((body['save_products'] as List).isEmpty && (body['remove_items'] as List).isEmpty) return null;
          return calls.sendActivity(ctx.customerNumber, CallActivity.salesReturn, 'Sales return', '/api/v1/sales-return/save', body);
        },
      );
}

typedef _Send = Future<OutboxResult?>? Function(CallState calls, List<StockLine> before, List<StockLine> after);

class _StockActivityScreen extends StatefulWidget {
  const _StockActivityScreen({
    required this.ctx,
    required this.title,
    required this.empties,
    required this.initial,
    required this.emptyText,
    required this.send,
    this.withReason = false,
  });

  final CallContext ctx;
  final String title;
  final bool empties;
  final bool withReason;
  final List<StockLine> initial;
  final String emptyText;
  final _Send send;

  @override
  State<_StockActivityScreen> createState() => _StockActivityScreenState();
}

class _StockActivityScreenState extends State<_StockActivityScreen> {
  late final List<StockLine> _before = widget.initial;
  late final List<StockLine> _lines = widget.initial.map((l) => l.copy()).toList();
  bool _saving = false;

  List<String> get _reasons {
    final r = context.read<MasterDataState>().data['inventory_reason'];
    return r is List ? r.map((e) => e.toString()).toList() : const [];
  }

  Future<void> _add() async {
    final inventory = context.read<MasterDataState>().data['inventory'];
    final listed = {..._lines.map((l) => l.sapNumber)};
    final choices = (inventory is List ? inventory.whereType<Map>() : const <Map>[])
        .where((m) => (m['type'] ?? '').toString().startsWith('LER') == widget.empties)
        .where((m) => widget.withReason || !listed.contains((m['sap_number'] ?? '').toString()))
        .toList();
    final picked = await showModalBottomSheet<Map>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SkuPicker(choices: choices),
    );
    if (picked == null) return;
    setState(() => _lines.add(StockLine(
          sapNumber: (picked['sap_number'] ?? '').toString(),
          description: (picked['sku'] ?? '').toString(),
          caseConfig: (picked['case'] ?? '').toString(),
          unitPrice: picked['unit_price'],
          quantity: 1,
          reason: widget.withReason && _reasons.isNotEmpty ? _reasons.first : '',
        )));
  }

  Future<void> _save() async {
    if (_lines.any((l) => l.quantity <= 0)) {
      await messageDialog(context, widget.title, 'Every SKU needs a quantity above 0 (remove the ones not needed).');
      return;
    }
    if (widget.withReason && _lines.any((l) => l.reason.isEmpty)) {
      await messageDialog(context, widget.title, 'Choose a reason for every SKU.');
      return;
    }
    setState(() => _saving = true);
    final future = widget.send(context.read<CallState>(), _before, _lines);
    final result = future == null ? null : await future;
    if (!mounted) return;
    setState(() => _saving = false);
    final String message;
    if (result == null) {
      message = 'Nothing changed.';
    } else if (result.queued) {
      message = 'No connection -- saved and will be sent automatically.';
    } else if (result.envelope.isSuccess) {
      message = '${widget.title} saved.';
    } else {
      await messageDialog(context, widget.title, 'Not accepted: ${result.envelope.message}');
      return;
    }
    await messageDialog(context, widget.title, message);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final units = _lines.fold<int>(0, (s, l) => s + l.quantity);
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: widget.title,
            subtitle: '${widget.ctx.text('outlet_name')} · ${widget.ctx.customerNumber}',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                if (_lines.isEmpty) SfaCard(child: Text(widget.emptyText, style: AppText.caption)),
                for (final line in _lines) ...[
                  SfaCard(
                    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(line.description, style: AppText.strong),
                                  const SizedBox(height: 3),
                                  Text('SAP ${line.sapNumber.replaceFirst(RegExp(r'^0+'), '')} · ${line.caseConfig}',
                                      style: AppText.caption),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                              onPressed: () => setState(() => _lines.remove(line)),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            if (widget.withReason)
                              Expanded(
                                child: DropdownButton<String>(
                                  isExpanded: true,
                                  value: _reasons.contains(line.reason) ? line.reason : null,
                                  hint: const Text('Reason'),
                                  items: [
                                    for (final r in _reasons) DropdownMenuItem(value: r, child: Text(r, overflow: TextOverflow.ellipsis)),
                                  ],
                                  onChanged: (v) => setState(() => line.reason = v ?? ''),
                                ),
                              )
                            else
                              const Spacer(),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: QtyStepper(
                                value: line.quantity,
                                fieldKey: Key('stockQty-${line.sapNumber}'),
                                onChanged: (q) => setState(() => line.quantity = q),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                OutlinedButton.icon(
                  key: const Key('stockAddSku'),
                  onPressed: _add,
                  icon: const Icon(Icons.add),
                  label: Text(widget.empties ? 'Add empty SKU' : 'Add SKU'),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: Row(
          children: [
            Expanded(child: Text('${_lines.length} SKUs · $units units', style: AppText.caption)),
            FilledButton(
              key: const Key('stockSave'),
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving...' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
