import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sfa_mobile/core/app_parameters.dart';
import 'package:sfa_mobile/core/location_service.dart';
import 'package:sfa_mobile/core/offline_store.dart';
import 'package:sfa_mobile/features/calls/call_rules.dart';
import 'package:sfa_mobile/features/calls/call_state.dart';
import 'package:sfa_mobile/features/calls/order_draft.dart';

import 'helpers.dart';

void main() {
  test('distance matches the RN formula (2 decimals)', () {
    expect(sphericalLawOfCosinesDistance(14.4231, 121.0346, 14.4235, 121.0346), 44.48);
    expect(sphericalLawOfCosinesDistance(14.4231, 121.0346, 14.4231, 121.0346), 0);
    expect(formatDistance(44.48), '44 m');
    expect(formatDistance(1111.95), '1.1 km');
  });

  test('customer geo: missing, 0,0 and out-of-range count as no location', () {
    expect(customerGeo({'geo_lat': 14.42, 'geo_lng': 121.03}), (lat: 14.42, lng: 121.03));
    expect(customerGeo({'geo_lat': '14.42', 'geo_lng': '121.03'}), isNotNull);
    expect(customerGeo({'geo_lat': 0, 'geo_lng': 0}), isNull);
    expect(customerGeo({'geo_lat': null, 'geo_lng': 121}), isNull);
    expect(customerGeo({'geo_lat': 200, 'geo_lng': 121}), isNull);
  });

  group('checkGeofence', () {
    final near = {'geo_lat': 14.4235, 'geo_lng': 121.0346};
    final far = {'geo_lat': 14.4331, 'geo_lng': 121.0346};
    GeofenceCheck check(Map<String, dynamic> call, {bool enabled = true, bool fix = true, bool allowNoGeo = true}) =>
        checkGeofence(
            fixLat: fix ? 14.4231 : null,
            fixLng: fix ? 121.0346 : null,
            routeCall: call,
            enabled: enabled,
            radiusM: 100,
            allowNoCustomerGeo: allowNoGeo);

    test('inside / outside', () {
      expect(check(near).allowed, isTrue);
      expect(check(near).inside, isTrue);
      final out = check(far);
      expect(out.allowed, isFalse);
      expect(out.inside, isFalse);
      expect(out.message, contains('1.1 km'));
    });

    test('off: always allowed, distance still worked out', () {
      final r = check(far, enabled: false);
      expect(r.allowed, isTrue);
      expect(r.inside, isFalse);
      expect(r.distanceM, 1111.95);
    });

    test('customer without a location', () {
      expect(check({}).allowed, isTrue);
      expect(check({}).inside, isNull);
      expect(check({}, allowNoGeo: false).allowed, isFalse);
    });

    test('no fix while on: blocked', () {
      expect(check(near, fix: false).allowed, isFalse);
    });
  });

  test('parameters: defaults and backend values', () {
    const d = AppParameters.defaults;
    expect(d.geofenceEnabled, isFalse);
    expect(d.geofenceRadiusM, 100);
    expect(d.mapTileUrl, '');
    expect(d.mapTileSize, 512);
    expect(d.fixTimeout, const Duration(seconds: 20));
    const p = AppParameters({'LOCATION_GEOFENCE_ENABLED': true, 'LOCATION_MAP_TILE_SIZE': 256, 'LOCATION_MAP_DEFAULT_ZOOM': 40});
    expect(p.geofenceEnabled, isTrue);
    expect(p.mapTileSize, 256);
    expect(p.mapDefaultZoom, 19);
  });

  test('the order carries the Start call location and geofence result', () async {
    final outbox = FakeOutbox();
    final store = InMemoryOfflineStore();
    final auth = signedInAuth(clock: () => DateTime(2026, 11, 28, 9));
    final state = CallState(auth: auth, outbox: outbox, store: store, clock: () => DateTime(2026, 11, 28, 9));
    final fix = GeoFix(lat: 14.4231, lng: 121.0346, accuracyM: 12, time: DateTime(2026, 11, 28, 9));
    await state.startCall('C1', fix: fix, isInsideGeo: true, deviationM: 44.48);
    final routeCall = {'customer_number': 'C1', 'control_number': 'CN', 'item_number': '000010', 'call_date': '2026-11-28'};
    state.draftFor('C1', routeCall: routeCall, shipTos: const [ShipTo(address: 'A', partnerNumber: 'C1')], salesOffices: const [])
      ..lines.add(OrderLine(
          sapNumber: 'M1', description: 'Cola', unit: 'CS', wsp: 100, discountTotal: 0, pickupDiscount: 0, netInventory: 9, quantity: 1))
      ..distributionCenter = '2130';
    await state.submitOrder(
        routeCall: routeCall,
        creditTerm: 'R030',
        signature: 'data:x',
        remarks: '',
        endFix: GeoFix(lat: 14.5, lng: 121.1, time: DateTime(2026, 11, 28, 9, 20)));
    final body = outbox.bodies.single;
    expect(body['start_lat'], 14.4231);
    expect(body['is_inside_geo'], isTrue);
    expect(body['deviation_in_meters'], 44.48);
    expect(body['end_lat'], 14.5);
    expect(jsonDecode(body['orders'] as String), hasLength(1));

    // Saved and restored with the call.
    final again = CallState(auth: auth, outbox: FakeOutbox(), store: store, clock: () => DateTime(2026, 11, 28, 9));
    await again.load();
    expect(again.record('C1')!.isInsideGeo, isTrue);
    expect(again.record('C1')!.deviationM, 44.48);
    expect(again.record('C1')!.startAccuracyM, 12);
  });
}
