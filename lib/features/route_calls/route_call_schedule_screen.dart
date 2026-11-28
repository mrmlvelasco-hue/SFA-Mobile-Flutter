import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/ui.dart';
import '../calls/call_navigation.dart';
import '../calls/call_state.dart';
import '../calls/customer_screen.dart';
import 'route_map_view.dart';
import 'route_call.dart';
import 'route_call_state.dart';

/// Today's customers to visit -- the RN app's RouteCallScheduleScreen.js.
///
/// Reads the downloaded master data, so it works offline (no refresh: the data is downloaded once
/// after login, as in the RN app).
///
/// Laid out as the mockup's "Route call schedule": search, Scheduled/Unscheduled (as in the RN
/// app), All/Pending/Done, and one card per customer with its status (Pending, In call, Ordered,
/// No order). Tapping a customer opens the call screen.
///
/// Not ported yet: the map of customer locations (needs a maps package + API key, deferred with
/// GPS).
class RouteCallScheduleScreen extends StatefulWidget {
  const RouteCallScheduleScreen({super.key});

  @override
  State<RouteCallScheduleScreen> createState() => _RouteCallScheduleScreenState();
}

enum _StatusFilter { all, pending, done }

class _RouteCallScheduleScreenState extends State<RouteCallScheduleScreen> {
  final _searchController = TextEditingController();
  _StatusFilter _status = _StatusFilter.all;
  bool _showMap = false;

  @override
  void initState() {
    super.initState();
    _searchController.text = context.read<RouteCallState>().search;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCustomer(RouteCall call) {
    pushCallScreen(context, CustomerScreen(call: call), name: customerRouteName);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<RouteCallState>();
    final calls = context.watch<CallState>();
    state.syncLocalCalls(
      ongoing: calls.calls.values.where((c) => c.status == CallStatus.ongoing).map((c) => c.customerNumber),
      done: calls.calls.values.where((c) => c.status == CallStatus.completed).map((c) => c.customerNumber),
    );
    final visible = state.visible;
    final doneCount = visible.where((c) => state.isDone(c.customerNumber)).length;
    final shown = switch (_status) {
      _StatusFilter.all => visible,
      _StatusFilter.pending => visible.where((c) => !state.isDone(c.customerNumber)).toList(),
      _StatusFilter.done => visible.where((c) => state.isDone(c.customerNumber)).toList(),
    };
    return Column(
      children: [
        PageHeader(
          title: 'Route call schedule',
          trailing: SizedBox(
            width: 44,
            height: 44,
            child: OutlinedButton(
              key: const Key('mapToggle'),
              style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 44),
                  foregroundColor: _showMap ? Colors.white : AppColors.primary,
                  backgroundColor: _showMap ? AppColors.primary : AppColors.surface,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: () => setState(() => _showMap = !_showMap),
              child: Icon(_showMap ? Icons.view_list : Icons.map_outlined,
                  semanticLabel: _showMap ? 'Show list' : 'Show map'),
            ),
          ),
          bottom: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LabeledField(
                label: 'Search outlet or customer code',
                child: TextField(
                  key: const Key('customerSearch'),
                  controller: _searchController,
                  onChanged: state.setSearch,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'e.g. store name or 1000002375',
                    prefixIcon: Icon(Icons.search, color: AppColors.textSecondary),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<RouteCallFilter>(
                key: const Key('scheduleFilter'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: RouteCallFilter.scheduled, label: Text('Scheduled')),
                  ButtonSegment(value: RouteCallFilter.unscheduled, label: Text('Unscheduled')),
                ],
                selected: {state.filter},
                onSelectionChanged: (v) => state.setFilter(v.first),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterPill(
                        key: const Key('statusAll'),
                        label: 'All ${visible.length}',
                        selected: _status == _StatusFilter.all,
                        onTap: () => setState(() => _status = _StatusFilter.all)),
                    const SizedBox(width: 8),
                    FilterPill(
                        key: const Key('statusPending'),
                        label: 'Pending ${visible.length - doneCount}',
                        selected: _status == _StatusFilter.pending,
                        onTap: () => setState(() => _status = _StatusFilter.pending)),
                    const SizedBox(width: 8),
                    FilterPill(
                        key: const Key('statusDone'),
                        label: 'Done $doneCount',
                        selected: _status == _StatusFilter.done,
                        onTap: () => setState(() => _status = _StatusFilter.done)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _showMap
              ? RouteMapView(
                  stops: [
                    for (final call in shown)
                      () {
                        final (status, tone) = _statusOf(state, calls, call);
                        return RouteMapStop(number: visible.indexOf(call) + 1, call: call, status: status, tone: tone);
                      }(),
                  ],
                  onOpen: _openCustomer,
                )
              : _body(state, calls, visible, shown),
        ),
      ],
    );
  }

  Widget _body(RouteCallState state, CallState calls, List<RouteCall> visible, List<RouteCall> shown) {
    if (shown.isEmpty) {
      return Center(child: Text('No customers', style: AppText.display(20, color: AppColors.textSecondary)));
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      itemCount: shown.length + 1,
      itemBuilder: (context, index) {
        if (index == shown.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Displaying ${shown.length} Customer', textAlign: TextAlign.center, style: AppText.caption),
          );
        }
        final call = shown[index];
        // 01, 02, ... -- the RN app's numbering(), by position in the scheduled/unscheduled list.
        final number = visible.indexOf(call) + 1;
        final (status, tone) = _statusOf(state, calls, call);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _RouteCallTile(
            number: number,
            call: call,
            status: status,
            tone: tone,
            onTap: () => _openCustomer(call),
          ),
        );
      },
    );
  }
}

/// Pending, In call, Ordered or No order (ended without an order on this phone).
(String, Tone) _statusOf(RouteCallState state, CallState calls, RouteCall call) {
  final record = calls.record(call.customerNumber);
  if (state.isOngoing(call.customerNumber)) return ('In call', Tone.info);
  if (state.isDone(call.customerNumber)) {
    if (record != null && !record.hasOrder) return (record.hasFeedback ? 'Feedback' : 'No order', Tone.warning);
    return ('Ordered', Tone.success);
  }
  return ('Pending', Tone.neutral);
}

class _RouteCallTile extends StatelessWidget {
  const _RouteCallTile({required this.number, required this.call, required this.status, required this.tone, required this.onTap});

  final int number;
  final RouteCall call;
  final String status;
  final Tone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    String text(String key) => (call.raw[key] ?? '').toString();
    final meta = [call.customerNumber, text('credit_term'), text('channel_desc')].where((t) => t.isNotEmpty).join(' · ');
    return SfaCard(
      key: Key('routeCall-${call.customerNumber}'),
      onTap: onTap,
      child: Row(
        children: [
          TagBadge(number.toString().padLeft(2, '0')),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(call.outletName,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                if (call.address.isNotEmpty)
                  Text(call.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.small),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(status, tone: tone),
        ],
      ),
    );
  }
}
