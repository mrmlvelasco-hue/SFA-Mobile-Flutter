import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import 'call_navigation.dart';
import 'call_state.dart';
import 'order_draft.dart';
import 'signature_pad.dart';

/// Digital Signature -- the customer signs, remarks are added, and the order is sent
/// (order/submit; queued when offline). The RN app's DigitalSignatureScreen.
class SignatureScreen extends StatefulWidget {
  const SignatureScreen({super.key, required this.ctx, required this.draft});
  final CallContext ctx;
  final OrderDraft draft;

  @override
  State<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<SignatureScreen> {
  final _signature = SignatureController();
  final _remarks = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _signature.dispose();
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final image = await _signature.toDataUrl();
    if (!mounted) return;
    if (image == null) {
      await messageDialog(context, 'Signature', 'Please have the customer sign first.');
      return;
    }
    setState(() => _sending = true);
    final endFix = await endOfCallFix(context);
    if (!mounted) return;
    final calls = context.read<CallState>();
    final result = await calls.submitOrder(
      routeCall: widget.ctx.raw,
      creditTerm: widget.ctx.text('credit_term'),
      signature: image,
      remarks: _remarks.text,
      endFix: endFix,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    final record = calls.record(widget.ctx.customerNumber);
    if (result.queued || result.envelope.isSuccess) {
      await messageDialog(context, result.queued ? 'Order Saved' : 'Order Submitted',
          (record == null || record.orders.isEmpty) ? '' : (record.orders.last.message ?? ''));
      if (mounted) Navigator.of(context).popUntil((r) => r.settings.name == customerRouteName || r.isFirst);
    } else {
      await messageDialog(context, 'Order Not Accepted', result.envelope.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Customer signature',
            subtitle: widget.ctx.text('outlet_name'),
            onBack: _sending ? null : () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                SfaCard(
                  child: Row(
                    children: [
                      const Expanded(child: Text('Estimated total', style: AppText.caption)),
                      Text('₱ ${numberWithDecimals(widget.draft.totalEstimated)}', style: AppText.display(20)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(child: Text('Customer signature', style: AppText.section)),
                    TextButton.icon(onPressed: _signature.clear, icon: const Icon(Icons.refresh, size: 18), label: const Text('Clear')),
                  ],
                ),
                const SizedBox(height: 4),
                SignaturePad(key: const Key('signaturePad'), controller: _signature),
                const SizedBox(height: 6),
                const Text('Ask the customer to sign inside the box to confirm the order.', style: AppText.caption),
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Remarks (optional)',
                  child: TextField(key: const Key('remarks'), controller: _remarks, maxLines: 3),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: FilledButton.icon(
          key: const Key('submitOrder'),
          onPressed: _sending ? null : _submit,
          icon: const Icon(Icons.send),
          label: Text(_sending ? 'Sending...' : 'Submit order'),
        ),
      ),
    );
  }
}
