import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import '../calls/call_navigation.dart';
import '../calls/call_state.dart';
import '../calls/customer_screen.dart';
import '../calls/order_details_screen.dart';
import '../calls/order_draft.dart';
import '../route_calls/route_call.dart';
import '../route_calls/route_call_state.dart';

/// Today's orders taken on this phone -- sent, waiting for a connection, not accepted, or still
/// being taken -- and the customers whose order already reached the server. Tapping one opens
/// the customer's call.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final calls = context.watch<CallState>();
    final routes = context.watch<RouteCallState>();
    RouteCall? callOf(String customer) {
      for (final c in routes.calls) {
        if (c.customerNumber == customer) return c;
      }
      return null;
    }

    final mine = calls.calls.values.where((r) => r.orderStatus != OrderStatus.none || (r.draft?.lines.isNotEmpty ?? false)).toList();
    final total = mine.where((r) => r.hasOrder).fold<num>(0, (s, r) => s + (r.draft?.totalEstimated ?? 0));
    final earlier = routes.calls
        .where((c) => routes.isDone(c.customerNumber) && !calls.calls.containsKey(c.customerNumber))
        .toList();

    return Column(
      children: [
        PageHeader(
          title: 'Orders',
          subtitle: "Today's orders · ${mine.where((r) => r.hasOrder).length} taken · ₱ ${numberWithDecimals(total)}",
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              if (mine.isEmpty && earlier.isEmpty)
                const SfaCard(
                  child: Text('No orders yet today. Start a call from Route to take one.', style: AppText.caption),
                ),
              for (final r in mine) ...[
                _OrderTile(record: r, call: callOf(r.customerNumber)),
                const SizedBox(height: 10),
              ],
              if (earlier.isNotEmpty) ...[
                const SizedBox(height: 6),
                const Text('Already on the server', style: AppText.section),
                const SizedBox(height: 10),
                for (final c in earlier) ...[
                  SfaCard(
                    onTap: () => pushCallScreen(context, CustomerScreen(call: c), name: customerRouteName),
                    child: Row(
                      children: [
                        const TagBadge('SO'),
                        const SizedBox(width: 12),
                        Expanded(child: Text(c.outletName, style: AppText.strong)),
                        const StatusPill('Ordered', tone: Tone.success),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.record, required this.call});
  final CallRecord record;
  final RouteCall? call;

  @override
  Widget build(BuildContext context) {
    final draft = record.draft;
    final (status, tone) = switch (record.orderStatus) {
      OrderStatus.submitted => ('Sent', Tone.success),
      OrderStatus.queued => ('Waiting to sync', Tone.warning),
      OrderStatus.failed => ('Not accepted', Tone.danger),
      OrderStatus.none => ('Being taken', Tone.info),
    };
    final lines = draft?.lines ?? const [];
    final cases = lines.fold<int>(0, (s, l) => s + l.quantity);
    final meta = [
      '$cases cs · ${lines.length} SKU${lines.length == 1 ? '' : 's'}',
      if (draft?.deliveryDate != null) '${draft!.orderType.label} ${DateFormat('EEE, d MMM').format(draft.deliveryDate!)}',
    ].join(' · ');
    return SfaCard(
      key: Key('order-${record.customerNumber}'),
      onTap: () => record.hasOrder || record.orderStatus == OrderStatus.failed
          ? pushCallScreen(context,
              OrderDetailsScreen(record: record, outletName: call?.outletName ?? record.customerNumber))
          : (call == null ? null : pushCallScreen(context, CustomerScreen(call: call!), name: customerRouteName)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(call?.outletName ?? record.customerNumber,
                    style: AppText.strong, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              StatusPill(status, tone: tone),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Text(meta, style: AppText.caption)),
              Text('₱ ${numberWithDecimals(draft?.totalEstimated ?? 0)}', style: AppText.display(15)),
            ],
          ),
          if (record.orderStatus == OrderStatus.failed && (record.orderMessage ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(record.orderMessage!, style: AppText.caption.copyWith(color: Tone.danger.foreground)),
          ],
        ],
      ),
    );
  }
}
