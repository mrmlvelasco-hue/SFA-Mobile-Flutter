import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'add_order_screen.dart';
import 'call_navigation.dart';
import 'call_rules.dart';
import 'call_state.dart';
import 'misc_discount_screen.dart';
import 'order_draft.dart';
import 'sku_catalog.dart';

/// Sales order (the RN app's Order Management) -- ship-to, distribution center, delivery/pick-up, delivery date and the
/// ordered SKUs (the RN app's OrderManagementScreen). The order is saved on the phone as it's
/// edited, so leaving and coming back keeps it.
class OrderManagementScreen extends StatefulWidget {
  const OrderManagementScreen({super.key, required this.ctx});
  final CallContext ctx;

  @override
  State<OrderManagementScreen> createState() => _OrderManagementScreenState();
}

class _OrderManagementScreenState extends State<OrderManagementScreen> {
  late final OrderDraft _draft;
  late final List<ShipTo> _shipTos;
  late final List<Map<String, dynamic>> _offices;

  @override
  void initState() {
    super.initState();
    final data = context.read<MasterDataState>().data;
    _shipTos = shipTosFor(data, widget.ctx.customerNumber);
    if (_shipTos.isEmpty) {
      // No partner rows: the customer ships to itself.
      _shipTos.add(ShipTo(address: widget.ctx.text('address'), partnerNumber: widget.ctx.customerNumber));
    }
    _offices = salesOfficesOf(data);
    _draft = context.read<CallState>().draftFor(widget.ctx.customerNumber,
        routeCall: widget.ctx.raw, shipTos: _shipTos, salesOffices: _offices);
  }

  void _changed() {
    setState(() {});
    context.read<CallState>().draftChanged();
  }

  /// New DC: the ordered lines take that DC's stock.
  void _setDistributionCenter(String office) {
    _draft.distributionCenter = office;
    _draft.deliveringPlant = office;
    final stock = stockByDescription(context.read<MasterDataState>().dcInventory, office) ?? const {};
    for (final l in _draft.lines) {
      l.netInventory = stock[l.description] ?? 0;
    }
    _changed();
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.deliveryDate ?? OrderDraft.defaultDeliveryDate(today),
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 60)),
    );
    if (picked == null || !mounted) return;
    final warning = OrderDraft.deliveryDateWarning(picked, today);
    if (warning != null && !await confirmDialog(context, 'Delivery Date', warning, ok: 'Yes', cancel: 'No')) return;
    _draft.deliveryDate = picked;
    _changed();
  }

  Future<void> _addOrder() async {
    final masterData = context.read<MasterDataState>();
    final blocked = addOrderBlockedReason(widget.ctx.raw, _constants(masterData)['allowed_ocl'],
        creditCheckEnabled: masterData.parameters.creditCheckEnabled);
    if (blocked != null) {
      await messageDialog(context, 'Add Order', blocked);
      return;
    }
    final dc = _draft.distributionCenter;
    if (dc == null || dc.isEmpty) {
      await messageDialog(context, 'Add Order', 'Please select a Distribution Center first.');
      return;
    }
    if (stockByDescription(masterData.dcInventory, dc) == null && masterData.dcInventory.isEmpty) {
      // Stock wasn't loaded after the download (no connection then?): try once more now.
      try {
        await masterData.refreshDcInventory();
      } catch (_) {}
      if (!mounted) return;
    }
    if (stockByDescription(masterData.dcInventory, dc) == null) {
      await messageDialog(context, 'Add Order',
          'No available inventory in this Distribution Center. Please select another Distribution center');
      return;
    }
    if (!mounted) return;
    final added = await pushCallScreen<List<OrderLine>>(context, AddOrderScreen(ctx: widget.ctx, draft: _draft));
    if (added == null) return;
    // Add Order shows the whole order: SKUs set back to 0 there are taken off.
    _draft.lines.removeWhere((l) => !added.any((a) => a.sapNumber == l.sapNumber));
    _draft.addLines(added);
    _changed();
  }

  Map _constants(MasterDataState m) => m.data['constants'] is Map ? m.data['constants'] as Map : const {};

  Future<void> _next() async {
    if (!_draft.canProceed) {
      await messageDialog(context, 'Order Management', 'Please complete the ship-to, distribution center and add at least one SKU.');
      return;
    }
    await pushCallScreen(context, MiscDiscountScreen(ctx: widget.ctx, draft: _draft));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final currentShipTo = _shipTos.where((s) => s.address == _draft.shipToAddress).isEmpty ? null : _draft.shipToAddress;
    final officeIds = _offices.map((o) => (o['sap_officeId'] ?? '').toString()).toSet();
    final cases = _draft.lines.fold<int>(0, (s, l) => s + l.quantity);
    final discounts = _draft.lines.fold<num>(0, (s, l) => s + l.discountTotal.abs() * l.quantity);
    final date = _draft.deliveryDate;
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Sales order',
            subtitle: '${widget.ctx.text('outlet_name')} · ${widget.ctx.customerNumber}',
            onBack: () => Navigator.of(context).maybePop(),
            trailing: const StatusPill('Works offline'),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                const Text('Delivery details', style: AppText.section),
                const SizedBox(height: 8),
                SfaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LabeledField(
                        label: 'Ship to',
                        child: DropdownButtonFormField<String>(
                          key: const Key('shipTo'),
                          isExpanded: true,
                          initialValue: currentShipTo,
                          decoration: const InputDecoration(isDense: true),
                          items: [
                            for (final s in _shipTos)
                              DropdownMenuItem(value: s.address, child: Text(s.address, overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: (v) {
                            final s = _shipTos.firstWhere((s) => s.address == v);
                            _draft.shipToAddress = s.address;
                            _draft.shipToPartner = s.partnerNumber;
                            _changed();
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      LabeledField(
                        label: 'Distribution center',
                        child: DropdownButtonFormField<String>(
                          key: const Key('distributionCenter'),
                          isExpanded: true,
                          initialValue: officeIds.contains(_draft.distributionCenter) ? _draft.distributionCenter : null,
                          decoration: const InputDecoration(isDense: true),
                          items: [
                            for (final o in _offices)
                              DropdownMenuItem(
                                value: (o['sap_officeId'] ?? '').toString(),
                                child: Text('${o['sap_officeId']} · ${o['desc'] ?? ''}', overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) _setDistributionCenter(v);
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      SegmentedButton<OrderType>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: OrderType.delivery, label: Text('Delivery')),
                          ButtonSegment(value: OrderType.pickUp, label: Text('Pick up')),
                        ],
                        selected: {_draft.orderType},
                        onSelectionChanged: (s) {
                          _draft.orderType = s.first;
                          if (_draft.orderType == OrderType.delivery) _draft.pickupSelected = false;
                          _changed();
                        },
                      ),
                      const SizedBox(height: 12),
                      LabeledField(
                        label: _draft.orderType == OrderType.delivery ? 'Delivery date' : 'Pick-up date',
                        child: OutlinedButton.icon(
                          key: const Key('deliveryDate'),
                          style: OutlinedButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                          onPressed: _pickDate,
                          icon: const Icon(Icons.event, color: AppColors.primary),
                          label: Text(date == null ? 'Choose a date' : DateFormat('EEEE, d MMMM y').format(date)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: Text('Order items · ${_draft.lines.length}', style: AppText.section)),
                    FilledButton.icon(
                      key: const Key('addOrder'),
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                      onPressed: _addOrder,
                      icon: const Icon(Icons.add),
                      label: const Text('Add SKU'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_draft.lines.isEmpty)
                  const SfaCard(
                    child: Text('No items yet. Add the SKUs the customer orders.', style: AppText.caption),
                  ),
                for (final line in _draft.lines) ...[
                  _LineTile(
                    key: ValueKey(line.sapNumber),
                    line: line,
                    onChanged: _changed,
                    onRemove: () {
                      _draft.removeLine(line.sapNumber);
                      _changed();
                    },
                  ),
                  const SizedBox(height: 10),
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
                Expanded(
                  child: Text('$cases ${cases == 1 ? 'case' : 'cases'} · ${_draft.lines.length} SKU${_draft.lines.length == 1 ? '' : 's'}',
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
                      Text('₱ ${numberWithDecimals(_draft.listTotal)}', key: const Key('orderTotal'), style: AppText.display(24)),
                    ],
                  ),
                ),
                FilledButton(key: const Key('orderNext'), onPressed: _next, child: const Text('Review order')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({super.key, required this.line, required this.onChanged, required this.onRemove});
  final OrderLine line;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = line;
    final short = l.isOutOfStock == '1';
    return SfaCard(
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
                    Text(l.description, style: AppText.strong),
                    const SizedBox(height: 3),
                    Text(
                      'SAP ${l.sapNumber.replaceFirst(RegExp(r'^0+'), '')} · ${l.unit} · ₱ ${numberWithDecimals(l.wsp)}'
                      '${l.discountTotal != 0 ? ' less ₱ ${numberWithDecimals(l.discountTotal.abs())}' : ''}',
                      style: AppText.caption,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                onPressed: onRemove,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusPill(short ? 'Only ${l.netInventory} in stock' : 'Stock ${l.netInventory}',
                          tone: short ? Tone.warning : Tone.neutral),
                      const SizedBox(height: 6),
                      Text('₱ ${numberWithDecimals(l.listTotal)}', style: AppText.display(15)),
                    ],
                  ),
                ),
                QtyStepper(
                  value: l.quantity,
                  fieldKey: Key('lineQty-${l.sapNumber}'),
                  // 0 / empty while typing is ignored; the bin removes the line.
                  onChanged: (q) {
                    if (q > 0) {
                      l.quantity = q;
                      onChanged();
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
