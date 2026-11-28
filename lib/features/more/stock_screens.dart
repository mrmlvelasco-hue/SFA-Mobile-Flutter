import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/online_api.dart';
import '../../core/ui.dart';
import '../auth/auth_state.dart';
import '../master_data/master_data_state.dart';
import 'online_view.dart';
import 'order_status_screen.dart' show listOf;

/// DC Inventory -- real-time stock per distribution center (materials-inventory-sap), as kept
/// on the phone after the download; Refresh fetches it again.
class DcInventoryScreen extends StatefulWidget {
  const DcInventoryScreen({super.key});

  @override
  State<DcInventoryScreen> createState() => _DcInventoryScreenState();
}

class _DcInventoryScreenState extends State<DcInventoryScreen> {
  String? _office;
  String _query = '';
  bool _refreshing = false;

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    final md = context.read<MasterDataState>();
    try {
      await md.refreshDcInventory();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _refreshing = false);
    if (md.dcInventoryError != null) await _snack('Could not refresh: ${md.dcInventoryError}');
  }

  Future<void> _snack(String m) async => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final md = context.watch<MasterDataState>();
    final offices = md.dcInventory.keys.toList()..sort();
    final office = offices.contains(_office) ? _office : (offices.isEmpty ? null : offices.first);
    final items = office == null
        ? const <Map>[]
        : (md.dcInventory[office] as List? ?? const []).whereType<Map>().where((m) {
            final d = (m['sku_desc'] ?? '').toString().toLowerCase();
            return _query.isEmpty || d.contains(_query.toLowerCase());
          }).toList();
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'DC inventory',
            subtitle: 'Stock per distribution center',
            onBack: () => Navigator.of(context).maybePop(),
            trailing: IconButton(
              key: const Key('dcRefresh'),
              tooltip: 'Refresh',
              onPressed: _refreshing ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Column(
              children: [
                if (offices.length > 1)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final o in offices) ...[
                        FilterPill(label: o, selected: o == office, onTap: () => setState(() => _office = o)),
                        const SizedBox(width: 8),
                      ],
                    ]),
                  ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(hintText: 'Search SKU', prefixIcon: Icon(Icons.search), isDense: true),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                if (md.dcInventoryError != null && md.dcInventory.isEmpty)
                  SfaCard(child: Text('Stock was not loaded: ${md.dcInventoryError}. Tap Refresh.', style: AppText.caption)),
                if (office != null && items.isEmpty) const SfaCard(child: Text('No SKU found.', style: AppText.caption)),
                for (final m in items) ...[
                  SfaCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text((m['sku_desc'] ?? '').toString(), style: AppText.strong),
                              Text('SAP ${(m['sap_number'] ?? '').toString().replaceFirst(RegExp(r'^0+'), '')}',
                                  style: AppText.caption),
                            ],
                          ),
                        ),
                        _StockPill(jsParseInt(m['net_inventory'])),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StockPill extends StatelessWidget {
  const _StockPill(this.qty);
  final int qty;

  @override
  Widget build(BuildContext context) =>
      StatusPill('$qty cs', tone: qty <= 0 ? Tone.danger : (qty < 20 ? Tone.warning : Tone.success));
}

/// Floor Stock Inventory -- warehouse stock with today's reserved (ordered) quantities
/// (floor-stock-inventory, online), as the RN FloorStockInventory screen.
class FloorStockScreen extends StatefulWidget {
  const FloorStockScreen({super.key});

  @override
  State<FloorStockScreen> createState() => _FloorStockScreenState();
}

class _FloorStockScreenState extends State<FloorStockScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final employeeId = context.read<AuthState>().user?.employeeId ?? '';
    return Scaffold(
      body: Column(
        children: [
          PageHeader(title: 'Floor stock inventory', subtitle: 'Stock, reserved today and available', onBack: () => Navigator.of(context).maybePop()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: TextField(
              decoration: const InputDecoration(hintText: 'Search SKU or brand', prefixIcon: Icon(Icons.search), isDense: true),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: OnlineView(
              emptyText: 'No stock found for your sales offices.',
              load: () => OnlineApi.instance.get('/api/v1/floor-stock-inventory', {'employee_id': employeeId}),
              builder: (context, data) {
                final rows = listOf(data).where((m) {
                  if (_query.isEmpty) return true;
                  return '${m['sku_desc']} ${m['brand']}'.toLowerCase().contains(_query);
                }).toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    if (rows.isEmpty) const SfaCard(child: Text('No SKU found.', style: AppText.caption)),
                    for (final m in rows) ...[
                      SfaCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text((m['sku_desc'] ?? '').toString(), style: AppText.strong)),
                                _StockPill(jsParseInt(m['net_inventory'])),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                (m['sales_office_desc'] ?? m['sales_office'] ?? '').toString(),
                                if ((m['brand'] ?? '').toString().isNotEmpty) m['brand'].toString(),
                                'reserved ${jsParseInt(m['reserved'])}',
                                'total ${jsParseInt(m['total_inventory'])}',
                              ].join(' · '),
                              style: AppText.caption,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
