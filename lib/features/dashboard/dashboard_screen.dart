import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/outbox.dart';
import '../../core/ui.dart';
import '../auth/auth_state.dart';
import '../calls/call_state.dart';
import '../home/home_shell.dart';
import '../route_calls/route_call_state.dart';
import 'dashboard_state.dart';

/// Home -- the mockup's "Home dashboard": greeting, today's route progress, Actual vs COOB
/// month to date (the RN app's UserScreen.js gauges, as cards), and the waiting-to-sync banner.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.clock});

  /// For tests.
  final DateTime Function()? clock;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    final state = context.read<DashboardState>();
    if (state.figures.isEmpty && state.status != DashboardStatus.error) {
      // After the first frame, so notifyListeners() doesn't fire during this build.
      WidgetsBinding.instance.addPostFrameCallback((_) => state.load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<DashboardState>();
    final now = (widget.clock ?? DateTime.now)();
    return RefreshIndicator(
      onRefresh: state.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          _Header(now: now),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                        child: Text('Actual vs COOB', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                    Text('Month to date · as of ${DateFormat('MMM d').format(state.asOf)}', style: AppText.caption),
                  ],
                ),
                if (state.offlineSince != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Offline -- showing figures saved ${DateFormat('MMM d, h:mm a', 'en_US').format(state.offlineSince!)}',
                      key: const Key('dashboardOffline'),
                      style: AppText.caption,
                    ),
                  ),
                const SizedBox(height: 12),
                if (state.status == DashboardStatus.loading && state.figures.isEmpty)
                  const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
                else if (state.status == DashboardStatus.error)
                  SfaCard(
                    child: Column(children: [
                      Text(state.errorMessage ?? 'Could not load the dashboard.', textAlign: TextAlign.center),
                      TextButton(onPressed: state.load, child: const Text('Retry')),
                    ]),
                  )
                else
                  _Kpis(gauges: state.gauges),
                const SizedBox(height: 14),
                const _SyncBanner(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final routes = context.watch<RouteCallState>();
    final calls = context.watch<CallState>();
    final name = auth.user?.fullName.isNotEmpty == true ? auth.user!.fullName : (auth.user?.username ?? '');
    final scheduled = routes.calls.where((c) => c.isScheduled).toList();
    final done = scheduled.where((c) => routes.isDone(c.customerNumber)).length;
    final noOrder = calls.calls.values.where((c) => c.status == CallStatus.completed && !c.hasOrder).length;
    final productive = routes.calls.where((c) => routes.isDone(c.customerNumber)).length - noOrder;
    final total = scheduled.length;
    final route = auth.userRoutes.isNotEmpty ? auth.userRoutes.first : '';

    return NavyHeader(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Routing date · ${DateFormat('EEE, d MMM y').format(now)}',
                        style: const TextStyle(fontSize: 13, color: AppColors.onNavyMuted)),
                    const SizedBox(height: 2),
                    Text('${greeting(now)}${name.isEmpty ? '' : ', ${firstName(name)}'}',
                        key: const Key('homeGreeting'), style: AppText.display(22, color: Colors.white)),
                  ],
                ),
              ),
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.primary,
                child: Text(initials(name), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Material(
            color: AppColors.navyRaised,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: const Key('homeRouteCard'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => context.read<ShellController>().go(ShellTab.route),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text("Today's route${route.isEmpty ? '' : ' · $route'}",
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onNavyMuted)),
                        ),
                        Text('$done', key: const Key('homeDoneCount'), style: AppText.display(20, color: Colors.white)),
                        Text(' of $total calls', style: const TextStyle(fontSize: 13, color: Colors.white)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SlimProgress(
                        value: total == 0 ? 0 : done / total, height: 8, color: AppColors.accent, track: AppColors.navy),
                    const SizedBox(height: 12),
                    DefaultTextStyle(
                      style: const TextStyle(fontSize: 12, color: AppColors.onNavyMuted),
                      child: Wrap(
                        spacing: 16,
                        children: [
                          Text('$productive productive'),
                          Text('$noOrder no order'),
                          Text('${total - done} remaining'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Kpis extends StatelessWidget {
  const _Kpis({required this.gauges});
  final List<DashboardGauge> gauges;

  @override
  Widget build(BuildContext context) {
    final grid = gauges.take(4).toList();
    final gsr = gauges.length > 4 ? gauges[4] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var row = 0; row < grid.length; row += 2) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _KpiCard(gauge: grid[row])),
              const SizedBox(width: 12),
              Expanded(child: row + 1 < grid.length ? _KpiCard(gauge: grid[row + 1]) : const SizedBox()),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (gsr != null)
          SfaCard(
            key: Key('gauge-${gsr.label}'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(gsr.label, style: AppText.caption.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text.rich(TextSpan(children: [
                        TextSpan(text: '₱ ${gsr.actual}', style: AppText.display(20)),
                        TextSpan(
                            text: '  of ₱ ${gsr.target}',
                            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                      ])),
                    ],
                  ),
                ),
                Text('${_pct(gsr)}%',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.success)),
              ],
            ),
          ),
      ],
    );
  }
}

/// The RN gauge shows '0.0' as '0'.
String _pct(DashboardGauge g) => double.tryParse(g.percentage) == 0 ? '0' : g.percentage;

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.gauge});
  final DashboardGauge gauge;

  @override
  Widget build(BuildContext context) {
    final money = gauge.label.startsWith('Revenue');
    return SfaCard(
      key: Key('gauge-${gauge.label}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(gauge.label, style: AppText.caption.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text('${_pct(gauge)}%', style: AppText.display(24)),
          const SizedBox(height: 8),
          SlimProgress(value: (double.tryParse(gauge.percentage) ?? 0) / 100),
          const SizedBox(height: 8),
          Text('${money ? '₱ ' : ''}${gauge.actual} of ${money ? '₱ ' : ''}${gauge.target}', style: AppText.small),
        ],
      ),
    );
  }
}

class _SyncBanner extends StatelessWidget {
  const _SyncBanner();

  @override
  Widget build(BuildContext context) {
    final outbox = context.watch<Outbox>();
    final failed = outbox.items.where((i) => i.failed).length;
    final waiting = outbox.pendingCount;
    if (waiting == 0 && failed == 0) return const SizedBox.shrink();
    final text = [
      if (waiting > 0) '$waiting ${waiting == 1 ? 'transaction' : 'transactions'} waiting to sync',
      if (failed > 0) '$failed not accepted',
    ].join(' · ');
    return NoteBanner(
      key: const Key('homeSyncBanner'),
      icon: Icons.sync,
      tone: Tone.warning,
      text: text,
      action: 'Review',
      onTap: () => context.read<ShellController>().go(ShellTab.sync),
    );
  }
}
