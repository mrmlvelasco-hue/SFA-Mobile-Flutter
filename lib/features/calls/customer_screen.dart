import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/location_service.dart';
import '../../core/photo_service.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import '../route_calls/route_call.dart';
import 'call_navigation.dart';
import 'call_rules.dart';
import 'call_state.dart';
import 'display_check_screen.dart';
import 'display_standard.dart';
import 'feedback_screen.dart';
import 'payment_collection.dart';
import 'stock_activities.dart';
import 'subsidiary_ledger_screen.dart';
import 'order_details_screen.dart';
import 'start_call_photo_screen.dart';
import 'order_management_screen.dart';
import 'outlet_inventory_screen.dart';

/// The customer's call -- the mockup's "Customer call" screen, with the RN app's Customer Master
/// Data fields, Start / Cancel / End Call and the call activities.
class CustomerScreen extends StatelessWidget {
  const CustomerScreen({super.key, required this.call});

  final RouteCall call;

  @override
  Widget build(BuildContext context) {
    final calls = context.watch<CallState>();
    final ctx = CallContext(call);
    final record = calls.record(call.customerNumber);
    final ongoing = calls.isOngoing(call.customerNumber);
    final completed = calls.isCompleted(call.customerNumber);
    final otherOngoing = calls.ongoingCustomer != null && calls.ongoingCustomer != call.customerNumber;

    final Widget bottom;
    if (ongoing) {
      bottom = Row(
        children: [
          if (calls.canCancel(call.customerNumber)) ...[
            Expanded(
              child: OutlinedButton(
                key: const Key('cancelCall'),
                onPressed: () => _cancel(context, calls),
                child: const Text('Cancel call'),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: 2,
            child: FilledButton(
              key: const Key('endCall'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.endCall),
              onPressed: () => _end(context, ctx, calls),
              child: const Text('End call'),
            ),
          ),
        ],
      );
    } else if (completed) {
      bottom = const NoteBanner(icon: Icons.check_circle_outline, tone: Tone.success, text: 'This call is done for today.');
    } else {
      bottom = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (otherOngoing) ...[
            const Text('Another call is ongoing. End it before starting this one.',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.danger, fontSize: 13)),
            const SizedBox(height: 10),
          ],
          FilledButton.icon(
            key: const Key('startCall'),
            onPressed: otherOngoing ? null : () => _start(context, ctx, calls),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start call'),
          ),
        ],
      );
    }

    return Scaffold(
      body: Column(
        children: [
          _Header(ctx: ctx, record: record),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                _Details(ctx: ctx),
                if (ongoing) ...[
                  const SizedBox(height: 16),
                  const Text('Call activities', style: AppText.section),
                  const SizedBox(height: 10),
                  _Activities(ctx: ctx, onOrders: () => _openOrders(context, ctx, calls)),
                ],
                if (record != null && (record.hasOrder || record.draftError != null)) ...[
                  const SizedBox(height: 16),
                  Text(record.orders.length > 1 ? 'Sales orders (${record.orders.length})' : 'Sales order',
                      style: AppText.section),
                  const SizedBox(height: 10),
                  if (record.draftError != null) ...[
                    _OrderStatusBanner(
                      tone: Tone.danger,
                      icon: Icons.error_outline,
                      title: 'Order not accepted -- open Sales order to fix and send again',
                      message: record.draftError,
                    ),
                    const SizedBox(height: 8),
                  ],
                  for (var i = 0; i < record.orders.length; i++) ...[
                    _OrderStatusBanner.forOrder(
                      record.orders[i],
                      number: record.orders.length > 1 ? i + 1 : null,
                      key: Key(i == record.orders.length - 1 ? 'viewOrder' : 'viewOrder-$i'),
                      onTap: () => pushCallScreen(
                          context,
                          OrderDetailsScreen(
                              record: record, order: record.orders[i], number: i + 1, outletName: call.outletName)),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(child: bottom),
    );
  }

  /// Start call: get a location fix (retry when it is not accurate enough), check the geofence
  /// by the LOCATION_* parameters, then start. With the geofence off the call can also start
  /// without a fix.
  Future<void> _start(BuildContext context, CallContext ctx, CallState calls) async {
    final params = context.read<MasterDataState>().parameters;
    final location = LocationService.instance;
    while (true) {
      if (!context.mounted) return;
      final result = await withProgress(context, 'Getting your location...',
          location.current(timeout: params.fixTimeout, maxAge: Duration.zero));
      if (!context.mounted) return;
      final fix = result.fix;
      if (fix == null) {
        if (params.geofenceEnabled) {
          await _locationProblem(context, result, canSkip: false);
          return;
        }
        final choice = await _locationProblem(context, result, canSkip: true);
        if (choice == _Retry.retry) continue;
        if (choice != _Retry.skip || !context.mounted) return;
        CapturedPhoto? photo;
        if (params.startCallPhotoRequired) {
          photo = await pushCallScreen<CapturedPhoto>(context, StartCallPhotoScreen(ctx: ctx));
          if (photo == null) return;
        }
        await calls.startCall(ctx.customerNumber, photo: photo, routeCall: ctx.raw);
        return;
      }
      if (fix.accuracyM > params.maxAccuracyM) {
        final retry = await confirmDialog(
          context,
          'Location not accurate enough',
          'Your location is accurate to about ${fix.accuracyM.round()} m (needs ${params.maxAccuracyM} m or better). '
              'Move to an open area and try again.',
          ok: 'Retry',
          cancel: params.geofenceEnabled ? 'Cancel' : 'Use anyway',
        );
        if (retry) continue;
        if (params.geofenceEnabled || !context.mounted) return;
      }
      final check = checkGeofence(
        fixLat: fix.lat,
        fixLng: fix.lng,
        routeCall: ctx.raw,
        enabled: params.geofenceEnabled,
        radiusM: params.geofenceRadiusM,
        allowNoCustomerGeo: params.geofenceAllowNoCustomerGeo,
      );
      if (!check.allowed) {
        if (!context.mounted) return;
        final retry = await confirmDialog(context, 'Outside the geofence', check.message ?? '', ok: 'Retry', cancel: 'Close');
        if (retry) continue;
        return;
      }
      CapturedPhoto? photo;
      if (params.startCallPhotoRequired) {
        if (!context.mounted) return;
        photo = await pushCallScreen<CapturedPhoto>(context, StartCallPhotoScreen(ctx: ctx));
        if (photo == null) return; // no photo, no call
      }
      await calls.startCall(ctx.customerNumber,
          fix: fix, isInsideGeo: check.inside, deviationM: check.distanceM, photo: photo, routeCall: ctx.raw);
      return;
    }
  }

  Future<_Retry> _locationProblem(BuildContext context, LocationResult result, {required bool canSkip}) async {
    final choice = await showDialog<_Retry>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Location needed'),
        content: Text(canSkip ? '${result.message}\n\nYou can also start the call without a location.' : result.message),
        actions: [
          if (result.needsSettings)
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop(_Retry.none);
                LocationService.instance.openSettings(result.problem!);
              },
              child: const Text('Open settings'),
            ),
          if (canSkip) TextButton(onPressed: () => Navigator.of(ctx).pop(_Retry.skip), child: const Text('Start without')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(_Retry.retry), child: const Text('Retry')),
        ],
      ),
    );
    return choice ?? _Retry.none;
  }

  Future<void> _openOrders(BuildContext context, CallContext ctx, CallState calls) async {
    final params = context.read<MasterDataState>().parameters;
    final record = calls.record(ctx.customerNumber);
    final blocked = calls.newOrderBlockedReason(ctx.customerNumber,
        multipleAllowed: params.multipleOrdersPerCall, maxPerCall: params.maxOrdersPerCall);
    if (blocked != null) {
      await messageDialog(context, 'Sales order', blocked);
      return;
    }
    if (record != null && record.hasOrder && record.draft == null) {
      final n = record.orders.length;
      if (!await confirmDialog(context, 'New sales order',
          'This call already has $n sales order${n == 1 ? '' : 's'}. Create another one?',
          ok: 'Create order')) {
        return;
      }
      if (!context.mounted) return;
    }
    if (outletInventoryRequired(ctx.raw) && !calls.outletInventoryDoneToday(ctx.customerNumber)) {
      await messageDialog(context, 'Outlet Inventory', 'Please do the Outlet Inventory first before adding orders.');
      return;
    }
    if (!context.mounted) return;
    await pushCallScreen(context, OrderManagementScreen(ctx: ctx));
  }

  Future<void> _cancel(BuildContext context, CallState calls) async {
    if (await confirmDialog(context, 'Cancel call', 'Are you sure you want to cancel this call?')) {
      await calls.cancelCall(call.customerNumber);
    }
  }

  Future<void> _end(BuildContext context, CallContext ctx, CallState calls) async {
    final record = calls.record(ctx.customerNumber);
    final masterData = context.read<MasterDataState>();
    final params = masterData.parameters;
    if (params.displayCheckEnabled &&
        params.displayCheckRequired &&
        displayStandardFor(masterData.displayStandards, ctx.raw) != null &&
        !(record?.displayCheckDone ?? false)) {
      await messageDialog(context, 'End call', 'Please do the Product display check first (photos of the display).');
      return;
    }
    if (!context.mounted) return;
    final withOrder = record?.hasOrder ?? false;
    if (!withOrder) {
      // As in the RN app: no order -> the no-order feedback, which ends the call.
      if (!await confirmDialog(context, 'End call', 'No order was sent for this call. Give the reason and end the call?',
          ok: 'Continue')) {
        return;
      }
      if (!context.mounted) return;
      final done = await pushCallScreen<bool>(context, FeedbackScreen(ctx: ctx));
      if (done == true && context.mounted) Navigator.of(context).pop();
      return;
    }
    if (!await confirmDialog(context, 'End call', 'End the call with ${ctx.text('outlet_name')}?')) return;
    if (!context.mounted) return;
    final endFix = await endOfCallFix(context);
    final result = await calls.endCall(ctx.raw, endFix: endFix);
    if (!context.mounted) return;
    if (result != null && !result.queued && !result.envelope.isSuccess) {
      await messageDialog(context, 'End call', 'The server did not accept the end of call: ${result.envelope.message}');
    } else if (result != null && result.queued) {
      await messageDialog(context, 'End call', 'No connection -- the end of call is saved and will be sent automatically.');
    }
    if (context.mounted) Navigator.of(context).pop();
  }
}

/// Navy header: back, outlet, code · stop · route, then call time and geofence tiles.
class _Header extends StatelessWidget {
  const _Header({required this.ctx, required this.record});
  final CallContext ctx;
  final CallRecord? record;

  @override
  Widget build(BuildContext context) {
    final call = ctx.call;
    final stop = call.isScheduled ? 'Stop ${call.sequence.toInt().toString().padLeft(2, '0')}' : 'Unscheduled';
    final route = ctx.text('sales_route');
    return NavyHeader(
      padding: const EdgeInsets.fromLTRB(8, 4, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Back to route',
                icon: const Icon(Icons.chevron_left, color: Colors.white, size: 28),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(call.outletName,
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.display(20, color: Colors.white)),
                    const SizedBox(height: 2),
                    Text([call.customerNumber, stop, if (route.isNotEmpty) 'Route $route'].join(' · '),
                        style: const TextStyle(fontSize: 13, color: AppColors.onNavyMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                Expanded(child: _HeaderTile(label: 'Call time', child: _CallTimer(record: record))),
                const SizedBox(width: 10),
                Expanded(child: _HeaderTile(label: 'Geofence', child: _GeofenceText(ctx: ctx, record: record))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderTile extends StatelessWidget {
  const _HeaderTile({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: AppColors.navyRaised, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.onNavyMuted)),
          const SizedBox(height: 2),
          child,
        ],
      ),
    );
  }
}

enum _Retry { retry, skip, none }

/// Inside / Outside with the distance recorded at Start call; before the call, the distance from
/// the last known fix when there is one.
class _GeofenceText extends StatelessWidget {
  const _GeofenceText({required this.ctx, required this.record});
  final CallContext ctx;
  final CallRecord? record;

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onNavyMuted);
    final params = context.watch<MasterDataState>().parameters;
    final geo = customerGeo(ctx.raw);
    if (geo == null) return const Text('No saved location', style: muted);
    final r = record;
    bool? inside;
    double? distance;
    if (r != null) {
      inside = r.isInsideGeo;
      distance = r.deviationM;
    } else {
      final last = LocationService.instance.lastFix;
      if (last != null) {
        distance = sphericalLawOfCosinesDistance(last.lat, last.lng, geo.lat, geo.lng);
        inside = distance <= params.geofenceRadiusM;
      }
    }
    if (inside == null || distance == null) {
      return Text(r == null ? 'Checked at Start call' : 'Not checked (no location)', style: muted);
    }
    return Row(
      children: [
        Icon(inside ? Icons.check : Icons.close, size: 16, color: inside ? AppColors.successOnNavy : AppColors.accent),
        const SizedBox(width: 6),
        Flexible(
          child: Text('${inside ? 'Inside' : 'Outside'} · ${formatDistance(distance)}',
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: inside ? AppColors.successOnNavy : AppColors.accent)),
        ),
      ],
    );
  }
}

/// hh:mm:ss since Start Call, ticking while the call is ongoing.
class _CallTimer extends StatefulWidget {
  const _CallTimer({required this.record});
  final CallRecord? record;

  @override
  State<_CallTimer> createState() => _CallTimerState();
}

class _CallTimerState extends State<_CallTimer> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _CallTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final ticking = widget.record?.status == CallStatus.ongoing;
    if (ticking && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!ticking) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    final start = r == null ? null : DateTime.tryParse(r.startTime);
    if (start == null) {
      return const Text('Not started',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onNavyMuted));
    }
    final end = r!.endTime == null ? DateTime.now() : (DateTime.tryParse(r.endTime!) ?? DateTime.now());
    final d = end.difference(start);
    String two(int n) => n.toString().padLeft(2, '0');
    final text = '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return Text(d.isNegative ? '00:00:00' : text, style: AppText.display(18, color: Colors.white));
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.ctx});
  final CallContext ctx;

  @override
  Widget build(BuildContext context) {
    String money(String key) {
      final v = asNum(ctx.raw[key]);
      return v == null ? '-' : '₱ ${numberWithDecimals(v)}';
    }

    String or(String key) => ctx.text(key).isEmpty ? '-' : ctx.text(key);
    final balance = asNum(ctx.raw['credit_balance']) ?? 0;
    final main = <(String, String, Color?)>[
      ('Owner', or('owner_name'), null),
      ('Contact no.', or('contact_number'), null),
      ('Payment term', or('credit_term'), null),
      ('Payment type', or('payment_type'), null),
      ('Credit limit', money('credit_limit'), null),
      ('Balance', money('credit_balance'), balance <= 0 ? AppColors.danger : null),
    ];
    final more = <(String, String)>[
      ('Address', or('address')),
      ('Price zone', or('price_zone')),
      ('Channel', or('channel_desc')),
      ('Sub-channel', or('subchannel_desc')),
      ('Distribution type', or('distribution_type_desc')),
      ('Account status', or('account_status_desc')),
    ];
    final stockNote = context.watch<MasterDataState>().dcInventoryError;

    Widget field(String label, String value, [Color? color]) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppText.small),
            const SizedBox(height: 2),
            Text(value, style: AppText.strong.copyWith(color: color)),
          ],
        );

    return SfaCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < main.length; i += 2) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: field(main[i].$1, main[i].$2, main[i].$3)),
                const SizedBox(width: 16),
                Expanded(child: field(main[i + 1].$1, main[i + 1].$2, main[i + 1].$3)),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: const Key('customerMoreDetails'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 12),
              title: const Text('More details',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (label, value) in more)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: field(label, value)),
                if (stockNote != null)
                  Text('DC stock not loaded: $stockNote', style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The 3-column grid of call activities.
class _Activities extends StatelessWidget {
  const _Activities({required this.ctx, required this.onOrders});
  final CallContext ctx;
  final VoidCallback onOrders;

  @override
  Widget build(BuildContext context) {
    final calls = context.watch<CallState>();
    final inventoryDone = calls.outletInventoryDoneToday(ctx.customerNumber);
    final record = calls.record(ctx.customerNumber);
    final orderCount = record?.orders.length ?? 0;
    final tiles = <_Activity>[
      _Activity('SO', orderCount > 1 ? 'Sales order ($orderCount)' : 'Sales order', onOrders,
          key: const Key('menuOrderManagement'), done: orderCount > 0),
      _Activity('OI', 'Outlet inventory', () => pushCallScreen(context, OutletInventoryScreen(ctx: ctx)),
          key: const Key('menuOutletInventory'), done: inventoryDone),
      if (context.watch<MasterDataState>().parameters.displayCheckEnabled)
        _Activity('PD', 'Product display', () => _openDisplay(context, ctx, record),
            key: const Key('menuProductDisplay'), done: record?.displayCheckDone ?? false),
      _Activity('PC', 'Payment collection', () => pushCallScreen(context, PaymentCollectionScreen(ctx: ctx)),
          key: const Key('menuPayment'), done: calls.activityDone(ctx.customerNumber, CallActivity.payment)),
      _Activity('EP', 'Empties pullout', () => pushCallScreen(context, EmptiesPulloutScreen(ctx: ctx)),
          key: const Key('menuEmpties'), done: calls.activityDone(ctx.customerNumber, CallActivity.empties)),
      _Activity('SR', 'Sales return', () => pushCallScreen(context, SalesReturnScreen(ctx: ctx)),
          key: const Key('menuSalesReturn'), done: calls.activityDone(ctx.customerNumber, CallActivity.salesReturn)),
      _Activity('SL', 'Subsidiary ledger', () => pushCallScreen(context, SubsidiaryLedgerScreen(ctx: ctx)),
          key: const Key('menuLedger')),
    ];
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 3) ...[
          Row(
            children: [
              for (var j = i; j < i + 3; j++) ...[
                if (j > i) const SizedBox(width: 10),
                Expanded(child: j < tiles.length ? tiles[j] : const SizedBox()),
              ],
            ],
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

Future<void> _openDisplay(BuildContext context, CallContext ctx, CallRecord? record) async {
  if (record?.displayCheckDone ?? false) {
    final score = record!.displayScore;
    await messageDialog(context, 'Product display',
        'The display check was sent${score == null ? '' : ' (checklist ${score.round()}%)'}. It is reviewed in the portal.');
    return;
  }
  await pushCallScreen<bool>(context, DisplayCheckScreen(ctx: ctx));
}

class _Activity extends StatelessWidget {
  const _Activity(this.tag, this.label, this.onTap, {super.key, this.done = false});
  final String tag;
  final String label;
  final VoidCallback onTap;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return SfaCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      // At least 78 high (badge 36 + gap 8 + two lines of 12px text); grows with larger system fonts.
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 78),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                TagBadge(tag),
                if (done)
                  const Positioned(
                    right: -6,
                    top: -6,
                    child: Icon(Icons.check_circle, size: 18, color: AppColors.success, semanticLabel: 'Done'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.25)),
          ],
        ),
      ),
    );
  }
}

class _OrderStatusBanner extends StatelessWidget {
  const _OrderStatusBanner({super.key, required this.tone, required this.icon, required this.title, this.message,
      this.sapNumber, this.onTap});

  factory _OrderStatusBanner.forOrder(SalesOrder order, {Key? key, int? number, VoidCallback? onTap}) {
    final label = number == null ? 'Order' : 'Order $number';
    final total = '₱ ${numberWithDecimals(order.draft.totalEstimated)}';
    final (tone, icon, title) = switch (order.status) {
      OrderStatus.queued => (Tone.warning, Icons.schedule, '$label saved, waiting for connection · $total'),
      OrderStatus.failed => (Tone.danger, Icons.error_outline, '$label not accepted'),
      _ => (Tone.success, Icons.check_circle_outline, '$label sent · $total'),
    };
    // With the number shown on its own line, repeating it in the message is noise.
    final message = order.isInSap ? null : order.message;
    return _OrderStatusBanner(key: key, tone: tone, icon: icon, title: title, message: message,
        sapNumber: order.sapNumber, onTap: onTap);
  }

  final Tone tone;
  final IconData icon;
  final String title;
  final String? message;

  /// The SAP sales document number, shown on its own line: it is what the outlet asks for.
  final String? sapNumber;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: tone.background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: tone.foreground),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tone.foreground)),
                    if ((message ?? '').isNotEmpty) Text(message!, style: TextStyle(fontSize: 12, color: tone.foreground)),
                    if ((sapNumber ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('SAP order $sapNumber',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700, color: tone.foreground, letterSpacing: .3)),
                      ),
                  ],
                ),
              ),
              if (onTap != null) Icon(Icons.chevron_right, size: 20, color: tone.foreground),
            ],
          ),
        ),
      ),
    );
  }
}
