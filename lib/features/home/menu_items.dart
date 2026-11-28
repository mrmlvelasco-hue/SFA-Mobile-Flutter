import 'package:flutter/widgets.dart';

import '../more/account_screens.dart';
import '../more/order_status_screen.dart';
import '../more/performance_screens.dart';
import '../more/route_day_screen.dart';
import '../more/stock_screens.dart';

/// The RN app's drawer sections. Home, Route, Orders and Sync are bottom tabs; the call
/// activities (sales order, outlet inventory, payment collection, empties pullout, sales return,
/// subsidiary ledger, product display) are on the customer's call screen; the rest are here.
class MenuItem {
  final String label;
  final String tag;
  final String note;
  final Widget Function() builder;

  const MenuItem({required this.label, required this.tag, required this.note, required this.builder});
}

final List<MenuItem> moreMenuItems = [
  MenuItem(label: 'Route day', tag: 'RD', note: 'Begin / end route, non-sales activities', builder: () => const RouteDayScreen()),
  MenuItem(label: 'Order status', tag: 'OS', note: 'Your orders of the last 7 days in SAP', builder: () => const OrderStatusScreen()),
  MenuItem(label: 'DC inventory', tag: 'DC', note: 'Stock per distribution center', builder: () => const DcInventoryScreen()),
  MenuItem(label: 'Floor stock inventory', tag: 'FS', note: 'Stock and reserved today', builder: () => const FloorStockScreen()),
  MenuItem(label: 'Route productivity', tag: 'RP', note: 'Route KPIs and COOB vs actual', builder: () => const RouteProductivityScreen()),
  MenuItem(label: 'Sales inquiries', tag: 'SI', note: 'MCS vs actual per outlet', builder: () => const SalesInquiriesScreen()),
  MenuItem(label: 'My profile', tag: 'ME', note: 'Account, route, device', builder: () => const ProfileScreen()),
  MenuItem(label: 'Change password', tag: 'PW', note: 'Set a new password', builder: () => const ChangePasswordScreen()),
];
