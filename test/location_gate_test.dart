import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sfa_mobile/core/app_parameters.dart';
import 'package:sfa_mobile/core/location_service.dart';
import 'package:sfa_mobile/core/offline_store.dart';
import 'package:sfa_mobile/features/home/location_gate.dart';
import 'package:sfa_mobile/features/master_data/master_data_state.dart';

import 'helpers.dart';

Future<FakeLocationService> _pump(WidgetTester tester, {required bool required, LocationProblem? problem}) async {
  final location = FakeLocationService()..problem = problem;
  LocationService.instance = location;
  final masterData = MasterDataState(auth: signedInAuth(), repository: FakeMasterDataRepository(), store: InMemoryOfflineStore())
    ..parameters = AppParameters({'LOCATION_GPS_REQUIRED': required});
  await tester.pumpWidget(ChangeNotifierProvider<MasterDataState>.value(
    value: masterData,
    child: const MaterialApp(home: LocationGate(child: Scaffold(body: Text('app')))),
  ));
  await tester.pumpAndSettle();
  return location;
}

void main() {
  testWidgets('location off while required: the app is covered until it is on', (tester) async {
    final location = await _pump(tester, required: true, problem: LocationProblem.serviceOff);
    expect(find.byKey(const Key('locationGate')), findsOneWidget);
    expect(find.text('Turn on location'), findsOneWidget);

    await tester.tap(find.text('Open location settings'));
    await tester.pumpAndSettle();
    expect(location.settingsOpened, [LocationProblem.serviceOff]);

    location.problem = null;
    await tester.tap(find.text('Check again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('locationGate')), findsNothing);
  });

  testWidgets('not required: no gate even with location off', (tester) async {
    await _pump(tester, required: false, problem: LocationProblem.serviceOff);
    expect(find.byKey(const Key('locationGate')), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('location on: no gate', (tester) async {
    await _pump(tester, required: true);
    expect(find.byKey(const Key('locationGate')), findsNothing);
  });
}
