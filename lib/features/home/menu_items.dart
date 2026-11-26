/// The RN app's drawer sections (src/navigation/DrawerNavigation.js). Home, Route, Orders and
/// Sync are bottom tabs now; the call activities (orders, outlet inventory, ...) live on the
/// customer's call screen; the rest are listed under More until they are ported.
class MenuItem {
  final String label;
  final String route;
  final bool ported;

  const MenuItem({required this.label, required this.route, this.ported = false});
}

const List<MenuItem> moreMenuItems = [
  MenuItem(label: 'Order Status', route: '/order-status'),
  MenuItem(label: 'Payment Collection', route: '/payment-collection'),
  MenuItem(label: 'Sales Return', route: '/sales-return'),
  MenuItem(label: 'DC Inventory', route: '/dc-inventory'),
  MenuItem(label: 'Floor Stock Inventory', route: '/floor-stock-inventory'),
  MenuItem(label: 'Empties Pullout', route: '/empties-pullout'),
  MenuItem(label: 'Subsidiary Ledger', route: '/subsidiary-ledger'),
  MenuItem(label: 'Route Productivity', route: '/route-productivity'),
  MenuItem(label: 'Sales Inquiries', route: '/sales-inquiries'),
  MenuItem(label: 'Non-Sales Activities', route: '/non-sales-activities'),
  MenuItem(label: 'Feedback', route: '/feedback'),
  MenuItem(label: 'My Profile', route: '/profile'),
  MenuItem(label: 'Change Password', route: '/change-password'),
];
