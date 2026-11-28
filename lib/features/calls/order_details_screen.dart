import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/ui.dart';
import 'call_rules.dart';
import 'call_state.dart';
import 'order_summary_view.dart';

/// Order details -- an order taken on this phone, read-only: its status (sent / waiting /
/// not accepted), delivery details, items and amounts, and the call it was taken in.
class OrderDetailsScreen extends StatelessWidget {
  const OrderDetailsScreen({super.key, required this.record, required this.outletName});
  final CallRecord record;
  final String outletName;

  @override
  Widget build(BuildContext context) {
    final draft = record.draft;
    final (status, tone) = switch (record.orderStatus) {
      OrderStatus.submitted => ('Sent', Tone.success),
      OrderStatus.queued => ('Waiting to sync', Tone.warning),
      OrderStatus.failed => ('Not accepted', Tone.danger),
      OrderStatus.none => ('Not sent yet', Tone.info),
    };
    final photo = record.photoPath;
    final photoFile = photo == null ? null : File(photo);
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Order details',
            subtitle: '$outletName · ${record.customerNumber}',
            onBack: () => Navigator.of(context).maybePop(),
            trailing: StatusPill(status, tone: tone),
          ),
          Expanded(
            child: draft == null
                ? const Center(child: Text('No order was taken in this call.', style: AppText.caption))
                : OrderSummaryBody(
                    draft: draft,
                    header: (record.orderMessage ?? '').isEmpty
                        ? null
                        : NoteBanner(
                            icon: tone == Tone.success ? Icons.check_circle_outline : Icons.info_outline,
                            tone: tone == Tone.success ? Tone.success : (tone == Tone.danger ? Tone.danger : Tone.warning),
                            text: record.orderMessage!,
                          ),
                    footer: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Call', style: AppText.section),
                        const SizedBox(height: 8),
                        SfaCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _row('Started', record.startTime),
                              _row('Ended', record.endTime ?? 'Ongoing'),
                              _row(
                                'Geofence',
                                record.isInsideGeo == null
                                    ? 'Not checked'
                                    : '${record.isInsideGeo! ? 'Inside' : 'Outside'}'
                                        '${record.deviationM == null ? '' : ' · ${formatDistance(record.deviationM!)}'}',
                              ),
                              _row('Start call photo', record.photoId == null ? 'None' : 'Taken'),
                              if (photoFile != null && photoFile.existsSync()) ...[
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.file(photoFile, height: 160, fit: BoxFit.cover),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  static Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppText.caption)),
            Text(value, style: AppText.strong),
          ],
        ),
      );
}
