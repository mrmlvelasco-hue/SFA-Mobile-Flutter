import 'dart:math' as math;

import '../../core/formatting.dart';
import 'order_draft.dart';

/// Business rules of the call -> order flow that don't belong to one screen, ported from the RN
/// app (CustomerMasterDataComponent, OrderManagementScreen, OrderSummaryScreen) and kept pure so
/// they can be unit-tested.

/// JavaScript truthiness: null, false, 0, NaN and '' are false; anything else ('0' included) true.
/// The RN app tests `constants.allowed_ocl` this way.
bool jsTruthy(dynamic value) {
  if (value == null || value == false) return false;
  if (value is num) return value != 0 && !value.isNaN;
  if (value is String) return value.isNotEmpty;
  return true;
}

/// Add Order needs today's outlet inventory first -- except for customers whose account status
/// matches /NREQ*/ (e.g. 'Mixed NREQ': outlet inventory not required).
bool outletInventoryRequired(Map<String, dynamic> routeCall) =>
    !RegExp('NREQ*').hasMatch((routeCall['account_status_desc'] ?? '').toString());

/// COD customers pay on delivery, so the credit balance doesn't apply to them (credit_term or
/// payment_type 'COD', any case / spacing).
bool isCodCustomer(Map<String, dynamic> routeCall) =>
    (routeCall['credit_term'] ?? '').toString().trim().toUpperCase() == 'COD' ||
    (routeCall['payment_type'] ?? '').toString().trim().toUpperCase() == 'COD';

/// Why Add Order is blocked for this customer, or null when it isn't. As the RN
/// OrderManagementScreen: COD customers can always order; credit customers need Allowed OCL or a
/// credit balance above 0. [creditCheckEnabled] is ORDER_CREDIT_CHECK_ENABLED.
String? addOrderBlockedReason(Map<String, dynamic> routeCall, dynamic allowedOcl, {bool creditCheckEnabled = true}) {
  if (!creditCheckEnabled || isCodCustomer(routeCall)) return null;
  final balance = asNum(routeCall['credit_balance']) ?? 0;
  if (!jsTruthy(allowedOcl) && balance <= 0) {
    return 'This credit customer has no remaining credit balance, so orders can\'t be added.';
  }
  return null;
}

/// The ship-to choices: the customer's Ship-To-Party partners (download's `partners`).
List<ShipTo> shipTosFor(Map<String, dynamic> data, String customerNumber) {
  final partners = data['partners'];
  final out = <ShipTo>[];
  if (partners is! List) return out;
  for (final p in partners.whereType<Map>()) {
    if ((p['customer_number'] ?? '').toString() != customerNumber) continue;
    final func = (p['partner_func'] ?? '').toString();
    if (func.isNotEmpty && func != 'Ship-To-Party') continue;
    final address = (p['address'] ?? '').toString();
    if (out.any((s) => s.address == address)) continue; // the address is the choice's key
    out.add(ShipTo(
      address: address,
      partnerNumber: (p['customer_partner'] ?? '').toString(),
    ));
  }
  return out;
}

/// The distribution centers to choose from (constants.sales_offices).
List<Map<String, dynamic>> salesOfficesOf(Map<String, dynamic> data) {
  final constants = data['constants'];
  final offices = constants is Map ? constants['sales_offices'] : null;
  return offices is List ? offices.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : [];
}

/// The customer's claimable rebates (download's `rebates`).
List<Rebate> rebatesFor(Map<String, dynamic> data, String customerNumber) {
  final rebates = data['rebates'];
  if (rebates is! List) return const [];
  return [
    for (final r in rebates.whereType<Map>())
      if ((r['customer_number'] ?? '').toString() == customerNumber)
        Rebate(
          number: (r['rebate_number'] ?? '').toString(),
          balance: asNum(r['balance']) ?? 0,
          description: (r['customer_name'] ?? '').toString(),
        ),
  ];
}

/// The customer's promos (download's `customer_promo`), shown read-only for now.
List<Map<String, dynamic>> promosFor(Map<String, dynamic> data, String customerNumber) {
  final promos = data['customer_promo'];
  if (promos is! List) return const [];
  return [
    for (final p in promos.whereType<Map>())
      if ((p['customer_number'] ?? '').toString() == customerNumber) Map<String, dynamic>.from(p),
  ];
}

enum CreditOutcome { proceed, warnThenProceed, blocked }

class CreditCheck {
  const CreditCheck(this.outcome, [this.message]);
  final CreditOutcome outcome;
  final String? message;
}

/// The Order Summary submit check (handleOnPressSubmit). COD customers always pass; for others it
/// depends on constants.allowed_ocl and the credit balance. [amount] is the net gross.
CreditCheck creditCheck({
  required String creditTerm,
  required num creditBalance,
  required dynamic allowedOcl,
  required num amount,
  required DateTime deliveryDate,
  bool creditCheckEnabled = true,
}) {
  if (!creditCheckEnabled || creditTerm.trim().toUpperCase() == 'COD') return const CreditCheck(CreditOutcome.proceed);
  final ocl = jsTruthy(allowedOcl);
  final date = '${deliveryDate.month.toString().padLeft(2, '0')}/${deliveryDate.day.toString().padLeft(2, '0')}/${deliveryDate.year}';
  final overLimit =
      'Your Transaction is over the credit limit. If this is not Approved before $date, The Transaction will be cancelled';
  if (ocl && creditBalance > 0) {
    return amount > creditBalance
        ? CreditCheck(CreditOutcome.warnThenProceed, overLimit)
        : const CreditCheck(CreditOutcome.proceed);
  }
  if (ocl) return CreditCheck(CreditOutcome.warnThenProceed, overLimit);
  if (creditBalance > 0) {
    return amount > creditBalance
        ? const CreditCheck(CreditOutcome.blocked,
            'Order Amount is already over the credit limit. Please revisit remanining balance to continue with the order')
        : const CreditCheck(CreditOutcome.proceed);
  }
  // The RN app does nothing at all here (its Add Order button is already disabled in this case).
  return const CreditCheck(CreditOutcome.blocked, 'This customer has no remaining credit balance.');
}

// --- location / geofence ------------------------------------------------------------------------

/// Metres between two points -- the RN app's sphericalLawOfCosinesDistance (Earth radius 6371 km,
/// rounded to 2 decimals), so recorded deviations match the old app's.
double sphericalLawOfCosinesDistance(double lat1, double lon1, double lat2, double lon2) {
  if (lat1 == lat2 && lon1 == lon2) return 0; // acos(~1) gives a few cm of rounding noise
  double rad(double v) => v * math.pi / 180;
  final cosine = math.sin(rad(lat1)) * math.sin(rad(lat2)) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.cos(rad(lon2) - rad(lon1));
  final d = math.acos(cosine.clamp(-1.0, 1.0)) * 6371;
  return (d * 1000 * 100).roundToDouble() / 100;
}

/// The customer's saved location (geo_lat / geo_lng); null when missing or 0,0.
({double lat, double lng})? customerGeo(Map<String, dynamic> routeCall) {
  final lat = asNum(routeCall['geo_lat'])?.toDouble();
  final lng = asNum(routeCall['geo_lng'])?.toDouble();
  if (lat == null || lng == null || (lat == 0 && lng == 0)) return null;
  if (lat.abs() > 90 || lng.abs() > 180) return null;
  return (lat: lat, lng: lng);
}

/// The Start call location check.
class GeofenceCheck {
  const GeofenceCheck({required this.allowed, this.distanceM, this.inside, this.message});

  /// Start call may go ahead.
  final bool allowed;

  /// Metres from the customer's saved location (null: no fix or no saved location).
  final double? distanceM;

  /// Sent as is_inside_geo (null when it couldn't be decided).
  final bool? inside;

  /// Why it's blocked, or a note.
  final String? message;
}

/// Decides Start call from the agent's fix and the customer's saved location, by the
/// LOCATION_GEOFENCE_* parameters. With the geofence off the call always starts; the distance is
/// still worked out when both points are known.
GeofenceCheck checkGeofence({
  required double? fixLat,
  required double? fixLng,
  required Map<String, dynamic> routeCall,
  required bool enabled,
  required int radiusM,
  required bool allowNoCustomerGeo,
}) {
  final geo = customerGeo(routeCall);
  final hasFix = fixLat != null && fixLng != null;
  final distance = (geo != null && hasFix) ? sphericalLawOfCosinesDistance(fixLat, fixLng, geo.lat, geo.lng) : null;
  final inside = distance == null ? null : distance <= radiusM;
  if (!enabled) return GeofenceCheck(allowed: true, distanceM: distance, inside: inside);
  if (geo == null) {
    return allowNoCustomerGeo
        ? const GeofenceCheck(allowed: true, message: 'This customer has no saved location, so the geofence is not checked.')
        : const GeofenceCheck(
            allowed: false, message: 'This customer has no saved location yet, so the call cannot start inside the geofence.');
  }
  if (!hasFix) {
    return const GeofenceCheck(allowed: false, message: 'Your location is needed to start this call.');
  }
  if (inside!) return GeofenceCheck(allowed: true, distanceM: distance, inside: true);
  return GeofenceCheck(
    allowed: false,
    distanceM: distance,
    inside: false,
    message: 'You are ${formatDistance(distance!)} from this customer. Start call is allowed within $radiusM m.',
  );
}

/// "85 m" / "1.4 km".
String formatDistance(double metres) =>
    metres < 1000 ? '${metres.round()} m' : '${(metres / 1000).toStringAsFixed(metres < 10000 ? 1 : 0)} km';
