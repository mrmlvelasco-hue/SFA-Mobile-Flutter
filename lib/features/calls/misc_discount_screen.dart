import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';
import 'call_rules.dart';
import 'call_state.dart';
import 'order_draft.dart';
import 'order_summary_screen.dart';
import 'promo_rules.dart';

/// Misc Discount -- pick-up discount (Pick Up orders), rebate claim and promos per SKU (the RN
/// app's MiscDiscountScreen; promo rules in promo_rules.dart).
class MiscDiscountScreen extends StatefulWidget {
  const MiscDiscountScreen({super.key, required this.ctx, required this.draft});
  final CallContext ctx;
  final OrderDraft draft;

  @override
  State<MiscDiscountScreen> createState() => _MiscDiscountScreenState();
}

class _MiscDiscountScreenState extends State<MiscDiscountScreen> {
  late final List<Rebate> _rebates;
  late final List<Map<String, dynamic>> _promos;
  late final Map<String, List<Map<String, dynamic>>> _linePromos;
  late final TextEditingController _claim;

  OrderDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    final data = context.read<MasterDataState>().data;
    _rebates = rebatesFor(data, widget.ctx.customerNumber);
    _promos = customerPromos(data, widget.ctx.customerNumber);
    _linePromos = {for (final l in _draft.lines) l.sapNumber: promosForLine(_promos, l)};
    // A promo chosen earlier is worked out again for the current quantity, or dropped when it
    // no longer applies.
    for (final l in _draft.lines) {
      final chosen = l.promo;
      if (chosen == null) continue;
      Map<String, dynamic>? match;
      for (final p in _linePromos[l.sapNumber] ?? const <Map<String, dynamic>>[]) {
        if ((p['program_code'] ?? '').toString() == chosen.code) match = p;
      }
      if (match == null) {
        l.promo = null;
        continue;
      }
      Map? free;
      for (final f in freeSkusOf(match)) {
        if ((f['sap_number'] ?? '').toString() == chosen.freeSap) free = f;
      }
      l.promo = applyPromo(match, l, freeSku: free);
    }
    if (_rebates.every((r) => r.number != _draft.rebateCode)) {
      _draft.rebateCode = '';
      _draft.rebateClaim = 0;
    }
    _claim = TextEditingController(text: _draft.rebateClaim == 0 ? '' : _draft.rebateClaim.toString());
    if (_draft.availablePickupDiscount == 0) _draft.pickupSelected = false;
  }

  @override
  void dispose() {
    _claim.dispose();
    super.dispose();
  }

  Rebate? get _selectedRebate {
    for (final r in _rebates) {
      if (r.number == _draft.rebateCode) return r;
    }
    return null;
  }

  bool get _rebateValid {
    final r = _selectedRebate;
    return r != null && OrderDraft.rebateClaimValid(_draft.rebateClaim, r.balance);
  }

  /// handleIsDisabled: Next needs a valid rebate claim unless the pick-up discount is chosen.
  bool get _canNext => _draft.pickupSelected || _rebateValid || _draft.lines.any((l) => l.promo != null);

  Future<void> _choosePromo(OrderLine line, Map<String, dynamic>? promo) async {
    if (promo == null) {
      setState(() => line.promo = null);
      return;
    }
    Map? free;
    final frees = freeSkusOf(promo);
    if (isFreeGoods(promo) && frees.length > 1) {
      free = await showModalBottomSheet<Map>(
        context: context,
        builder: (_) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Choose the free SKU', style: AppText.section)),
              for (final f in frees)
                ListTile(
                  title: Text((f['sku_desc'] ?? f['sap_number'] ?? '').toString()),
                  subtitle: Text('${f['free_quantity'] ?? 0} ${f['uom'] ?? ''} per set'),
                  onTap: () => Navigator.of(context).pop(f),
                ),
            ],
          ),
        ),
      );
      if (free == null) return;
    }
    setState(() => line.promo = applyPromo(promo, line, freeSku: free));
  }

  Future<void> _go({required bool skip}) async {
    if (skip) {
      _draft.pickupSelected = false;
      _draft.rebateCode = '';
      _draft.rebateClaim = 0;
      for (final l in _draft.lines) {
        l.promo = null;
      }
    } else if (_draft.rebateCode.isNotEmpty && !_rebateValid) {
      _draft.rebateCode = '';
      _draft.rebateClaim = 0;
    }
    _draft.discountsChosen = true;
    await context.read<CallState>().draftChanged();
    if (!mounted) return;
    await pushCallScreen(context, OrderSummaryScreen(ctx: widget.ctx, draft: _draft));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pickup = _draft.availablePickupDiscount;
    final rebate = _selectedRebate;
    Widget section(String title, String? note, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppText.section),
              const SizedBox(height: 8),
              SfaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (note != null) Text(note, style: AppText.caption),
                    ...children,
                  ],
                ),
              ),
            ],
          ),
        );
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Discounts',
            subtitle: '${widget.ctx.text('outlet_name')} · net gross ₱ ${numberWithDecimals(_draft.netGross)}',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                section(
                  'Pick-up discount',
                  _draft.orderType != OrderType.pickUp
                      ? 'Only for Pick up orders.'
                      : pickup == 0
                          ? 'No pick-up discount for these SKUs.'
                          : null,
                  [
                    if (_draft.orderType == OrderType.pickUp && pickup != 0)
                      CheckboxListTile(
                        key: const Key('pickupDiscount'),
                        contentPadding: EdgeInsets.zero,
                        value: _draft.pickupSelected,
                        title: Text('Apply ₱ ${numberWithDecimals(pickup)}', style: AppText.strong),
                        onChanged: (v) => setState(() => _draft.pickupSelected = v ?? false),
                      ),
                  ],
                ),
                section('Rebate', _rebates.isEmpty ? 'No rebate available for this customer.' : null, [
                  if (_rebates.isNotEmpty) ...[
                    LabeledField(
                      label: 'Rebate',
                      child: DropdownButtonFormField<String>(
                        key: const Key('rebateCode'),
                        isExpanded: true,
                        initialValue: _draft.rebateCode.isEmpty ? null : _draft.rebateCode,
                        decoration: const InputDecoration(isDense: true),
                        items: [
                          for (final r in _rebates)
                            DropdownMenuItem(
                                value: r.number, child: Text('${r.number} · balance ₱ ${numberWithDecimals(r.balance)}')),
                        ],
                        onChanged: (v) => setState(() => _draft.rebateCode = v ?? ''),
                      ),
                    ),
                    const SizedBox(height: 12),
                    LabeledField(
                      label: 'Amount to claim',
                      child: TextField(
                        key: const Key('rebateClaim'),
                        controller: _claim,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                        decoration: InputDecoration(
                          isDense: true,
                          prefixText: '₱ ',
                          errorText: rebate != null && _claim.text.isNotEmpty && !_rebateValid
                              ? 'More than 0 and not over the balance (₱ ${numberWithDecimals(rebate.balance)})'
                              : null,
                        ),
                        onChanged: (v) => setState(() => _draft.rebateClaim = jsParseFloat(v.replaceAll(',', ''))),
                      ),
                    ),
                  ],
                ]),
                section(
                  'Promos',
                  _linePromos.values.every((l) => l.isEmpty)
                      ? (_promos.isEmpty ? 'No promo for this customer.' : 'No SKU in this order reaches a promo yet.')
                      : 'One promo per SKU.',
                  [
                    for (final line in _draft.lines)
                      if ((_linePromos[line.sapNumber] ?? const []).isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text('${line.description} · ${line.quantity} ${line.unit}', style: AppText.strong),
                        for (final p in _linePromos[line.sapNumber]!)
                          CheckboxListTile(
                            key: Key('promo-${line.sapNumber}-${p['program_code']}'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: line.promo?.code == (p['program_code'] ?? '').toString(),
                            title: Text((p['promo_name'] ?? p['program_code'] ?? 'Promo').toString()),
                            subtitle: Text(line.promo?.code == (p['program_code'] ?? '').toString() && line.promo!.isFreeGoods
                                ? '${line.promo!.freeQuantity} free ${line.promo!.freeDescription}'
                                : promoBenefit(p, line)),
                            onChanged: (v) => _choosePromo(line, v == true ? p : null),
                          ),
                      ],
                    if (_draft.promoDiscount > 0) ...[
                      const SizedBox(height: 8),
                      Text('Promo discount ₱ ${numberWithDecimals(_draft.promoDiscount)}',
                          key: const Key('promoTotal'), style: AppText.strong),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(key: const Key('discountSkip'), onPressed: () => _go(skip: true), child: const Text('Skip')),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                key: const Key('discountNext'),
                onPressed: _canNext ? () => _go(skip: false) : null,
                child: const Text('Apply and review'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
