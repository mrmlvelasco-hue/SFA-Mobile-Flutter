import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';
import 'call_state.dart';

/// No-order feedback -- ending a call without an order asks why (the RN app's FeedBackScreen,
/// reasons from the download's feedback_reasons). Pops with true once sent or queued.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, required this.ctx});
  final CallContext ctx;

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  String? _code;
  bool _sending = false;

  List<({String code, String desc})> _reasons(Map<String, dynamic> data) {
    final list = data['feedback_reasons'];
    if (list is! List) return const [];
    return [
      for (final r in list.whereType<Map>())
        if ((r['reason_code'] ?? '').toString().isNotEmpty)
          (code: r['reason_code'].toString(), desc: (r['reason_desc'] ?? '').toString()),
    ];
  }

  Future<void> _save(List<({String code, String desc})> reasons) async {
    final reason = reasons.firstWhere((r) => r.code == _code);
    setState(() => _sending = true);
    final endFix = await endOfCallFix(context);
    if (!mounted) return;
    final result = await context.read<CallState>().submitFeedback(
          routeCall: widget.ctx.raw,
          reasonCode: reason.code,
          reasonDesc: reason.desc,
          endFix: endFix,
        );
    if (!mounted) return;
    setState(() => _sending = false);
    if (result != null && result.queued) {
      await messageDialog(context, 'Feedback saved', 'No connection -- the feedback is saved and will be sent automatically.');
    } else if (result != null && !result.envelope.isSuccess) {
      await messageDialog(context, 'Feedback', 'Saved on the phone, but the server did not accept it: ${result.envelope.message}');
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final reasons = _reasons(context.read<MasterDataState>().data);
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'No-order feedback',
            subtitle: widget.ctx.text('outlet_name'),
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                const Text('Why was there no order?', style: AppText.section),
                const SizedBox(height: 10),
                if (reasons.isEmpty)
                  const SfaCard(child: Text('No feedback reasons were downloaded.', style: AppText.caption)),
                for (final r in reasons) ...[
                  SfaCard(
                    key: Key('reason-${r.code}'),
                    color: _code == r.code ? AppColors.tint : null,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    onTap: () => setState(() => _code = r.code),
                    child: Row(
                      children: [
                        TagBadge(r.code),
                        const SizedBox(width: 12),
                        Expanded(child: Text(r.desc, style: AppText.strong)),
                        Icon(_code == r.code ? Icons.radio_button_checked : Icons.radio_button_off,
                            color: _code == r.code ? AppColors.primary : AppColors.inputBorder),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: FilledButton(
          key: const Key('saveFeedback'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.endCall),
          onPressed: _code == null || _sending ? null : () => _save(reasons),
          child: Text(_sending ? 'Sending...' : 'Save and end call'),
        ),
      ),
    );
  }
}
