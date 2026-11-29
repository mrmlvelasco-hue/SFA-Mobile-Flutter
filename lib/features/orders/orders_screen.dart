import 'dart:async';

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
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  @override
  void initState() {
    super.initState();
    // An order submitted while SAP was unreachable gets its document number only once the office
    // pushes it from the portal. Ask on open so the number appears without the salesperson
    // having to do anything; with nothing waiting this makes no request at all.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(context.read<CallState>().refreshSapNumbers());
    });
  }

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

    // One tile per sent order, plus orders still being taken (or refused by the server).
    final entries = <_Entry>[];
    for (final r in calls.calls.values) {
      for (var i = 0; i < r.orders.length; i++) {
        entries.add(_Entry(r, r.orders[i], i + 1));
      }
      if (r.draftError != null || (r.draft?.lines.isNotEmpty ?? false)) entries.add(_Entry(r, null, null));
    }
    final sent = entries.where((e) => e.order != null).toList();
    final total = sent.fold<num>(0, (s, e) => s + e.order!.draft.totalEstimated);
    final earlier = routes.calls
        .where((c) => routes.isDone(c.customerNumber) && !calls.calls.containsKey(c.customerNumber))
        .toList();

    return Column(
      children: [
        PageHeader(
          title: 'Orders',
          subtitle: "Today's orders · ${sent.length} taken · ₱ ${numberWithDecimals(total)}",
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => context.read<CallState>().refreshSapNumbers(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              children: [
                if (entries.isEmpty && earlier.isEmpty)
                  const SfaCard(
                    child: Text('No orders yet today. Start a call from Route to take one.', style: AppText.caption),
                  ),
                for (final e in entries) ...[
                  _OrderTile(entry: e, call: callOf(e.record.customerNumber)),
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
        ),
      ],
    );
  }
}

class _Entry {
  _Entry(this.record, this.order, this.number);
  final CallRecord record;

  /// null: the order being taken in [record].
  final SalesOrder? order;
  final int? number;
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.entry, required this.call});
  final _Entry entry;
  final RouteCall? call;

  @override
  Widget build(BuildContext context) {
    final record = entry.record;
    final order = entry.order;
    final draft = order?.draft ?? record.draft;
    final orderStatus = order?.status ?? (record.draftError != null ? OrderStatus.failed : OrderStatus.none);
    final message = order?.message ?? record.draftError;
    final (status, tone) = switch (orderStatus) {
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
    final name = call?.outletName ?? record.customerNumber;
    final title = record.orders.length > 1 && entry.number != null ? '$name · Order ${entry.number}' : name;
    return SfaCard(
      key: Key(order == null ? 'order-${record.customerNumber}-draft' : 'order-${record.customerNumber}-${entry.number}'),
      onTap: () => order != null || record.draftError != null
          ? pushCallScreen(context,
              OrderDetailsScreen(record: record, order: order, number: entry.number, outletName: name))
          : (call == null ? null : pushCallScreen(context, CustomerScreen(call: call!), name: customerRouteName)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: AppText.strong, maxLines: 1, overflow: TextOverflow.ellipsis)),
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
          if (order?.isInSap ?? false) ...[
            const SizedBox(height: 6),
            Text('SAP order ${order!.sapNumber}',
                style: AppText.caption.copyWith(color: Tone.success.foreground, fontWeight: FontWeight.w700)),
          ],
          if (orderStatus == OrderStatus.failed && (message ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(message!, style: AppText.caption.copyWith(color: Tone.danger.foreground)),
          ],
        ],
      ),
    );
  }
}
