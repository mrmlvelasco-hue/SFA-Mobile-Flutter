import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/outbox.dart';
import '../../core/ui.dart';
import '../calls/call_navigation.dart';
import '../master_data/master_data_state.dart';
import '../route_calls/route_call_state.dart';

/// Sync center (mockup "Sync center"): what is waiting to upload -- orders, outlet inventory, end
/// calls saved while offline -- with Sync now, and what was downloaded for offline use, with a
/// fresh download of today's data.
class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final outbox = context.watch<Outbox>();
    final masterData = context.watch<MasterDataState>();
    final downloaded = masterData.downloadedAt;
    return Column(
      children: [
        PageHeader(
          title: 'Sync center',
          subtitle: downloaded == null
              ? 'Not downloaded yet'
              : 'Last full download ${_day(downloaded)}, ${DateFormat('h:mm a').format(downloaded)}',
          trailing: outbox.items.isEmpty
              ? const StatusPill('All sent', tone: Tone.success)
              : StatusPill('${outbox.items.length} waiting', tone: Tone.warning),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              Row(
                children: [
                  Expanded(child: Text('Waiting to upload · ${outbox.pendingCount}', style: AppText.section)),
                  FilledButton(
                    key: const Key('syncNow'),
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: outbox.pendingCount == 0 ? null : () => _syncNow(context, outbox),
                    child: const Text('Sync now'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (outbox.items.isEmpty)
                const SfaCard(
                  child: Text('Nothing waiting. Orders and calls saved offline appear here until they are sent.',
                      style: AppText.caption),
                ),
              for (final item in outbox.items) ...[
                _QueueTile(item: item),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 8),
              const Text('Downloaded for offline use', style: AppText.section),
              const SizedBox(height: 10),
              _Datasets(state: masterData),
              const SizedBox(height: 12),
              OutlinedButton(
                key: const Key('redownload'),
                onPressed: () => _redownload(context, masterData, outbox),
                child: const Text("Download today's data again"),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _day(DateTime d) {
    final now = DateTime.now();
    return d.year == now.year && d.month == now.month && d.day == now.day ? 'today' : DateFormat('MMM d').format(d);
  }

  Future<void> _syncNow(BuildContext context, Outbox outbox) async {
    final before = outbox.pendingCount;
    final sent = await outbox.flush();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(sent == before
          ? 'All sent.'
          : sent == 0
              ? 'Still no connection -- nothing was sent.'
              : 'Sent $sent of $before. The rest will be retried.'),
    ));
  }

  Future<void> _redownload(BuildContext context, MasterDataState masterData, Outbox outbox) async {
    final message = outbox.items.isEmpty
        ? "Download today's route, prices and stock again? This needs a connection."
        : 'Some transactions are still waiting to upload. They stay on the phone and are sent later. '
            "Download today's data again?";
    if (!await confirmDialog(context, 'Download again', message, ok: 'Download')) return;
    await masterData.download();
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({required this.item});
  final OutboxItem item;

  @override
  Widget build(BuildContext context) {
    final routes = context.watch<RouteCallState>();
    final body = item.body;
    var customer = (body['customer_number'] ?? '').toString();
    final data = body['customer_data'];
    if (customer.isEmpty && data is List && data.isNotEmpty && data.first is Map) {
      customer = ((data.first as Map)['customer_number'] ?? '').toString();
    }
    var outlet = customer;
    for (final c in routes.calls) {
      if (c.customerNumber == customer) {
        outlet = c.outletName;
        break;
      }
    }
    final amount = asNum(body['total_estimated_amount']);
    final tag = switch (item.kind) {
      'Order' => 'SO',
      'Outlet inventory' => 'OI',
      'End call' => 'EC',
      _ => item.kind.isEmpty ? '?' : item.kind.substring(0, 1).toUpperCase(),
    };
    final (status, tone) = item.failed
        ? ('Not accepted', Tone.danger)
        : item.attempts > 1
            ? ('Retry ${item.attempts - 1}', Tone.warning)
            : ('Queued', Tone.neutral);
    final meta = [
      if (amount != null) '₱ ${numberWithDecimals(amount)}',
      'saved ${DateFormat('h:mm a').format(item.createdAt)}',
    ].join(' · ');
    return SfaCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TagBadge(tag),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${item.kind} · $outlet', style: AppText.strong, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Text(meta, style: AppText.caption),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(status, tone: tone),
            ],
          ),
          if (item.failed) ...[
            const SizedBox(height: 8),
            Text(item.lastError ?? '', style: const TextStyle(fontSize: 12, color: AppColors.danger)),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => context.read<Outbox>().discard(item.id), child: const Text('Dismiss')),
            ),
          ],
        ],
      ),
    );
  }
}

class _Datasets extends StatelessWidget {
  const _Datasets({required this.state});
  final MasterDataState state;

  int _count(dynamic v) => v is List ? v.length : (v is Map ? v.length : 0);

  @override
  Widget build(BuildContext context) {
    final data = state.data;
    final routeCalls = data['route_calls'];
    final calls = _count(routeCalls is Map ? routeCalls['list'] : null);
    final fmt = NumberFormat.decimalPattern('en_US');
    final rows = <(String, String, bool)>[
      ('Route calls', '$calls customers', calls > 0),
      ('Pricing and discounts', '${fmt.format(_count(data['pricing']))} rows', _count(data['pricing']) > 0),
      ('Promos', '${_count(data['customer_promo'])} rows', true),
      ('Materials', '${_count(data['inventory'])} SKUs', _count(data['inventory']) > 0),
      ('Ship-to partners', '${_count(data['partners'])} rows', true),
      ('Rebates and pick-up discounts', '${_count(data['rebates']) + _count(data['pickUpDiscount'])} rows', true),
      ('Orders already sent', '${_count(data['order_details'])} rows', true),
      (
        'DC stock',
        state.dcInventoryError != null ? 'not loaded' : '${state.dcInventory.length} DC',
        state.dcInventoryError == null && state.dcInventory.isNotEmpty
      ),
    ];
    return SfaCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                border: i == rows.length - 1 ? null : const Border(bottom: BorderSide(color: AppColors.neutralBg)),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(rows[i].$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                  Text(rows[i].$2, style: AppText.caption),
                  const SizedBox(width: 10),
                  Icon(rows[i].$3 ? Icons.check : Icons.error_outline,
                      size: 18, color: rows[i].$3 ? AppColors.success : AppColors.warningFg,
                      semanticLabel: rows[i].$3 ? 'Downloaded' : 'Missing'),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
