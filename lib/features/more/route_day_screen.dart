import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/offline_store.dart';
import '../../core/outbox.dart';
import '../../core/ui.dart';
import '../auth/auth_state.dart';
import '../calls/call_navigation.dart';
import '../master_data/master_data_state.dart';

/// One non-sales activity of the day (the RN NonSalesActivityScreen's entries).
class NonSalesEntry {
  NonSalesEntry({
    required this.code,
    required this.name,
    required this.start,
    this.startLat,
    this.startLng,
    this.end,
    this.endLat,
    this.endLng,
    this.remarks = '',
  });

  final String code;
  final String name;
  final String start;
  final double? startLat;
  final double? startLng;
  String? end;
  double? endLat;
  double? endLng;
  String remarks;

  bool get ongoing => end == null;

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'start': start,
        'start_lat': startLat,
        'start_lng': startLng,
        'end': end,
        'end_lat': endLat,
        'end_lng': endLng,
        'remarks': remarks,
      };

  factory NonSalesEntry.fromJson(Map j) => NonSalesEntry(
        code: (j['code'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        start: (j['start'] ?? '').toString(),
        startLat: asNum(j['start_lat'])?.toDouble(),
        startLng: asNum(j['start_lng'])?.toDouble(),
        end: j['end']?.toString(),
        endLat: asNum(j['end_lat'])?.toDouble(),
        endLng: asNum(j['end_lng'])?.toDouble(),
        remarks: (j['remarks'] ?? '').toString(),
      );
}

/// The day on the phone: Begin / End route and the non-sales activities. One user, one day.
class RouteDay {
  RouteDay({this.beginTime, this.beginLat, this.beginLng, this.endTime, List<NonSalesEntry>? activities})
      : activities = activities ?? [];

  String? beginTime;
  double? beginLat;
  double? beginLng;
  String? endTime;
  final List<NonSalesEntry> activities;

  bool get started => beginTime != null;
  bool get ended => endTime != null;

  static const doc = 'route_day';

  static Future<RouteDay> load(OfflineStore store, String employeeId, DateTime now) async {
    final d = await store.read(doc);
    if (d == null || d['employee_id'] != employeeId || d['day'] != dayKey(now)) return RouteDay();
    return RouteDay(
      beginTime: d['begin_time']?.toString(),
      beginLat: asNum(d['begin_lat'])?.toDouble(),
      beginLng: asNum(d['begin_lng'])?.toDouble(),
      endTime: d['end_time']?.toString(),
      activities: [
        if (d['activities'] is List)
          for (final a in (d['activities'] as List).whereType<Map>()) NonSalesEntry.fromJson(a),
      ],
    );
  }

  Future<void> save(OfflineStore store, String employeeId, DateTime now) => store.write(doc, {
        'employee_id': employeeId,
        'day': dayKey(now),
        'begin_time': beginTime,
        'begin_lat': beginLat,
        'begin_lng': beginLng,
        'end_time': endTime,
        'activities': [for (final a in activities) a.toJson()],
      });
}

/// Route day -- Begin route / End route (route/end-route, which also feeds the portal's
/// tracking) and the non-sales activities (route/non-sales-activity), as the RN drawer's Begin /
/// End Route and Non-Sales Activities. Everything is sent through the Outbox.
class RouteDayScreen extends StatefulWidget {
  const RouteDayScreen({super.key, OfflineStore? store}) : _store = store;
  final OfflineStore? _store;

  @override
  State<RouteDayScreen> createState() => _RouteDayScreenState();
}

class _RouteDayScreenState extends State<RouteDayScreen> {
  RouteDay? _day;
  bool _busy = false;
  late final OfflineStore _store = widget._store ?? FileOfflineStore.instance;

  String get _employeeId => context.read<AuthState>().user?.employeeId ?? '';

  @override
  void initState() {
    super.initState();
    RouteDay.load(_store, _employeeId, DateTime.now()).then((d) {
      if (mounted) setState(() => _day = d);
    });
  }

  List<Map> get _reasons {
    final list = context.read<MasterDataState>().data['non_sales_activities'];
    final all = list is List ? list.whereType<Map>().toList() : <Map>[];
    final nonSales = all.where((a) => (a['TypeCD'] ?? '').toString() == 'NonSls').toList();
    return nonSales.isNotEmpty ? nonSales : all.where((a) => (a['TypeCD'] ?? '').toString() != 'Feedback').toList();
  }

  Future<void> _save() async {
    await _day!.save(_store, _employeeId, DateTime.now());
    if (mounted) setState(() {});
  }

  Future<void> _send(String kind, String path, Map<String, dynamic> body) async {
    final result = await context.read<Outbox>().send(kind, path, body);
    if (!mounted) return;
    final msg = result.queued
        ? 'No connection -- saved and will be sent automatically.'
        : result.envelope.isSuccess
            ? '$kind saved.'
            : 'The server did not accept it: ${result.envelope.message}';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _begin() async {
    setState(() => _busy = true);
    final fix = await endOfCallFix(context);
    if (!mounted) return;
    final now = DateTime.now();
    final day = _day!
      ..beginTime = endRouteDate(now)
      ..beginLat = fix?.lat
      ..beginLng = fix?.lng;
    await _save();
    await _send('Begin route', '/api/v1/route/end-route', {
      'employee_id': _employeeId,
      'date_stamp': endRouteDate(now, withTime: false),
      'start_time': day.beginTime,
      'start_lat': fix?.lat ?? 0,
      'start_lng': fix?.lng ?? 0,
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _end() async {
    final day = _day!;
    if (day.activities.any((a) => a.ongoing)) {
      await messageDialog(context, 'End route', 'End the ongoing non-sales activity first.');
      return;
    }
    if (!mounted) return;
    if (!await confirmDialog(context, 'End route', 'End your route for today?', ok: 'End route')) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final fix = await endOfCallFix(context);
    if (!mounted) return;
    final now = DateTime.now();
    day.endTime = endRouteDate(now);
    await _save();
    await _send('End route', '/api/v1/route/end-route', {
      'employee_id': _employeeId,
      'date_stamp': endRouteDate(now, withTime: false),
      'start_time': day.beginTime ?? day.endTime,
      'start_lat': day.beginLat ?? fix?.lat ?? 0,
      'start_lng': day.beginLng ?? fix?.lng ?? 0,
      'end_time': day.endTime,
      'end_lat': fix?.lat ?? 0,
      'end_lng': fix?.lng ?? 0,
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _startActivity() async {
    final reasons = _reasons;
    if (reasons.isEmpty) {
      await messageDialog(context, 'Non-sales activity', 'No non-sales activities in today\'s download.');
      return;
    }
    final picked = await showModalBottomSheet<(Map, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _StartActivitySheet(reasons: reasons),
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    final fix = await endOfCallFix(context);
    if (!mounted) return;
    _day!.activities.add(NonSalesEntry(
      code: (picked.$1['reason_code'] ?? '').toString(),
      name: (picked.$1['reason_desc'] ?? '').toString(),
      start: endRouteDate(DateTime.now()),
      startLat: fix?.lat,
      startLng: fix?.lng,
      remarks: picked.$2,
    ));
    await _save();
    setState(() => _busy = false);
  }

  Future<void> _endActivity(NonSalesEntry a) async {
    if (!await confirmDialog(context, 'Non-sales activity', 'End "${a.name}"?', ok: 'End activity')) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final fix = await endOfCallFix(context);
    if (!mounted) return;
    final now = DateTime.now();
    a
      ..end = endRouteDate(now)
      ..endLat = fix?.lat
      ..endLng = fix?.lng;
    await _save();
    final auth = context.read<AuthState>();
    await _send('Non-sales activity', '/api/v1/route/non-sales-activity', {
      'NonCD': a.code,
      'call_date': endRouteDate(now),
      'start_lat': a.startLat ?? 0,
      'start_lng': a.startLng ?? 0,
      'end_lat': a.endLat ?? 0,
      'end_lng': a.endLng ?? 0,
      'starttime': a.start,
      'endtime': a.end,
      'Remarks_Desc': a.remarks,
      'Additional': '',
      'Route_Number': auth.userRoutes.isNotEmpty ? auth.userRoutes.first : '',
      'created_by_employee_id': _employeeId,
    });
    if (mounted) setState(() => _busy = false);
  }

  static String _time(String? ts) {
    final d = DateTime.tryParse(ts ?? '');
    return d == null ? '-' : DateFormat('h:mm a').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final day = _day;
    return Scaffold(
      body: Column(
        children: [
          PageHeader(title: 'Route day', subtitle: longDateWithWeekday(DateTime.now()), onBack: () => Navigator.of(context).maybePop()),
          Expanded(
            child: day == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    children: [
                      SfaCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Expanded(child: Text('Route', style: AppText.section)),
                                StatusPill(
                                  day.ended ? 'Ended' : (day.started ? 'In progress' : 'Not started'),
                                  tone: day.ended ? Tone.neutral : (day.started ? Tone.success : Tone.warning),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('Began ${_time(day.beginTime)} · Ended ${_time(day.endTime)}', style: AppText.caption),
                            const SizedBox(height: 12),
                            if (!day.started)
                              FilledButton.icon(
                                key: const Key('beginRoute'),
                                onPressed: _busy ? null : _begin,
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: const Text('Begin route'),
                              )
                            else if (!day.ended)
                              FilledButton.icon(
                                key: const Key('endRoute'),
                                style: FilledButton.styleFrom(backgroundColor: AppColors.endCall),
                                onPressed: _busy ? null : _end,
                                icon: const Icon(Icons.stop_rounded),
                                label: const Text('End route'),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(child: Text('Non-sales activities', style: AppText.section)),
                          TextButton.icon(
                            key: const Key('startNonSales'),
                            onPressed: _busy || day.activities.any((a) => a.ongoing) || day.ended ? null : _startActivity,
                            icon: const Icon(Icons.add),
                            label: const Text('Start'),
                          ),
                        ],
                      ),
                      if (day.activities.isEmpty)
                        const SfaCard(child: Text('None today. Start one for meetings, trainings, travel and the like.', style: AppText.caption)),
                      for (final a in day.activities.reversed) ...[
                        SfaCard(
                          child: Row(
                            children: [
                              TagBadge(a.code.isEmpty ? 'NS' : a.code),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(a.name, style: AppText.strong),
                                    Text('${_time(a.start)} - ${a.ongoing ? 'ongoing' : _time(a.end)}'
                                        '${a.remarks.isEmpty ? '' : ' · ${a.remarks}'}',
                                        style: AppText.caption),
                                  ],
                                ),
                              ),
                              if (a.ongoing)
                                OutlinedButton(onPressed: _busy ? null : () => _endActivity(a), child: const Text('End'))
                              else
                                const StatusPill('Done', tone: Tone.success),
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

class _StartActivitySheet extends StatefulWidget {
  const _StartActivitySheet({required this.reasons});
  final List<Map> reasons;

  @override
  State<_StartActivitySheet> createState() => _StartActivitySheetState();
}

class _StartActivitySheetState extends State<_StartActivitySheet> {
  Map? _picked;
  final _remarks = TextEditingController();

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  bool get _needsRemarks => (_picked?['RequiredKeyTxt'] ?? '').toString() == '1';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Start a non-sales activity', style: AppText.section),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.45),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final r in widget.reasons)
                  ListTile(
                    dense: true,
                    leading: Icon(identical(_picked, r) ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: identical(_picked, r) ? AppColors.primary : AppColors.textSecondary),
                    title: Text((r['reason_desc'] ?? '').toString()),
                    onTap: () => setState(() => _picked = r),
                  ),
              ],
            ),
          ),
          TextField(
            controller: _remarks,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: _needsRemarks ? 'Remarks (required)' : 'Remarks'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _picked == null || (_needsRemarks && _remarks.text.trim().isEmpty)
                ? null
                : () => Navigator.of(context).pop((_picked!, _remarks.text.trim())),
            child: const Text('Start activity'),
          ),
        ],
      ),
    );
  }
}
