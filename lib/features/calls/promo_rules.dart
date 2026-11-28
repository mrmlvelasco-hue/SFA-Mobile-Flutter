import '../../core/formatting.dart';
import 'order_draft.dart';

/// Promos (download's `promo_discount`, matched to the customer through `customer_promo`) and
/// how one applies to an order line -- the RN MiscDiscountScreen's onPressCheck.
///
/// promo_typ 'A' = free goods: floor(qty / buy_set_increment) x free_quantity of a free SKU.
/// Any other type = a discount: discount_type 'A' = amount per case x qty, 'B' = amount % of
/// wsp x qty. promo_control 'A' = the promo replaces the SKU's regular discount
/// (is_replacement '1'); 'B' = it comes on top of it.

/// The promo rows that apply to this customer.
List<Map<String, dynamic>> customerPromos(Map<String, dynamic> data, String customerNumber) {
  final groups = data['customer_promo'];
  final codes = <String>{
    if (groups is List)
      for (final g in groups.whereType<Map>())
        if ((g['customer_number'] ?? '').toString() == customerNumber) (g['promo_code'] ?? '').toString(),
  };
  if (codes.isEmpty) return const [];
  final out = <Map<String, dynamic>>[];
  final lists = data['promo_discount'];
  if (lists is! List) return out;
  for (final entry in lists.whereType<Map>()) {
    final promos = entry['promo_discount'];
    if (promos is! List) continue;
    for (final p in promos.whereType<Map>()) {
      if (codes.contains((p['program_code'] ?? '').toString())) out.add(Map<String, dynamic>.from(p));
    }
  }
  return out;
}

/// The promos a line qualifies for: same SKU, a set size / scale / minimum, the minimum reached;
/// one per promo name.
List<Map<String, dynamic>> promosForLine(List<Map<String, dynamic>> promos, OrderLine line) {
  final seen = <String>{};
  final out = <Map<String, dynamic>>[];
  for (final p in promos) {
    if ((p['sap_number'] ?? '').toString() != line.sapNumber) continue;
    final setSize = jsParseInt(p['buy_set_increment']);
    final scale = jsParseInt(p['scale_quantity']);
    final minQty = jsParseInt(p['min_quantity']);
    if (setSize <= 0 && scale <= 0 && minQty <= 0) continue;
    if (minQty > line.quantity) continue;
    if (isFreeGoods(p) && setSize > 0 && line.quantity < setSize) continue;
    if (!isFreeGoods(p) && scale > 0 && line.quantity < scale) continue;
    final name = (p['promo_name'] ?? p['program_code'] ?? '').toString();
    if (!seen.add(name)) continue;
    out.add(p);
  }
  return out;
}

bool isFreeGoods(Map p) => (p['promo_typ'] ?? '').toString() == 'A';

/// Free SKUs of a free-goods promo.
List<Map<String, dynamic>> freeSkusOf(Map p) {
  final f = p['free_sku'];
  return f is List ? f.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];
}

/// Applies [promo] to [line] (with the chosen [freeSku] for free goods).
LinePromo applyPromo(Map promo, OrderLine line, {Map? freeSku}) {
  final code = (promo['program_code'] ?? '').toString();
  final name = (promo['promo_name'] ?? code).toString();
  final replaces = (promo['promo_control'] ?? '').toString() == 'A';
  if (isFreeGoods(promo)) {
    final setSize = jsParseInt(promo['buy_set_increment']);
    final sets = setSize <= 0 ? 0 : line.quantity ~/ setSize;
    final sku = freeSku ?? (freeSkusOf(promo).isNotEmpty ? freeSkusOf(promo).first : const {});
    return LinePromo(
      code: code,
      name: name,
      replaces: replaces,
      amount: 0,
      freeSap: (sku['sap_number'] ?? '').toString(),
      freeDescription: (sku['sku_desc'] ?? '').toString(),
      freeUnit: (sku['uom'] ?? '').toString(),
      freeQuantity: sets * jsParseInt(sku['free_quantity']),
    );
  }
  final rate = asNum(promo['amount']) ?? 0;
  final amount = (promo['discount_type'] ?? '').toString() == 'B' ? rate / 100 * line.quantity * line.wsp : rate * line.quantity;
  return LinePromo(code: code, name: name, replaces: replaces, amount: amount);
}

/// A short description of what the promo gives, for the list.
String promoBenefit(Map promo, OrderLine line) {
  final applied = applyPromo(promo, line);
  if (isFreeGoods(promo)) {
    final n = freeSkusOf(promo).length;
    return applied.freeQuantity > 0
        ? '${applied.freeQuantity} free${n > 1 ? ' (choose from $n SKUs)' : ' ${applied.freeDescription}'}'
        : 'Free goods';
  }
  final how = applied.replaces ? 'replaces the regular discount' : 'on top of the regular discount';
  return '₱ ${numberWithDecimals(applied.amount)} off · $how';
}
