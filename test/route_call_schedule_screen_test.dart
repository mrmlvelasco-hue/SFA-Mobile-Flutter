import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sfa_mobile/core/location_service.dart';
import 'package:sfa_mobile/core/offline_store.dart';
import 'package:sfa_mobile/core/outbox.dart';
import 'package:sfa_mobile/features/calls/call_state.dart';
import 'package:sfa_mobile/features/master_data/master_data_state.dart';
import 'package:sfa_mobile/features/route_calls/route_call_schedule_screen.dart';
import 'package:sfa_mobile/features/route_calls/route_call_state.dart';

import 'helpers.dart';

Future<RouteCallState> _pumpScreen(WidgetTester tester,
    {List<Map<String, dynamic>> orders = const [],
    CallState? calls,
    FakeOutbox? outbox,
    Map<String, (double, double)> geo = const {}}) async {
  LocationService.instance = FakeLocationService();
  // A phone-sized screen (the default 800x600 test surface is shorter than the header + list).
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final data = downloadDataWith(orders: orders);
  for (final call in (data['route_calls'] as Map)['list'] as List) {
    final g = geo[(call as Map)['customer_number']];
    if (g != null) {
      call['geo_lat'] = g.$1;
      call['geo_lng'] = g.$2;
    }
  }
  final state = RouteCallState.fromDownload(data);
  final auth = signedInAuth();
  final box = outbox ?? FakeOutbox();
  final masterData = MasterDataState(auth: auth, repository: FakeMasterDataRepository(), store: InMemoryOfflineStore())
    ..data = data;
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<Outbox>.value(value: box),
      ChangeNotifierProvider<MasterDataState>.value(value: masterData),
      ChangeNotifierProvider<CallState>.value(
          value: calls ?? CallState(auth: auth, outbox: box, store: InMemoryOfflineStore())),
      ChangeNotifierProvider<RouteCallState>.value(value: state),
    ],
    child: const MaterialApp(home: Scaffold(body: RouteCallScheduleScreen())),
  ));
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('lists scheduled customers from the downloaded data, numbered in route order', (tester) async {
    await _pumpScreen(tester);

    expect(find.text('Aling Nena Sari-Sari Store'), findsOneWidget);
    expect(find.text('Ate Lorna Grocery'), findsOneWidget);
    expect(find.text('Tindahan ni Mang Pepe'), findsNothing, reason: 'unscheduled');
    expect(find.text('01'), findsOneWidget);
    expect(find.text('04'), findsOneWidget);
    expect(find.text('Displaying 4 Customer'), findsOneWidget);
  });

  testWidgets('marks a customer with a matching order as Ordered', (tester) async {
    await _pumpScreen(tester, orders: [
      {
        'customer_number': 'DEMO0002',
        'control_number': 'CN-DEMO0002',
        'sequence_number': '000002',
        'call_date': '2026-11-18 00:00:00.000',
      }
    ]);

    expect(find.text('Ordered'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('routeCall-DEMO0002')), matching: find.text('Ordered')), findsOneWidget);
    expect(find.text('Done 1'), findsOneWidget);
    expect(find.text('Pending 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('statusDone')));
    await tester.pumpAndSettle();
    expect(find.text('Displaying 1 Customer'), findsOneWidget);
    await tester.tap(find.byKey(const Key('statusPending')));
    await tester.pumpAndSettle();
    expect(find.text('Displaying 3 Customer'), findsOneWidget);
    expect(find.byKey(const Key('routeCall-DEMO0002')), findsNothing);
  });

  testWidgets('switching to Unscheduled shows only unscheduled customers', (tester) async {
    await _pumpScreen(tester);

    await tester.tap(find.text('Unscheduled'));
    await tester.pumpAndSettle();

    expect(find.text('Tindahan ni Mang Pepe'), findsOneWidget);
    expect(find.text('Aling Nena Sari-Sari Store'), findsNothing);
    expect(find.text('Displaying 1 Customer'), findsOneWidget);
  });

  testWidgets('search narrows the list by outlet name', (tester) async {
    await _pumpScreen(tester);

    await tester.enterText(find.byKey(const Key('customerSearch')), 'grocery');
    await tester.pumpAndSettle();

    expect(find.text('Ate Lorna Grocery'), findsOneWidget);
    expect(find.text('JM Mini Mart'), findsNothing);
  });

  testWidgets('tapping a customer opens Customer Master Data', (tester) async {
    await _pumpScreen(tester);

    await tester.tap(find.byKey(const Key('routeCall-DEMO0001')));
    await tester.pumpAndSettle();

    expect(find.text('Aling Nena Sari-Sari Store'), findsOneWidget);
    expect(find.text('Call activities'), findsNothing); // not started yet
    expect(find.byKey(const Key('startCall')), findsOneWidget);
  });

  testWidgets('a call started on this phone shows as ongoing, an ended one as done', (tester) async {
    final auth = signedInAuth();
    final outbox = FakeOutbox();
    final calls = CallState(auth: auth, outbox: outbox, store: InMemoryOfflineStore());
    await calls.startCall('DEMO0001');
    await _pumpScreen(tester, calls: calls, outbox: outbox);
    expect(find.descendant(of: find.byKey(const Key('routeCall-DEMO0001')), matching: find.text('In call')),
        findsOneWidget);

    await calls.endCall({'customer_number': 'DEMO0001'});
    await tester.pumpAndSettle();
    // Ended without an order.
    expect(find.descendant(of: find.byKey(const Key('routeCall-DEMO0001')), matching: find.text('No order')), findsOneWidget);
  });

  testWidgets('the map shows the listed customers as numbered pins; a pin opens the call', (tester) async {
    await _pumpScreen(tester, geo: {'DEMO0001': (14.4235, 121.0346), 'DEMO0002': (14.4300, 121.0400)});
    await tester.tap(find.byKey(const Key('mapToggle')));
    await tester.pumpAndSettle();

    expect(find.textContaining('No map background'), findsOneWidget); // no tile URL in the test
    expect(find.text('2 of 4 customers have no saved location and are not on the map.'), findsOneWidget);
    expect(find.text('Displaying 4 Customer'), findsNothing); // the list is replaced by the map

    await tester.tap(find.text('01'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mapStopCard')), findsOneWidget);
    expect(find.text('Aling Nena Sari-Sari Store'), findsOneWidget);
    expect(find.textContaining('away'), findsOneWidget); // the fake fix is ~44 m from DEMO0001

    await tester.tap(find.byKey(const Key('mapOpenCall')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('startCall')), findsOneWidget);
  });

  testWidgets('the map button switches back to the list', (tester) async {
    await _pumpScreen(tester);
    await tester.tap(find.byKey(const Key('mapToggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mapToggle')));
    await tester.pumpAndSettle();
    expect(find.text('Displaying 4 Customer'), findsOneWidget);
  });
}
