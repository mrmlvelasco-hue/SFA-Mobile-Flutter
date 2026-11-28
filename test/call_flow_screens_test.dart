import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sfa_mobile/core/app_parameters.dart';
import 'package:sfa_mobile/core/location_service.dart';
import 'package:sfa_mobile/core/offline_store.dart';
import 'package:sfa_mobile/core/photo_service.dart';
import 'package:sfa_mobile/core/outbox.dart';
import 'package:sfa_mobile/features/calls/call_navigation.dart';
import 'package:sfa_mobile/features/calls/call_state.dart';
import 'package:sfa_mobile/features/calls/customer_screen.dart';
import 'package:sfa_mobile/features/calls/order_details_screen.dart';
import 'package:sfa_mobile/features/calls/order_draft.dart';
import 'package:sfa_mobile/features/calls/signature_screen.dart';
import 'package:sfa_mobile/features/master_data/master_data_state.dart';
import 'package:sfa_mobile/features/route_calls/route_call.dart';

import 'helpers.dart';

Map<String, dynamic> _call(String status, {double? geoLat, double? geoLng}) => {
      'geo_lat': geoLat,
      'geo_lng': geoLng,
      'customer_number': 'C1',
      'outlet_name': 'UPHR - LAS PINAS',
      'owner_name': '',
      'address': 'ALABANG ZAPOTE RD.',
      'control_number': 'CN1',
      'item_number': '000020',
      'call_date': '2026-11-19 00:00:00.000',
      'sales_route': '213008',
      'sales_office': '2130',
      'credit_term': 'R030',
      'credit_balance': 792347.0,
      'account_status_desc': status,
      'delivering_plant': '2130',
    };

Map<String, dynamic> _data() => {
      'constants': {
        'allowed_ocl': '',
        'sales_offices': [
          {'sap_officeId': '2130', 'desc': 'SO Metro PB'}
        ],
      },
      'inventory': [
        {'sap_number': 'M1', 'sku': 'Cola 8oz', 'case': 'CS', 'unit_price': '150', 'type': 'FERT'},
      ],
      'pricing': [
        {'customer_number': 'C1', 'sap_number': 'M1', 'wsp': '196', 'discount_total': '-9'},
      ],
      'partners': [
        {'customer_number': 'C1', 'partner_func': 'Ship-To-Party', 'customer_partner': 'C1', 'address': 'ALABANG ZAPOTE RD.'},
      ],
      'rebates': [],
      'feedback_reasons': [
        {'id': 1, 'reason_code': 'OA', 'reason_desc': 'Owner Absent'},
        {'id': 2, 'reason_code': 'ES', 'reason_desc': 'Enough Stock'},
      ],
      'outlets': {},
    };

Future<(CallState, FakeOutbox)> _pump(WidgetTester tester, String accountStatus,
    {Map<String, dynamic> parameters = const {},
    double? geoLat,
    double? geoLng,
    FakeLocationService? location,
    FakePhotoService? photos}) async {
  LocationService.instance = location ?? FakeLocationService();
  PhotoService.instance = photos ?? FakePhotoService();
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final auth = signedInAuth();
  final masterData = MasterDataState(auth: auth, repository: FakeMasterDataRepository(), store: InMemoryOfflineStore())
    ..data = _data()
    // The photo step is tested on its own below; the other tests skip it.
    ..parameters = AppParameters({'START_CALL_PHOTO_REQUIRED': false, ...parameters})
    ..dcInventory = {
      '2130': [
        {'sales_office': '2130', 'sku_desc': 'Cola 8oz', 'net_inventory': '40'}
      ]
    };
  final outbox = FakeOutbox();
  final calls = CallState(auth: auth, outbox: outbox, store: InMemoryOfflineStore());
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<Outbox>.value(value: outbox),
      ChangeNotifierProvider<MasterDataState>.value(value: masterData),
      ChangeNotifierProvider<CallState>.value(value: calls),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => pushCallScreen(
                  context, CustomerScreen(call: RouteCall.fromJson(_call(accountStatus, geoLat: geoLat, geoLng: geoLng))),
                  name: customerRouteName),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (calls, outbox);
}

void main() {
  testWidgets('Start Call shows the call menu', (tester) async {
    final (calls, _) = await _pump(tester, 'Active');
    expect(find.text('UPHR - LAS PINAS'), findsOneWidget);
    await tester.tap(find.byKey(const Key('startCall')));
    await tester.pumpAndSettle();
    expect(calls.isOngoing('C1'), isTrue);
    expect(find.byKey(const Key('menuOutletInventory')), findsOneWidget);
    expect(find.byKey(const Key('cancelCall')), findsOneWidget);
  });

  testWidgets('Order Management needs outlet inventory first (non-NREQ)', (tester) async {
    await _pump(tester, 'Active');
    await tester.tap(find.byKey(const Key('startCall')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menuOrderManagement')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Outlet Inventory first'), findsOneWidget);
  });

  testWidgets('order flow up to the signature (NREQ customer)', (tester) async {
    final (calls, _) = await _pump(tester, 'Mixed NREQ');
    await tester.tap(find.byKey(const Key('startCall')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menuOrderManagement')));
    await tester.pumpAndSettle();
    expect(find.text('Sales order'), findsOneWidget);

    await tester.tap(find.byKey(const Key('addOrder')));
    await tester.pumpAndSettle();
    expect(find.text('Cola 8oz'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('skuQty-M1')), '2');
    await tester.pump();
    await tester.tap(find.byKey(const Key('addOrderDone')));
    await tester.pumpAndSettle();

    final draft = calls.record('C1')!.draft!;
    expect(draft.lines.single.quantity, 2);
    expect(draft.lines.single.netInventory, 40);
    expect(tester.widget<Text>(find.byKey(const Key('orderTotal'))).data, '₱ 374.00'); // (196 - 9) x 2

    await tester.tap(find.byKey(const Key('orderNext')));
    await tester.pumpAndSettle();
    expect(find.text('Discounts'), findsOneWidget);
    await tester.tap(find.byKey(const Key('discountSkip')));
    await tester.pumpAndSettle();
    expect(find.text('Review order'), findsOneWidget);
    expect(find.byKey(const Key('summaryTotal')), findsOneWidget);

    await tester.tap(find.byKey(const Key('summarySubmit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(find.byType(SignatureScreen), findsOneWidget);
  });

  group('Start call location', () {
    // The fake fix is at 14.4231, 121.0346.
    const geofenceOn = {'LOCATION_GEOFENCE_ENABLED': true, 'LOCATION_GEOFENCE_RADIUS_M': 100};

    testWidgets('records the fix, inside the geofence and the distance', (tester) async {
      final (calls, _) = await _pump(tester, 'Active', parameters: geofenceOn, geoLat: 14.4235, geoLng: 121.0346);
      await tester.tap(find.byKey(const Key('startCall')));
      await tester.pumpAndSettle();
      final r = calls.record('C1')!;
      expect(r.startLat, 14.4231);
      expect(r.isInsideGeo, isTrue);
      expect(r.deviationM, closeTo(44.5, 1));
      expect(find.textContaining('Inside · 4'), findsOneWidget);
    });

    testWidgets('outside the geofence: blocked with the distance', (tester) async {
      final (calls, _) = await _pump(tester, 'Active', parameters: geofenceOn, geoLat: 14.4331, geoLng: 121.0346);
      await tester.tap(find.byKey(const Key('startCall')));
      await tester.pumpAndSettle();
      expect(find.text('Outside the geofence'), findsOneWidget);
      expect(find.textContaining('allowed within 100 m'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(calls.record('C1'), isNull);
    });

    testWidgets('geofence off: far away still starts, recorded as outside', (tester) async {
      final (calls, _) = await _pump(tester, 'Active', geoLat: 14.4331, geoLng: 121.0346);
      await tester.tap(find.byKey(const Key('startCall')));
      await tester.pumpAndSettle();
      expect(calls.isOngoing('C1'), isTrue);
      expect(calls.record('C1')!.isInsideGeo, isFalse);
    });

    testWidgets('no location with the geofence off: can start without it', (tester) async {
      final (calls, _) = await _pump(tester, 'Active',
          location: FakeLocationService(const LocationResult.problem(LocationProblem.serviceOff)));
      await tester.tap(find.byKey(const Key('startCall')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Location is turned off'), findsOneWidget);
      await tester.tap(find.text('Start without'));
      await tester.pumpAndSettle();
      expect(calls.isOngoing('C1'), isTrue);
      expect(calls.record('C1')!.startLat, 0);
    });

    testWidgets('no location with the geofence on: cannot start', (tester) async {
      final location = FakeLocationService(const LocationResult.problem(LocationProblem.deniedForever));
      final (calls, _) =
          await _pump(tester, 'Active', parameters: geofenceOn, geoLat: 14.4235, geoLng: 121.0346, location: location);
      await tester.tap(find.byKey(const Key('startCall')));
      await tester.pumpAndSettle();
      expect(find.text('Start without'), findsNothing);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(location.settingsOpened, [LocationProblem.deniedForever]);
      expect(calls.record('C1'), isNull);
    });

    testWidgets('a fix less accurate than allowed asks to retry', (tester) async {
      final location = FakeLocationService(
          LocationResult.fix(GeoFix(lat: 14.4231, lng: 121.0346, accuracyM: 350, time: DateTime(2026, 11, 28))));
      final (calls, _) = await _pump(tester, 'Active', location: location);
      await tester.tap(find.byKey(const Key('startCall')));
      await tester.pumpAndSettle();
      expect(find.text('Location not accurate enough'), findsOneWidget);
      await tester.tap(find.text('Use anyway'));
      await tester.pumpAndSettle();
      expect(calls.isOngoing('C1'), isTrue);
      expect(calls.record('C1')!.startAccuracyM, 350);
    });
  });

  group('Start call photo', () {
    const photoOn = {'START_CALL_PHOTO_REQUIRED': true};

    testWidgets('takes a photo, starts the call and uploads it', (tester) async {
      final photos = FakePhotoService();
      final (calls, outbox) = await _pump(tester, 'Active', parameters: photoOn, photos: photos);
      await tester.tap(find.byKey(const Key('startCall')));
      await tester.pumpAndSettle();
      expect(find.text('Start call photo'), findsOneWidget);
      expect(find.byKey(const Key('photoPreview')), findsOneWidget);
      await tester.tap(find.byKey(const Key('usePhoto')));
      await tester.pumpAndSettle();
      expect(calls.isOngoing('C1'), isTrue);
      await calls.lastPhotoUpload;
      expect(outbox.posted, ['/api/v1/route/start-call-photo']);
      final body = outbox.bodies.single;
      expect(body['customer_number'], 'C1');
      expect(body['control_number'], 'CN1');
      expect(body['lat'], 14.4231);
      expect((body['photo'] as String).startsWith('data:image/jpeg;base64,'), isTrue);
      expect(calls.record('C1')!.photoId, body['mobile_photo_id']);
    });

    testWidgets('no photo: the call does not start', (tester) async {
      final (calls, outbox) = await _pump(tester, 'Active', parameters: photoOn, photos: FakePhotoService(cancel: true));
      await tester.tap(find.byKey(const Key('startCall')));
      await tester.pumpAndSettle();
      expect(find.text('No photo yet.'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(calls.record('C1'), isNull);
      expect(outbox.posted, isEmpty);
    });
  });

  testWidgets('End call without an order asks for the no-order reason and sends it', (tester) async {
    final (calls, outbox) = await _pump(tester, 'Active');
    await tester.tap(find.byKey(const Key('startCall')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('endCall')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('No-order feedback'), findsOneWidget);
    await tester.tap(find.byKey(const Key('reason-ES')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('saveFeedback')));
    await tester.pumpAndSettle();

    expect(outbox.posted, ['/api/v1/route/feedback']);
    expect(outbox.bodies.single['reason_code'], 'ES');
    expect(outbox.bodies.single['reason_desc'], 'Enough Stock');
    expect(outbox.bodies.single['item_number'], '000020');
    expect(calls.isCompleted('C1'), isTrue);
    expect(calls.record('C1')!.hasFeedback, isTrue);
    expect(find.text('open'), findsOneWidget); // back on the screen the call was opened from
  });

  testWidgets('Order details shows a sent order read-only', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final record = CallRecord(
      customerNumber: 'C1',
      status: CallStatus.completed,
      startTime: '2026-11-28 09:00:00',
      endTime: '2026-11-28 09:20:00',
      isInsideGeo: true,
      deviationM: 44.48,
      draft: OrderDraft(
        shipToAddress: 'ALABANG ZAPOTE RD.',
        distributionCenter: '2130',
        deliveryDate: DateTime(2026, 11, 30),
        lines: [
          OrderLine(sapNumber: 'M1', description: 'Cola 8oz', unit: 'CS', wsp: 196, discountTotal: -9,
              pickupDiscount: 0, netInventory: 40, quantity: 2),
        ],
      ),
      orderStatus: OrderStatus.submitted,
      orderMessage: 'Order submitted. SAP: STUBBED',
    );
    await tester.pumpWidget(MaterialApp(home: OrderDetailsScreen(record: record, outletName: 'UPHR - LAS PINAS')));
    await tester.pumpAndSettle();
    expect(find.text('Order details'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('Cola 8oz'), findsOneWidget);
    expect(find.text('Order submitted. SAP: STUBBED'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('summaryTotal'))).data, '₱ 374.00');
    await tester.scrollUntilVisible(find.text('Inside · 44 m'), 200);
    expect(find.text('Inside · 44 m'), findsOneWidget);
  });
}
