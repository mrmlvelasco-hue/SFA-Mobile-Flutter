import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';
import 'order_draft.dart';
import 'sku_catalog.dart';

/// Add Order -- pick SKUs and quantities from the customer's price list, with the selected
/// distribution center's stock (the RN app's AddOrderScreen). Returns the chosen lines.
class AddOrderScreen extends StatefulWidget {
  const AddOrderScreen({super.key, required this.ctx, required this.draft});
  final CallContext ctx;
  final OrderDraft draft;

  @override
  State<AddOrderScreen> createState() => _AddOrderScreenState();
}

class _AddOrderScreenState extends State<AddOrderScreen> {
  late final List<Sku> _catalog;
  final Map<String, int> _picked = {};
  String _query = '';

  @override
  void initState() {
    super.initState();
    final masterData = context.read<MasterDataState>();
    final stock = stockByDescription(masterData.dcInventory, widget.draft.distributionCenter ?? '') ?? const {};
    _catalog = buildSkuCatalog(masterData.data, widget.ctx.customerNumber)
        .map((s) => s.withStock(stock[s.description] ?? 0))
        .toList();
    for (final l in widget.draft.lines) {
      _picked[l.sapNumber] = l.quantity;
    }
  }

  void _setQty(Sku sku, int qty) {
    setState(() {
      if (qty <= 0) {
        _picked.remove(sku.sapNumber);
      } else {
        _picked[sku.sapNumber] = qty;
      }
    });
  }

  Future<void> _done() async {
    final lines = [
      for (final sku in _catalog)
        if (_picked[sku.sapNumber] != null) OrderLine.fromSku(sku, _picked[sku.sapNumber]!),
    ];
    final short = lines.where((l) => l.isOutOfStock == '1').map((l) => l.description).toList();
    if (short.isNotEmpty &&
        !await confirmDialog(context, 'Out of stock',
            'Not enough stock in the Distribution Center for:\n\n${short.join('\n')}\n\nAdd them anyway?',
            ok: 'Add', cancel: 'Back')) {
      return;
    }
    if (mounted) Navigator.of(context).pop(lines);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _catalog.where((s) => matchesSkuSearch(s.description, _query)).toList();
    final picked = [for (final s in _catalog) if ((_picked[s.sapNumber] ?? 0) > 0) s];
    final cases = picked.fold<int>(0, (sum, s) => sum + _picked[s.sapNumber]!);
    final discounts = picked.fold<num>(0, (sum, s) => sum + s.discountTotal.abs() * _picked[s.sapNumber]!);
    final total = picked.fold<num>(0, (sum, s) => sum + s.wsp * _picked[s.sapNumber]!) - discounts;
    final date = widget.draft.deliveryDate;
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Add order',
            subtitle: [
              widget.ctx.text('outlet_name'),
              if (date != null) '${widget.draft.orderType.label} ${DateFormat('EEE, d MMM').format(date)}',
            ].join(' · '),
            onBack: () => Navigator.of(context).maybePop(),
            trailing: const StatusPill('Works offline'),
            bottom: LabeledField(
              label: 'Search SKU',
              child: TextField(
                key: const Key('skuSearch'),
                decoration: const InputDecoration(
                    hintText: 'Name', prefixIcon: Icon(Icons.search, color: AppColors.textSecondary), isDense: true),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? Center(child: Text('No SKU found', style: AppText.display(18, color: AppColors.textSecondary)))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _SkuTile(
                      key: ValueKey(shown[i].sapNumber),
                      sku: shown[i],
                      quantity: _picked[shown[i].sapNumber] ?? 0,
                      pickUp: widget.draft.orderType == OrderType.pickUp,
                      onChanged: (q) => _setQty(shown[i], q),
                    ),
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
                Expanded(
                  child: Text('$cases ${cases == 1 ? 'case' : 'cases'} · ${picked.length} SKU${picked.length == 1 ? '' : 's'}',
                      style: AppText.caption.copyWith(fontSize: 13)),
                ),
                Text('Discounts − ₱ ${numberWithDecimals(discounts)}', style: AppText.caption.copyWith(fontSize: 13)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Estimated total', style: AppText.caption),
                      Text('₱ ${numberWithDecimals(total)}', key: const Key('addOrderTotal'), style: AppText.display(24)),
                    ],
                  ),
                ),
                FilledButton(
                  key: const Key('addOrderDone'),
                  onPressed: _picked.isEmpty ? null : _done,
                  child: const Text('Add to order'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SkuTile extends StatelessWidget {
  const _SkuTile({super.key, required this.sku, required this.quantity, required this.pickUp, required this.onChanged});
  final Sku sku;
  final int quantity;
  final bool pickUp;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = sku;
    final q = quantity;
    final short = q > 0 && (s.netInventory == 0 || q > s.netInventory);
    final (note, tone) = short || s.netInventory == 0
        ? (s.netInventory == 0 ? 'Out of stock' : 'Only ${s.netInventory} in stock', Tone.warning)
        : s.discountTotal != 0
            ? ('Less ₱ ${numberWithDecimals(s.discountTotal.abs())}', Tone.success)
            : (pickUp && s.pickupDiscount != 0)
                ? ('Pick-up discount', Tone.info)
                : ('Stock ${s.netInventory}', Tone.neutral);
    return SfaCard(
      color: q > 0 ? AppColors.tint : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                    Text(s.description, style: AppText.strong),
                    const SizedBox(height: 3),
                    Text('SAP ${s.sapNumber.replaceFirst(RegExp(r'^0+'), '')} · ${s.unit} · Stock ${s.netInventory}',
                        style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text('₱ ${numberWithDecimals(s.wsp)}', style: AppText.display(14)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: Align(alignment: Alignment.centerLeft, child: StatusPill(note, tone: tone))),
              QtyStepper(value: q, fieldKey: Key('skuQty-${s.sapNumber}'), onChanged: onChanged),
            ],
          ),
        ],
      ),
    );
  }
}
