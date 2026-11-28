import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/location_service.dart';
import '../../core/ui.dart';
import '../calls/call_rules.dart';
import '../master_data/master_data_state.dart';
import 'route_call.dart';

/// One customer pin: its number in the list, status, and where it is.
class RouteMapStop {
  const RouteMapStop({required this.number, required this.call, required this.status, required this.tone});
  final int number;
  final RouteCall call;
  final String status;
  final Tone tone;
}

/// The customers of the Route list on a map (the mockup's map button on Route call schedule):
/// numbered pins coloured by status, the agent's position, and a card for the tapped customer.
/// Tiles come from the LOCATION_MAP_TILE_URL parameter; without one, the pins are drawn on a
/// plain background (and offline the tiles that aren't cached simply don't show).
class RouteMapView extends StatefulWidget {
  const RouteMapView({super.key, required this.stops, required this.onOpen});

  final List<RouteMapStop> stops;
  final ValueChanged<RouteCall> onOpen;

  @override
  State<RouteMapView> createState() => _RouteMapViewState();
}

/// Where the map opens when nothing has a location (Metro Manila).
const _fallbackCenter = LatLng(14.5547, 121.0244);

class _RouteMapViewState extends State<RouteMapView> {
  final _map = MapController();
  RouteMapStop? _selected;
  GeoFix? _me;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _me = LocationService.instance.lastFix;
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  List<(RouteMapStop, LatLng)> get _placed => [
        for (final s in widget.stops)
          if (customerGeo(s.call.raw) case final g?) (s, LatLng(g.lat, g.lng)),
      ];

  CameraFit? _fitFor(List<LatLng> points) {
    if (points.length < 2) return null;
    return CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(56), maxZoom: 17);
  }

  void _fitAll() {
    final points = [for (final p in _placed) p.$2, if (_me != null) LatLng(_me!.lat, _me!.lng)];
    final fit = _fitFor(points);
    if (fit != null) {
      _map.fitCamera(fit);
    } else if (points.length == 1) {
      _map.move(points.single, context.read<MasterDataState>().parameters.mapDefaultZoom);
    }
  }

  Future<void> _locateMe() async {
    final params = context.read<MasterDataState>().parameters;
    setState(() => _locating = true);
    final result = await LocationService.instance.current(timeout: params.fixTimeout, maxAge: const Duration(seconds: 15));
    if (!mounted) return;
    setState(() {
      _locating = false;
      _me = result.fix ?? _me;
    });
    final fix = result.fix;
    if (fix != null) {
      _map.move(LatLng(fix.lat, fix.lng), params.mapDefaultZoom);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.message),
        action: result.needsSettings
            ? SnackBarAction(label: 'Settings', onPressed: () => LocationService.instance.openSettings(result.problem!))
            : null,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final params = context.watch<MasterDataState>().parameters;
    final placed = _placed;
    final missing = widget.stops.length - placed.length;
    final points = [for (final p in placed) p.$2];
    final fit = _fitFor(points);
    final tileUrl = params.mapTileUrl;
    final me = _me;

    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCameraFit: fit,
            initialCenter: points.length == 1 ? points.single : _fallbackCenter,
            initialZoom: points.length == 1 ? params.mapDefaultZoom : 11,
            minZoom: 3,
            maxZoom: 19,
            backgroundColor: const Color(0xFFE9EDF3),
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onTap: (_, __) => setState(() => _selected = null),
          ),
          children: [
            if (tileUrl.isNotEmpty)
              TileLayer(
                urlTemplate: tileUrl,
                tileDimension: params.mapTileSize,
                zoomOffset: params.mapTileSize == 512 ? -1 : 0,
                maxNativeZoom: 19,
                userAgentPackageName: 'com.pcppi.sfa_mobile',
              ),
            MarkerLayer(
              markers: [
                if (me != null)
                  Marker(
                    point: LatLng(me.lat, me.lng),
                    width: 22,
                    height: 22,
                    child: const _MeDot(),
                  ),
                for (final (stop, point) in placed)
                  Marker(
                    key: Key('pin-${stop.call.customerNumber}'),
                    point: point,
                    width: 36,
                    height: 36,
                    child: _Pin(
                      stop: stop,
                      selected: _selected?.call.customerNumber == stop.call.customerNumber,
                      onTap: () => setState(() => _selected = stop),
                    ),
                  ),
              ],
            ),
            if (tileUrl.isNotEmpty && params.mapAttribution.isNotEmpty)
              SimpleAttributionWidget(source: Text(params.mapAttribution, style: const TextStyle(fontSize: 11))),
          ],
        ),
        Positioned(
          left: 12,
          right: 12,
          top: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (tileUrl.isEmpty)
                const _MapNote('No map background: set LOCATION_MAP_TILE_URL in the system parameters.'),
              if (missing > 0) ...[
                const SizedBox(height: 6),
                _MapNote('$missing of ${widget.stops.length} customers have no saved location and are not on the map.',
                    key: const Key('mapMissingNote')),
              ],
            ],
          ),
        ),
        Positioned(
          right: 12,
          bottom: _selected == null ? 28 : 150,
          child: Column(
            children: [
              _RoundButton(
                key: const Key('mapFitAll'),
                icon: Icons.zoom_out_map,
                tooltip: 'Show all customers',
                onPressed: _fitAll,
              ),
              const SizedBox(height: 10),
              _RoundButton(
                key: const Key('mapLocateMe'),
                icon: _locating ? Icons.more_horiz : Icons.my_location,
                tooltip: 'My location',
                onPressed: _locating ? null : _locateMe,
              ),
            ],
          ),
        ),
        if (_selected != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 16,
            child: _StopCard(
              stop: _selected!,
              me: me,
              onOpen: () => widget.onOpen(_selected!.call),
              onClose: () => setState(() => _selected = null),
            ),
          ),
      ],
    );
  }
}

Color _pinColor(Tone tone) => switch (tone) {
      Tone.success => AppColors.success,
      Tone.warning => const Color(0xFFC26A00),
      Tone.info => AppColors.navy,
      Tone.danger => AppColors.danger,
      Tone.neutral => AppColors.primary,
    };

class _Pin extends StatelessWidget {
  const _Pin({required this.stop, required this.selected, required this.onTap});
  final RouteMapStop stop;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = _pinColor(stop.tone);
    return Semantics(
      button: true,
      label: '${stop.call.outletName}, ${stop.status}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: selected ? 4 : 2.5),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4, offset: Offset(0, 2))],
          ),
          child: Text(stop.number.toString().padLeft(2, '0'),
              style: const TextStyle(fontFamily: AppFonts.display, fontWeight: FontWeight.w700, fontSize: 12, color: Colors.white)),
        ),
      ),
    );
  }
}

class _MeDot extends StatelessWidget {
  const _MeDot();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Your location',
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF2F80ED),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x552F80ED), blurRadius: 8, spreadRadius: 4)],
        ),
      ),
    );
  }
}

class _MapNote extends StatelessWidget {
  const _MapNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface.withAlpha(235),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(text, style: AppText.caption),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({super.key, required this.icon, required this.tooltip, required this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
      elevation: 2,
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: AppColors.primary),
        onPressed: onPressed,
      ),
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard({required this.stop, required this.me, required this.onOpen, required this.onClose});
  final RouteMapStop stop;
  final GeoFix? me;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final call = stop.call;
    final geo = customerGeo(call.raw);
    final away = (geo != null && me != null)
        ? '${formatDistance(sphericalLawOfCosinesDistance(me!.lat, me!.lng, geo.lat, geo.lng))} away'
        : null;
    return Material(
      key: const Key('mapStopCard'),
      color: AppColors.surface,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.border)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                TagBadge(stop.number.toString().padLeft(2, '0')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(call.outletName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.strong),
                      Text([call.customerNumber, if (away != null) away].join(' · '), style: AppText.caption),
                    ],
                  ),
                ),
                StatusPill(stop.status, tone: stop.tone),
                IconButton(tooltip: 'Close', icon: const Icon(Icons.close, size: 20), onPressed: onClose),
              ],
            ),
            if (call.address.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 8),
                child: Text(call.address, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.small),
              ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                key: const Key('mapOpenCall'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: onOpen,
                child: const Text('Open call'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
