import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sfa_mobile/core/api_client.dart';
import 'package:sfa_mobile/core/app_parameters.dart';
import 'package:sfa_mobile/core/location_service.dart';
import 'package:sfa_mobile/core/offline_store.dart';
import 'package:sfa_mobile/core/online_api.dart';
import 'package:sfa_mobile/core/outbox.dart';
import 'package:sfa_mobile/features/auth/auth_state.dart';
import 'package:sfa_mobile/features/calls/call_navigation.dart';
import 'package:sfa_mobile/features/calls/call_state.dart';
import 'package:sfa_mobile/features/calls/order_draft.dart';
import 'package:sfa_mobile/features/calls/payment_collection.dart';
import 'package:sfa_mobile/features/calls/promo_rules.dart';
import 'package:sfa_mobile/features/calls/stock_activities.dart';
import 'package:sfa_mobile/features/calls/subsidiary_ledger_screen.dart';
import 'package:sfa_mobile/features/master_data/master_data_state.dart';
import 'package:sfa_mobile/features/more/order_status_screen.dart';
import 'package:sfa_mobile/features/more/route_day_screen.dart';
import 'package:sfa_mobile/features/route_calls/route_call.dart';

import 'helpers.dart';

class FakeOnlineApi extends OnlineApi {
  final List<String> asked = [];
  ApiEnvelope Function(String path, Map<String, dynamic> args) answer =
      (_, __) => ApiEnvelope(code: 200, status: 'Success', message: 'ok', data: const []);

  @override
  Future<ApiEnvelope> get(String path, [Map<String, dynamic> query = const {}]) async {
    asked.add(path);
    return answer(path, query);
  }

  @override
  Future<ApiEnvelope> post(String path, Map<String, dynamic> body) async {
    asked.add(path);
    return answer(path, body);
  }
}

const _routeCall = {
  'customer_number': 'C1',
  'outlet_name': 'UPHR - LAS PINAS',
  'control_number': 'CN1',
  'item_number': '000020',
  'call_date': '2026-11-28 00:00:00.000',
  'sales_office': '2130',
  'credit_limit': 50000,
  'credit_balance': 20000,
};

Map<String, dynamic> _data() => {
      'receivables': [
        {'customer_number': 'C1', 'doc_number': 'INV2', 'doc_type': 'RV', 'amount': '300', 'date_netdue': '2026-11-20'},
        {'customer_number': 'C1', 'doc_number': 'INV1', 'doc_type': 'RV', 'amount': '500', 'date_netdue': '2026-11-10'},
        {'customer_number': 'C1', 'doc_number': 'CM1', 'doc_type': 'DG', 'amount': '-50', 'date_netdue': '2026-11-01'},
        {'customer_number': 'C2', 'doc_number': 'X', 'doc_type': 'RV', 'amount': '999'},
      ],
      'empties_pullout_tab': [
        {
          'customer_number': 'C1',
          'empties_pullout': [
            {'id': 4, 'sap_number': 'E1', 'product_description': 'Shell 8oz', 'unit_price': 50, 'case_config': 'CS', 'quantity': 3},
          ],
        }
      ],
      'sales_returns': [
        {'id': 7, 'customer_number': 'C1', 'materials_id': 'M1', 'product_description': 'Cola 8oz', 'quantity': 2, 'reason': 'AA-Expired', 'case_config': 'CS', 'unit_price': 150},
      ],
      'inventory': [
        {'sap_number': 'M1', 'sku': 'Cola 8oz', 'case': 'CS', 'unit_price': '150', 'type': 'FERT'},
        {'sap_number': 'E2', 'sku': 'Shell 1L', 'case': 'CS', 'unit_price': '80', 'type': 'LEER'},
      ],
      'inventory_reason': ['AA-Expired', 'AN-Breakages'],
      'customer_promo': [
        {'customer_number': 'C1', 'promo_code': 'P1'},
        {'customer_number': 'C1', 'promo_code': 'P2'},
      ],
      'promo_discount': [
        {
          'promo_discount': [
            {'program_code': 'P1', 'promo_name': 'Buy 10 get 1', 'promo_typ': 'A', 'promo_control': 'B', 'sap_number': 'M1',
             'min_quantity': 10, 'buy_set_increment': 10,
             'free_sku': [{'sap_number': 'F1', 'sku_desc': 'Cola 8oz free', 'free_quantity': 1, 'uom': 'CS'}]},
            {'program_code': 'P2', 'promo_name': '5 off', 'promo_typ': 'B', 'promo_control': 'A', 'discount_type': 'A',
             'sap_number': 'M1', 'amount': 5, 'scale_quantity': 1, 'min_quantity': 0},
            {'program_code': 'P9', 'promo_name': 'Not this customer', 'promo_typ': 'B', 'sap_number': 'M1', 'amount': 99, 'scale_quantity': 1},
          ],
        }
      ],
      'non_sales_activities': [
        {'reason_code': 'OA', 'reason_desc': 'Owner Absent', 'TypeCD': 'Feedback', 'RequiredKeyTxt': '0'},
        {'reason_code': 'MT', 'reason_desc': 'Meeting', 'TypeCD': 'NonSls', 'RequiredKeyTxt': '0'},
      ],
    };

OrderLine _line(int qty) => OrderLine(
    sapNumber: 'M1', description: 'Cola 8oz', unit: 'CS', wsp: 196, discountTotal: -9, pickupDiscount: 0, netInventory: 99, quantity: qty);

Future<(CallState, FakeOutbox)> _pumpScreen(WidgetTester tester, Widget Function() screen) async {
  LocationService.instance = FakeLocationService();
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final auth = signedInAuth();
  final masterData = MasterDataState(auth: auth, repository: FakeMasterDataRepository(), store: InMemoryOfflineStore())
    ..data = _data()
    ..parameters = const AppParameters();
  final outbox = FakeOutbox();
  final calls = CallState(auth: auth, outbox: outbox, store: InMemoryOfflineStore());
  await calls.startCall('C1');
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthState>.value(value: auth),
      ChangeNotifierProvider<Outbox>.value(value: outbox),
      ChangeNotifierProvider<MasterDataState>.value(value: masterData),
      ChangeNotifierProvider<CallState>.value(value: calls),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(child: TextButton(onPressed: () => pushCallScreen(context, screen()), child: const Text('open'))),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (calls, outbox);
}

final _ctx = CallContext(RouteCall.fromJson(Map<String, dynamic>.from(_routeCall)));

void main() {
  group('payment collection rules', () {
    test('open invoices: the customer\'s RV/RC/DR/D with a balance, oldest due first', () {
      final inv = openInvoicesFor(_data(), 'C1');
      expect(inv.map((i) => i.docNumber), ['INV1', 'INV2']);
    });

    test('auto apply fills the oldest first', () {
      final inv = openInvoicesFor(_data(), 'C1');
      autoApply(inv, 600);
      expect(inv.map((i) => i.applied), [500, 100]);
    });

    test('problems', () {
      final inv = openInvoicesFor(_data(), 'C1');
      expect(paymentProblem(orNumber: '', payments: [PaymentEntry.cash(1)], invoices: inv), contains('receipt'));
      expect(paymentProblem(orNumber: '12a', payments: [PaymentEntry.cash(1)], invoices: inv), contains('digits'));
      expect(paymentProblem(orNumber: '12', payments: const [], invoices: inv), contains('at least one'));
      expect(paymentProblem(orNumber: '12', payments: [PaymentEntry.cash(1), PaymentEntry.cash(2)], invoices: inv),
          contains('one cash'));
      inv.first.applied = 600;
      expect(paymentProblem(orNumber: '12', payments: [PaymentEntry.cash(1000)], invoices: inv), contains('more than its balance'));
      inv.first.applied = 400;
      expect(paymentProblem(orNumber: '12', payments: [PaymentEntry.cash(100)], invoices: inv), contains('cannot be more'));
      expect(paymentProblem(orNumber: '12', payments: [PaymentEntry.cash(400)], invoices: inv), isNull);
    });

    test('payload as route/add-payment expects', () {
      final inv = openInvoicesFor(_data(), 'C1')..first.applied = 250;
      final body = paymentPayload(
        employeeId: 'E1',
        routeCall: Map<String, dynamic>.from(_routeCall),
        orNumber: ' 123 ',
        orDate: DateTime(2026, 11, 28),
        payments: [
          PaymentEntry.cash(100),
          PaymentEntry.check(
              amount: 200, bank: 'BDO', branch: 'Alabang', accountNumber: '1', chequeNumber: '55', chequeDate: DateTime(2026, 12, 1)),
        ],
        invoices: inv,
      );
      expect(body['or_number'], '123');
      expect(body['or_date'], '2026-11-28');
      expect(body['sales_office'], '2130');
      expect(body['collection'], [
        {'mode': 'cash', 'amount': 100},
        {'mode': 'check', 'bank': 'BDO', 'branch': 'Alabang', 'account_number': '1', 'cheque_amount': 200, 'cheque_number': '55', 'cheque_date': '2026-12-01'},
        {'mode': 'invoice', 'invoice_amount': 250, 'invoice': 'INV1'},
      ]);
    });
  });

  group('empties pullout and sales return payloads', () {
    test('empties: changed, added and removed SKUs', () {
      final before = emptiesFor(_data(), 'C1');
      final after = [before.first.copy()..quantity = 5, StockLine(sapNumber: 'E2', description: 'Shell 1L', caseConfig: 'CS', unitPrice: 80, quantity: 1)];
      final c = (emptiesPayload('C1', before, after)['customer_data'] as List).first as Map;
      expect(c['empties_pullout'], [
        {'materials_id': 'E1', 'quantity': 5, 'unit_price': 50},
        {'materials_id': 'E2', 'quantity': 1, 'unit_price': 80},
      ]);
      expect(c['empties_deleted'], isEmpty);
      final removed = (emptiesPayload('C1', before, const [])['customer_data'] as List).first as Map;
      expect(removed['empties_deleted'], [{'materials_id': 'E1'}]);
    });

    test('sales return: new lines go with id 0, removed ones by id', () {
      final before = salesReturnsFor(_data(), 'C1');
      expect(before.single.id, 7);
      final body = salesReturnPayload('C1', before, [
        StockLine(sapNumber: 'M1', description: 'Cola', caseConfig: 'CS', unitPrice: 150, quantity: 1, reason: 'AN-Breakages'),
      ]);
      expect(body['save_products'], [
        {'id': 0, 'materials_id': 'M1', 'unit_price': 150, 'case_config': 'CS', 'quantity': 1, 'reason': 'AN-Breakages'},
      ]);
      expect(body['remove_items'], [{'materials_id': 'M1', 'id': 7}]);
    });
  });

  group('promos', () {
    test('only the customer\'s promos, and only when the line qualifies', () {
      final promos = customerPromos(_data(), 'C1');
      expect(promos.map((p) => p['program_code']), ['P1', 'P2']);
      expect(promosForLine(promos, _line(9)).map((p) => p['program_code']), ['P2']); // free goods needs 10
      expect(promosForLine(promos, _line(25)).map((p) => p['program_code']), ['P1', 'P2']);
    });

    test('free goods: one free per full set', () {
      final p = customerPromos(_data(), 'C1').first;
      final applied = applyPromo(p, _line(25));
      expect(applied.freeQuantity, 2);
      expect(applied.freeSap, 'F1');
      expect(applied.amount, 0);
    });

    test('a replacing discount promo drops the regular discount and adds its own', () {
      final draft = OrderDraft(lines: [_line(10)]);
      expect(draft.netGross, 196 * 10 - 9 * 10);
      final p = customerPromos(_data(), 'C1').last;
      draft.lines.first.promo = applyPromo(p, draft.lines.first);
      expect(draft.netGross, 196 * 10); // regular discount replaced
      expect(draft.promoDiscount, 50);
      expect(draft.totalEstimated, 196 * 10 - 50);
      final line = draft.orderLinesPayload().single;
      expect(line['is_replacement'], '1');
      expect(line['promo_code'], 'P2');
      final again = OrderDraft.fromJson(draft.toJson());
      expect(again.lines.first.promo!.code, 'P2');
    });

    test('percentage promo', () {
      final applied = applyPromo({'program_code': 'X', 'promo_typ': 'D', 'discount_type': 'B', 'amount': 10}, _line(2));
      expect(applied.amount, closeTo(39.2, 0.001));
    });
  });

  test('subsidiary ledger totals', () {
    final l = ledgerFor(_data(), 'C1', DateTime(2026, 11, 15));
    expect(l.entries.length, 3);
    expect(l.balance, 750);
    expect(l.overdue, 500); // INV1 due 10 Nov; the credit memo is not counted as overdue
  });

  testWidgets('Payment collection: cash, auto apply, save', (tester) async {
    final (calls, outbox) = await _pumpScreen(tester, () => PaymentCollectionScreen(ctx: _ctx));
    await tester.enterText(find.byKey(const Key('orNumber')), '9001');
    await tester.tap(find.byKey(const Key('addPayment')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('paymentAmount')), '600');
    await tester.tap(find.byKey(const Key('paymentAdd')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('autoApply')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('savePayment')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(outbox.posted, ['/api/v1/route/add-payment']);
    expect((outbox.bodies.single['collection'] as List).length, 3); // cash + 2 invoices
    expect(calls.activityDone('C1', CallActivity.payment), isTrue);
    expect(calls.canCancel('C1'), isFalse);
  });

  testWidgets('Empties pullout: change a quantity and save', (tester) async {
    final (calls, outbox) = await _pumpScreen(tester, () => EmptiesPulloutScreen(ctx: _ctx));
    expect(find.text('Shell 8oz'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('stockQty-E1')), '6');
    await tester.pump();
    await tester.tap(find.byKey(const Key('stockSave')));
    await tester.pumpAndSettle();
    expect(outbox.posted, ['/api/v1/empties_pullout/save']);
    expect(calls.activityDone('C1', CallActivity.empties), isTrue);
  });

  testWidgets('Order status lists the orders (online)', (tester) async {
    final api = FakeOnlineApi()
      ..answer = (path, body) => ApiEnvelope(code: 200, status: 'Success', message: 'Result(s) Found.', data: {
            'order_list': [
              {'outlet_name': 'UPHR - LAS PINAS', 'customer_number': 'C1', 'sales_order_number': '4500001', 'order_status': 'Delivered', 'total_amount': 374, 'quantity': 2},
            ],
            'page': 1,
            'last_page': 1,
          });
    OnlineApi.instance = api;
    addTearDown(() => OnlineApi.instance = OnlineApi());
    await _pumpScreen(tester, () => const OrderStatusScreen());
    expect(api.asked, ['/api/v1/order/list-status']);
    expect(find.text('UPHR - LAS PINAS'), findsOneWidget);
    expect(find.text('Delivered'), findsOneWidget);
  });

  testWidgets('Order status without a connection offers a retry', (tester) async {
    final api = FakeOnlineApi()..answer = (_, __) => ApiEnvelope(code: 0, message: 'offline');
    OnlineApi.instance = api;
    addTearDown(() => OnlineApi.instance = OnlineApi());
    await _pumpScreen(tester, () => const OrderStatusScreen());
    expect(find.byKey(const Key('onlineRetry')), findsOneWidget);
  });

  testWidgets('Route day: begin route, a non-sales activity, end route', (tester) async {
    final store = InMemoryOfflineStore();
    final (_, outbox) = await _pumpScreen(tester, () => RouteDayScreen(store: store));
    await tester.tap(find.byKey(const Key('beginRoute')));
    await tester.pumpAndSettle();
    expect(outbox.posted, ['/api/v1/route/end-route']);
    expect(outbox.bodies.last['start_lat'], 14.4231);

    await tester.tap(find.byKey(const Key('startNonSales')));
    await tester.pumpAndSettle();
    expect(find.text('Owner Absent'), findsNothing); // feedback reasons are not non-sales
    await tester.tap(find.text('Meeting'));
    await tester.pump();
    await tester.tap(find.text('Start activity'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('endRoute')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ongoing non-sales'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End activity'));
    await tester.pumpAndSettle();
    expect(outbox.posted.last, '/api/v1/route/non-sales-activity');
    expect(outbox.bodies.last['NonCD'], 'MT');

    await tester.tap(find.byKey(const Key('endRoute')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End route').last);
    await tester.pumpAndSettle();
    expect(outbox.posted.last, '/api/v1/route/end-route');
    expect(outbox.bodies.last['end_time'], isNotNull);
    final saved = await RouteDay.load(store, 'E1', DateTime.now());
    expect(saved.ended, isTrue);
  });
}
