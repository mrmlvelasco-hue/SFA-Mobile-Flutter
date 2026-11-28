import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/location_service.dart';
import '../master_data/master_data_state.dart';

/// With the LOCATION_GPS_REQUIRED parameter on, the app can't be used while the phone's location
/// is off or not allowed: this covers the app with a screen that says what to do, and checks again
/// when the app comes back to the front, when location is switched on, and on "Check again".
class LocationGate extends StatefulWidget {
  const LocationGate({super.key, required this.child});
  final Widget child;

  @override
  State<LocationGate> createState() => _LocationGateState();
}

class _LocationGateState extends State<LocationGate> with WidgetsBindingObserver {
  LocationProblem? _problem;
  bool _checking = false;
  StreamSubscription<void>? _changes;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _changes = LocationService.instance.changes.listen((_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _changes?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check(request: false);
  }

  Future<void> _check({bool request = true}) async {
    if (!mounted || _checking) return;
    if (!context.read<MasterDataState>().parameters.gpsRequired) {
      if (_problem != null) setState(() => _problem = null);
      return;
    }
    _checking = true;
    final problem = await LocationService.instance.availability(request: request);
    _checking = false;
    if (mounted && problem != _problem) setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) {
    final required = context.select<MasterDataState, bool>((m) => m.parameters.gpsRequired);
    final problem = required ? _problem : null;
    return Stack(
      children: [
        widget.child,
        if (problem != null) Positioned.fill(child: _Blocker(problem: problem, onRetry: () => _check())),
      ],
    );
  }
}

class _Blocker extends StatelessWidget {
  const _Blocker({required this.problem, required this.onRetry});
  final LocationProblem problem;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final (title, text, action) = switch (problem) {
      LocationProblem.serviceOff => (
          'Turn on location',
          'SFA needs your phone\'s location while you work your route (start call, geofence, map). '
              'Turn on Location to continue.',
          'Open location settings'
        ),
      LocationProblem.deniedForever => (
          'Allow location for SFA',
          'Location permission was refused. In the phone settings, allow Location for SFA to continue.',
          'Open app settings'
        ),
      _ => (
          'Allow location for SFA',
          'SFA needs your location while you work your route. Allow it when the phone asks.',
          'Allow location'
        ),
    };
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        key: const Key('locationGate'),
        color: AppColors.navy,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
                  child: const Icon(Icons.location_off_outlined, size: 34, color: AppColors.primary),
                ),
                const SizedBox(height: 20),
                Text(title, style: AppText.display(26, color: Colors.white)),
                const SizedBox(height: 10),
                Text(text, style: const TextStyle(fontSize: 15, height: 1.5, color: AppColors.onNavyMuted)),
                const SizedBox(height: 28),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primary),
                  onPressed: () async {
                    if (problem == LocationProblem.denied) {
                      onRetry();
                    } else {
                      await LocationService.instance.openSettings(problem);
                    }
                  },
                  child: Text(action),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: onRetry,
                  child: const Text('Check again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
