// Replaces the counter-app sample that `flutter create .` writes here (it refers to a `MyApp`
// class this app doesn't have). Keeping a file at this path stops `flutter create` from adding
// the sample back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sfa_mobile/core/app_theme.dart';
import 'package:sfa_mobile/core/ui.dart';

void main() {
  testWidgets('the app theme builds and the shared widgets render', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: Column(children: [
          PageHeader(title: 'Route call schedule'),
          StatusPill('Ordered', tone: Tone.success),
          SfaCard(child: Text('Card')),
        ]),
      ),
    ));
    expect(find.text('Route call schedule'), findsOneWidget);
    expect(find.text('Ordered'), findsOneWidget);
    expect(find.text('Card'), findsOneWidget);
  });
}
