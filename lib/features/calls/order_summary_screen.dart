import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';
import 'call_rules.dart';
import 'order_draft.dart';
import 'order_summary_view.dart';
import 'signature_screen.dart';

/// Review order -- the order with its discounts and estimated total, the credit check, then on
/// to the customer's signature (the RN app's OrderSummaryScreen).
class OrderSummaryScreen extends StatelessWidget {
  const OrderSummaryScreen({super.key, required this.ctx, required this.draft});
  final CallContext ctx;
  final OrderDraft draft;

  Future<void> _submit(BuildContext context) async {
    final masterData = context.read<MasterDataState>();
    final constants = masterData.data['constants'];
    final check = creditCheck(
      creditTerm: isCodCustomer(ctx.raw) ? 'COD' : ctx.text('credit_term'),
      creditCheckEnabled: masterData.parameters.creditCheckEnabled,
      creditBalance: jsParseFloat(ctx.raw['credit_balance']),
      allowedOcl: constants is Map ? constants['allowed_ocl'] : null,
      amount: draft.netGross,
      deliveryDate: draft.deliveryDate ?? DateTime.now(),
    );
    switch (check.outcome) {
      case CreditOutcome.blocked:
        await messageDialog(context, 'Warning', check.message!);
        return;
      case CreditOutcome.warnThenProceed:
        await messageDialog(context, 'Warning', check.message!);
      case CreditOutcome.proceed:
        break;
    }
    if (!context.mounted) return;
    if (!await confirmDialog(context, 'Submit Order', 'Are you sure you want to submit this order?', ok: 'Yes', cancel: 'No')) {
      return;
    }
    if (!context.mounted) return;
    await pushCallScreen(context, SignatureScreen(ctx: ctx, draft: draft));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Review order',
            subtitle: ctx.text('outlet_name'),
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: OrderSummaryBody(draft: draft)),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Estimated total', style: AppText.caption),
                  Text('₱ ${numberWithDecimals(draft.totalEstimated)}', style: AppText.display(22)),
                ],
              ),
            ),
            FilledButton(
              key: const Key('summarySubmit'),
              onPressed: () => _submit(context),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }
}
