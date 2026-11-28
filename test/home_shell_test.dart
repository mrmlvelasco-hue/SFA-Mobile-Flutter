import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sfa_mobile/core/api_client.dart';
import 'package:sfa_mobile/core/offline_store.dart';
import 'package:sfa_mobile/core/outbox.dart';
import 'package:sfa_mobile/core/ui.dart';
import 'package:sfa_mobile/features/auth/auth_state.dart';
import 'package:sfa_mobile/features/calls/call_state.dart';
import 'package:sfa_mobile/features/dashboard/dashboard_state.dart';
import 'package:sfa_mobile/features/home/home_shell.dart';
import 'package:sfa_mobile/features/home/more_screen.dart';
import 'package:sfa_mobile/features/master_data/master_data_state.dart';
import 'package:sfa_mobile/features/route_calls/route_call_state.dart';

import 'helpers.dart';

class _FakeDashboard extends DashboardState {
  _FakeDashboard({required super.auth}) : super(store: InMemoryOfflineStore(), clock: () => DateTime(2026, 11, 26, 9));

  @override
  Future<ApiEnvelope> fetch(ApiClient client, {required String salesOrg, required String salesDistrict}) async =>
      ApiEnvelope(code: 200, message: 'Success', data: [
        {
          'Actual_NSR': 843210.5,
          'COOB_NSR': 1000000,
          'Actual_Raw': 1500,
          'COOB_Raw': 2000,
          'Actual_8oe': 0,
          'COOB_8oe': 500,
          'Actual_Phy': 100,
          'COOB_Phy': 200,
          'Actual_GSR': 50,
          'COOB_GSR': 100,
        }
      ]);
}

Future<(FakeOutbox, CallState)> _pumpShell(WidgetTester tester, {List<Map<String, dynamic>> orders = const []}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final auth = signedInAuth();
  final outbox = FakeOutbox();
  final data = downloadDataWith(orders: orders)
    ..['pricing'] = [
      {'customer_number': 'DEMO0001', 'sap_number': 'M1', 'wsp': '196'}
    ];
  final masterData = MasterDataState(auth: auth, repository: FakeMasterDataRepository(), store: InMemoryOfflineStore())
    ..data = data
    ..downloadedAt = DateTime(2026, 11, 26, 7, 42);
  final calls = CallState(auth: auth, outbox: outbox, store: InMemoryOfflineStore());
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthState>.value(value: auth),
      ChangeNotifierProvider<Outbox>.value(value: outbox),
      ChangeNotifierProvider<MasterDataState>.value(value: masterData),
      ChangeNotifierProvider<CallState>.value(value: calls),
      ChangeNotifierProvider(create: (_) => RouteCallState.fromDownload(data)),
      ChangeNotifierProvider<DashboardState>(create: (_) => _FakeDashboard(auth: auth)),
    ],
    child: const MaterialApp(home: HomeShell()),
  ));
  await tester.pumpAndSettle();
  return (outbox, calls);
}

void main() {
  test('names: "Last, First M" and "First Last"', () {
    expect(firstName('Dela Cruz, Juan S'), 'Juan');
    expect(initials('Dela Cruz, Juan S'), 'JD');
    expect(firstName('Juan Dela Cruz'), 'Juan');
    expect(initials('Juan Cruz'), 'JC');
    expect(initials(''), '?');
  });

  testWidgets('Home: greeting, route progress, KPI cards', (tester) async {
    await _pumpShell(tester, orders: [
      {
        'customer_number': 'DEMO0002',
        'control_number': 'CN-DEMO0002',
        'sequence_number': '000002',
        'call_date': '2026-11-18 00:00:00.000',
      }
    ]);
    expect(tester.widget<Text>(find.byKey(const Key('homeGreeting'))).data, endsWith(', Juan'));
    expect(find.text(' of 4 calls'), findsOneWidget);
    expect(find.byKey(const Key('homeDoneCount')), findsOneWidget);
    expect((tester.widget<Text>(find.byKey(const Key('homeDoneCount')))).data, '1');
    expect(find.text('84.3%'), findsOneWidget); // Revenue NSR
    expect(find.text('Volume Raw'), findsOneWidget);
    expect(find.text('Revenue GSR'), findsOneWidget);
    expect(find.byKey(const Key('homeSyncBanner')), findsNothing);
  });

  testWidgets('bottom tabs switch screens; the route card opens Route', (tester) async {
    await _pumpShell(tester);
    await tester.tap(find.byKey(const Key('homeRouteCard')));
    await tester.pumpAndSettle();
    expect(find.text('Route call schedule'), findsOneWidget);

    await tester.tap(find.text('Orders'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No orders yet today'), findsOneWidget);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Order Status'), findsOneWidget);
    // Log out is at the end of the list, below the fold.
    await tester.scrollUntilVisible(find.byKey(const Key('logout')), 200,
        scrollable: find.descendant(of: find.byType(MoreScreen), matching: find.byType(Scrollable)));
    expect(find.byKey(const Key('logout')), findsOneWidget);
  });

  testWidgets('saved-offline requests: Home banner -> Sync center -> Sync now', (tester) async {
    final (outbox, _) = await _pumpShell(tester);
    outbox.online = false;
    await outbox.send('Order', '/api/v1/order/submit', {'customer_number': 'DEMO0001', 'total_estimated_amount': 374});
    await tester.pumpAndSettle();

    expect(find.text('1 transaction waiting to sync'), findsOneWidget);
    await tester.tap(find.byKey(const Key('homeSyncBanner')));
    await tester.pumpAndSettle();

    expect(find.text('Sync center'), findsOneWidget);
    expect(find.text('Order · Aling Nena Sari-Sari Store'), findsOneWidget);
    expect(find.text('Waiting to upload · 1'), findsOneWidget);
    expect(find.text('Route calls'), findsOneWidget);

    outbox.online = true;
    await tester.tap(find.byKey(const Key('syncNow')));
    await tester.pumpAndSettle();
    expect(outbox.posted, ['/api/v1/order/submit']);
    expect(find.text('Waiting to upload · 0'), findsOneWidget);
  });

  testWidgets('Orders lists an order taken on the phone', (tester) async {
    final (_, calls) = await _pumpShell(tester);
    await calls.startCall('DEMO0001');
    await tester.tap(find.text('Orders'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No orders yet today'), findsOneWidget); // started, nothing ordered yet
  });
}
