import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/online_api.dart';
import '../../core/ui.dart';
import '../auth/auth_state.dart';
import 'online_view.dart';

/// A list from a GET answer: `data` itself, or `data.data` (endpoints that return {"data": [...]}).
List<Map> listOf(dynamic data, [String? key]) {
  var v = data;
  if (key != null && v is Map) v = v[key];
  if (v is Map && v['data'] is List) v = v['data'];
  return v is List ? v.whereType<Map>().toList() : const [];
}

Tone orderStatusTone(String status) {
  final s = status.toLowerCase();
  if (s.contains('deliver') || s.contains('complete') || s.contains('billed') || s.contains('invoic')) return Tone.success;
  if (s.contains('cancel') || s.contains('reject') || s.contains('block') || s.contains('fail')) return Tone.danger;
  if (s.contains('pending') || s.contains('queue') || s.contains('approval') || s.contains('hold')) return Tone.warning;
  return Tone.info;
}

/// Order Status -- the agent's orders of the last 7 days and their SAP status (order/list-status,
/// online), as the RN OrderStatus screen; search by outlet, filter by status.
class OrderStatusScreen extends StatefulWidget {
  const OrderStatusScreen({super.key});

  @override
  State<OrderStatusScreen> createState() => _OrderStatusScreenState();
}

class _OrderStatusScreenState extends State<OrderStatusScreen> {
  final _view = GlobalKey<OnlineViewState>();
  String _search = '';
  int _page = 1;

  @override
  Widget build(BuildContext context) {
    final employeeId = context.read<AuthState>().user?.employeeId ?? '';
    return Scaffold(
      body: Column(
        children: [
          PageHeader(title: 'Order status', subtitle: 'Your orders of the last 7 days', onBack: () => Navigator.of(context).maybePop()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: TextField(
              decoration: const InputDecoration(hintText: 'Search outlet', prefixIcon: Icon(Icons.search), isDense: true),
              onSubmitted: (v) {
                _search = v.trim();
                _page = 1;
                _view.currentState?.reload();
              },
            ),
          ),
          Expanded(
            child: OnlineView(
              key: _view,
              emptyText: 'No orders in the last 7 days.',
              load: () => OnlineApi.instance.post('/api/v1/order/list-status', {
                'employee_id': employeeId,
                'page': _page,
                if (_search.isNotEmpty) 'name': _search,
              }),
              builder: (context, data) {
                final rows = listOf(data, 'order_list');
                final lastPage = data is Map ? jsParseInt(data['last_page']) : 1;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  children: [
                    for (final r in rows) ...[
                      _OrderStatusTile(row: r),
                      const SizedBox(height: 10),
                    ],
                    if (lastPage > 1)
                      Row(
                        children: [
                          TextButton(
                              onPressed: _page > 1
                                  ? () {
                                      _page--;
                                      _view.currentState?.reload();
                                    }
                                  : null,
                              child: const Text('Previous')),
                          Expanded(child: Text('Page $_page of $lastPage', textAlign: TextAlign.center, style: AppText.caption)),
                          TextButton(
                              onPressed: _page < lastPage
                                  ? () {
                                      _page++;
                                      _view.currentState?.reload();
                                    }
                                  : null,
                              child: const Text('Next')),
                        ],
                      ),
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

class _OrderStatusTile extends StatelessWidget {
  const _OrderStatusTile({required this.row});
  final Map row;

  @override
  Widget build(BuildContext context) {
    final status = (row['order_status'] ?? row['status'] ?? '').toString();
    final so = (row['sales_order_number'] ?? '').toString();
    return SfaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text((row['outlet_name'] ?? row['owner_name'] ?? row['customer_number'] ?? '').toString(),
                    style: AppText.strong, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              StatusPill(status.isEmpty ? 'Sent' : status, tone: orderStatusTone(status)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    (row['customer_number'] ?? '').toString(),
                    if (so.isNotEmpty) 'SO $so',
                    '${jsParseInt(row['quantity'])} cs',
                    if ((row['delivery_date'] ?? '').toString().isNotEmpty)
                      'deliver ${(row['delivery_date']).toString().split(' ').first}',
                  ].join(' · '),
                  style: AppText.caption,
                ),
              ),
              Text('₱ ${numberWithDecimals(asNum(row['total_amount']) ?? 0)}', style: AppText.display(15)),
            ],
          ),
          if ((row['order_date'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Ordered ${row['order_date'].toString().split('.').first}', style: AppText.small),
          ],
        ],
      ),
    );
  }
}
