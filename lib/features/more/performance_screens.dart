import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/online_api.dart';
import '../../core/ui.dart';
import '../auth/auth_state.dart';
import 'online_view.dart';
import 'order_status_screen.dart' show listOf;

/// The route KPIs shown, in order: label and sfa_sales_route_kpis column.
const routeKpis = [
  ('Scheduled calls', 'scheduled_calls'),
  ('Completed calls', 'completed_calls'),
  ('Call completion', 'call_completion'),
  ('Productive calls', 'productive_calls'),
  ('Unscheduled calls', 'unsched_calls'),
  ('Missed calls', 'missed_calls'),
  ('Strike rate', 'prod_strike_rate'),
  ('Success rate', 'prod_succ_rate'),
  ('Booked (scheduled)', 'sched_booked'),
  ('Booked (unscheduled)', 'unsched_booked'),
  ('Total booked', 'total_booked'),
  ('Drop size', 'drop_size'),
];

String kpiText(dynamic v) {
  final n = asNum(v);
  if (n == null) return (v ?? '-').toString().isEmpty ? '-' : v.toString();
  return n == n.roundToDouble() ? roundedWithCommas(n) : numberWithDecimals(n);
}

/// Route Productivity -- today's and the previous day's route KPIs (route-productivity) and the
/// month's COOB vs actual (coob-vs-actual/list), online; the RN RouteProductivity screen.
class RouteProductivityScreen extends StatelessWidget {
  const RouteProductivityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthState>();
    final route = auth.userRoutes.isNotEmpty ? auth.userRoutes.first : '';
    return Scaffold(
      body: Column(
        children: [
          PageHeader(title: 'Route productivity', subtitle: route.isEmpty ? null : 'Route $route', onBack: () => Navigator.of(context).maybePop()),
          Expanded(
            child: OnlineView(
              emptyText: 'No productivity figures yet for this route.',
              load: () => OnlineApi.instance.get('/api/v1/route-productivity',
                  {'sales_person_id': auth.user?.employeeId ?? '', 'sales_route': route}),
              builder: (context, data) {
                final first = listOf(data).isNotEmpty ? listOf(data).first : const {};
                final today = first['kpi_today'] is Map ? first['kpi_today'] as Map : const {};
                final before = first['kpi_yesterday'] is Map ? first['kpi_yesterday'] as Map : const {};
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  children: [
                    SfaCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(child: Text('KPI', style: AppText.section)),
                              const SizedBox(
                                  width: 84, child: Text('Today', textAlign: TextAlign.right, style: AppText.section)),
                              SizedBox(
                                width: 96,
                                child: Text((before['call_date'] ?? 'Previous').toString().split(' ').first,
                                    textAlign: TextAlign.right, style: AppText.section),
                              ),
                            ],
                          ),
                          const Divider(),
                          for (final (label, key) in routeKpis)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: [
                                  Expanded(child: Text(label, style: AppText.caption)),
                                  SizedBox(width: 84, child: Text(kpiText(today[key]), key: Key('kpi-$key'), textAlign: TextAlign.right, style: AppText.strong)),
                                  SizedBox(width: 96, child: Text(kpiText(before[key]), textAlign: TextAlign.right, style: AppText.caption)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _CoobCard(),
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

/// COOB vs actual for the month (coob-vs-actual/list): volume per type and revenue.
class _CoobCard extends StatelessWidget {
  const _CoobCard();

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthState>();
    return SizedBox(
      height: 420,
      child: OnlineView(
        emptyText: 'No COOB figures.',
        load: () => OnlineApi.instance.get('/api/v1/coob-vs-actual/list', {
          'employee_id': auth.user?.employeeId ?? '',
          'sales_org': auth.salesOrg.isNotEmpty ? auth.salesOrg.first : '',
        }),
        builder: (context, data) {
          final first = listOf(data).isNotEmpty ? listOf(data).first : const {};
          final types = first['coob_volume_per_type'] is Map ? first['coob_volume_per_type'] as Map : const {};
          final revenue = first['revenue_category'] is Map ? first['revenue_category'] as Map : const {};
          return ListView(
            physics: const NeverScrollableScrollPhysics(),
            children: [
              const Text('COOB vs actual (month to date)', style: AppText.section),
              const SizedBox(height: 8),
              for (final t in ['LRB', 'CSD', 'NCB'])
                if (types[t] is Map) ...[
                  _Progress(
                    label: '$t (8oz eq.)',
                    target: asNum((types[t] as Map)['target_8oe']) ?? 0,
                    actual: asNum((types[t] as Map)['mtd_8oe']) ?? 0,
                  ),
                  const SizedBox(height: 8),
                ],
              for (final r in ['GSR', 'NSR'])
                if (revenue[r] is Map) ...[
                  _Progress(
                    label: r,
                    target: asNum((revenue[r] as Map)['target']) ?? 0,
                    actual: asNum((revenue[r] as Map)['MTD']) ?? 0,
                    peso: true,
                  ),
                  const SizedBox(height: 8),
                ],
              if (types.isEmpty && revenue.isEmpty) const SfaCard(child: Text('No COOB figures for this month.', style: AppText.caption)),
            ],
          );
        },
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.label, required this.target, required this.actual, this.peso = false});
  final String label;
  final num target;
  final num actual;
  final bool peso;

  @override
  Widget build(BuildContext context) {
    final ratio = target <= 0 ? 0.0 : (actual / target).clamp(0, 1).toDouble();
    String f(num v) => peso ? '₱ ${roundedWithCommas(v)}' : roundedWithCommas(v);
    return SfaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: AppText.strong)),
              Text(target <= 0 ? '-' : '${(actual / target * 100).toStringAsFixed(0)}%', style: AppText.strong),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: ratio, minHeight: 6, borderRadius: BorderRadius.circular(3)),
          const SizedBox(height: 4),
          Text('${f(actual)} of ${f(target)}', style: AppText.caption),
        ],
      ),
    );
  }
}

/// Sales Inquiries -- each outlet's SKUs against its MCS (must-carry SKUs) with the inventory and
/// colour status (mcs-vs-actual/list, online), as the RN SalesInquiries screen.
class SalesInquiriesScreen extends StatefulWidget {
  const SalesInquiriesScreen({super.key});

  @override
  State<SalesInquiriesScreen> createState() => _SalesInquiriesScreenState();
}

class _SalesInquiriesScreenState extends State<SalesInquiriesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthState>();
    return Scaffold(
      body: Column(
        children: [
          PageHeader(title: 'Sales inquiries', subtitle: 'MCS vs actual per outlet', onBack: () => Navigator.of(context).maybePop()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: TextField(
              decoration: const InputDecoration(hintText: 'Search outlet', prefixIcon: Icon(Icons.search), isDense: true),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: OnlineView(
              emptyText: 'No MCS figures for your route.',
              load: () => OnlineApi.instance.get('/api/v1/mcs-vs-actual/list', {
                'employee_id': auth.user?.employeeId ?? '',
                'sales_org': auth.salesOrg.isNotEmpty ? auth.salesOrg.first : '',
              }),
              builder: (context, data) {
                final outlets = listOf(data)
                    .where((o) => _query.isEmpty || (o['customer_name'] ?? '').toString().toLowerCase().contains(_query))
                    .toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    if (outlets.isEmpty) const SfaCard(child: Text('No outlet found.', style: AppText.caption)),
                    for (final o in outlets) ...[
                      SfaCard(
                        padding: EdgeInsets.zero,
                        child: ExpansionTile(
                          shape: const Border(),
                          title: Text((o['customer_name'] ?? '').toString(), style: AppText.strong),
                          subtitle: Text('${listOf(o['summaryList']).length} SKUs', style: AppText.caption),
                          children: [
                            for (final s in listOf(o['summaryList']))
                              ListTile(
                                dense: true,
                                title: Text((s['channel'] ?? s['sap_number'] ?? '').toString()),
                                subtitle: Text('SAP ${s['sap_number']} · inventory ${s['inventory'] ?? 0}'),
                                trailing: StatusPill((s['status'] ?? '-').toString(), tone: _tone((s['status'] ?? '').toString())),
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

  static Tone _tone(String s) {
    final v = s.toLowerCase();
    if (v.contains('green')) return Tone.success;
    if (v.contains('red')) return Tone.danger;
    if (v.contains('yellow') || v.contains('orange') || v.contains('amber')) return Tone.warning;
    return Tone.neutral;
  }
}
