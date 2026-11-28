import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import 'order_draft.dart';

/// The order laid out for reading: delivery details, items, amounts. Used by Review order (before
/// signing) and Order details (after it was sent).
class OrderSummaryBody extends StatelessWidget {
  const OrderSummaryBody({super.key, required this.draft, this.header, this.footer});
  final OrderDraft draft;

  /// Shown above the delivery details (e.g. the order's status).
  final Widget? header;

  /// Shown below the amounts (e.g. call details).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final gross = draft.lines.fold<num>(0, (s, l) => s + l.wsp * l.quantity);
    final lineDiscounts = gross - draft.netGross;
    final cases = draft.lines.fold<int>(0, (s, l) => s + l.quantity);
    final date = draft.deliveryDate;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      children: [
        if (header != null) ...[header!, const SizedBox(height: 12)],
        const Text('Delivery details', style: AppText.section),
        const SizedBox(height: 8),
        SfaCard(
          child: Column(
            children: [
              _pair('Order type', draft.orderType.label, 'Date', date == null ? '-' : DateFormat('EEE, d MMM y').format(date)),
              const SizedBox(height: 12),
              _pair('Distribution center', draft.distributionCenter ?? '-', 'Ship to', draft.shipToAddress ?? '-'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Items · $cases ${cases == 1 ? 'case' : 'cases'} · ${draft.lines.length} SKU${draft.lines.length == 1 ? '' : 's'}',
            style: AppText.section),
        const SizedBox(height: 8),
        SfaCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < draft.lines.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    border: i == draft.lines.length - 1 ? null : const Border(bottom: BorderSide(color: AppColors.neutralBg)),
                  ),
                  child: _ItemRow(line: draft.lines[i]),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Amounts', style: AppText.section),
        const SizedBox(height: 8),
        SfaCard(
          child: Column(
            children: [
              _amount('Gross amount', gross),
              _amount('SKU discounts', lineDiscounts, less: true),
              _amount('Net gross', draft.netGross),
              _amount('Pick-up discount', draft.pickupDiscount, less: true),
              _amount('Rebate${draft.rebateCode.isEmpty ? '' : ' (${draft.rebateCode})'}', draft.rebate, less: true),
              _amount('Promo discount', draft.promoDiscount, less: true),
              const Divider(height: 20),
              Row(
                children: [
                  const Expanded(child: Text('Estimated total', style: TextStyle(fontWeight: FontWeight.w700))),
                  Text('₱ ${numberWithDecimals(draft.totalEstimated)}',
                      key: const Key('summaryTotal'), style: AppText.display(20)),
                ],
              ),
            ],
          ),
        ),
        if (footer != null) ...[const SizedBox(height: 16), footer!],
      ],
    );
  }

  static Widget _pair(String l1, String v1, String l2, String v2) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _field(l1, v1)),
          const SizedBox(width: 16),
          Expanded(child: _field(l2, v2)),
        ],
      );

  static Widget _field(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.small),
          const SizedBox(height: 2),
          Text(value, style: AppText.strong),
        ],
      );

  static Widget _amount(String label, num value, {bool less = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14, color: AppColors.textBody))),
            Text('${less && value != 0 ? '− ' : ''}₱ ${numberWithDecimals(value)}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.line});
  final OrderLine line;

  @override
  Widget build(BuildContext context) {
    final l = line;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.description, style: AppText.strong),
              const SizedBox(height: 2),
              Text(
                '${l.quantity} ${l.unit} × ₱ ${numberWithDecimals(l.wsp)}'
                '${l.effectiveDiscount != 0 ? ' · less ₱ ${numberWithDecimals(l.effectiveDiscount)}' : ''}',
                style: AppText.caption,
              ),
              if (l.promo != null) ...[
                const SizedBox(height: 4),
                StatusPill(
                  l.promo!.isFreeGoods
                      ? 'Promo: ${l.promo!.freeQuantity} free ${l.promo!.freeDescription}'
                      : 'Promo: ₱ ${numberWithDecimals(l.promo!.amount)} off',
                  tone: Tone.success,
                ),
              ],
              if (l.isOutOfStock == '1') ...[
                const SizedBox(height: 4),
                const StatusPill('Out of stock', tone: Tone.warning),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text('₱ ${numberWithDecimals(l.summaryTotal)}', style: AppText.display(14)),
      ],
    );
  }
}
