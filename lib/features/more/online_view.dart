import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/ui.dart';

/// Loads [load] when shown (and on pull-to-refresh / Retry) and builds its data with [builder].
/// For screens that need the server right now: no connection shows a message and Retry.
class OnlineView extends StatefulWidget {
  const OnlineView({super.key, required this.load, required this.builder, this.emptyText = 'Nothing to show.'});

  final Future<ApiEnvelope> Function() load;
  final Widget Function(BuildContext context, dynamic data) builder;
  final String emptyText;

  @override
  State<OnlineView> createState() => OnlineViewState();
}

class OnlineViewState extends State<OnlineView> {
  ApiEnvelope? _result;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() => _loading = true);
    ApiEnvelope result;
    try {
      result = await widget.load();
    } catch (e) {
      result = ApiEnvelope(code: 0, message: '$e');
    }
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    if (_loading && r == null) return const Center(child: CircularProgressIndicator());
    if (r == null || !r.isSuccess || r.status == 'Error') {
      final noConnection = r == null || r.code == 0;
      final notFound = r != null && r.code == 422;
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SfaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  noConnection
                      ? 'This needs a connection to the server. Check the internet and try again.'
                      : notFound
                          ? (r.message.isEmpty ? widget.emptyText : r.message)
                          : 'The server answered: ${r.message}',
                  style: AppText.caption,
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const Key('onlineRetry'),
                  onPressed: reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return RefreshIndicator(onRefresh: reload, child: widget.builder(context, r.data));
  }
}

/// A label/value row for detail cards.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label, style: AppText.caption)),
            const SizedBox(width: 12),
            Flexible(child: Text(value, textAlign: TextAlign.right, style: AppText.strong)),
          ],
        ),
      );
}
