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
  const OrderDetailsScreen({super.key, required this.record, required this.outletName, this.order, this.number});
  final CallRecord record;
  final String outletName;

  /// The sent order to show; null shows the order being taken (e.g. one the server refused).
  final SalesOrder? order;

  /// 1-based number of [order] in the call (shown when the call has more than one).
  final int? number;

  @override
  Widget build(BuildContext context) {
    final draft = order?.draft ?? record.draft;
    final message = order != null ? order!.message : record.draftError;
    final orderStatus = order?.status ?? (record.draftError != null ? OrderStatus.failed : OrderStatus.none);
    final (status, tone) = switch (orderStatus) {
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
            title: number != null && record.orders.length > 1 ? 'Order $number of ${record.orders.length}' : 'Order details',
            subtitle: '$outletName · ${record.customerNumber}',
            onBack: () => Navigator.of(context).maybePop(),
            trailing: StatusPill(status, tone: tone),
          ),
          Expanded(
            child: draft == null
                ? const Center(child: Text('No order was taken in this call.', style: AppText.caption))
                : OrderSummaryBody(
                    draft: draft,
                    header: (message ?? '').isEmpty
                        ? null
                        : NoteBanner(
                            icon: tone == Tone.success ? Icons.check_circle_outline : Icons.info_outline,
                            tone: tone == Tone.success ? Tone.success : (tone == Tone.danger ? Tone.danger : Tone.warning),
                            text: message!,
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
                              if (order != null) _row('Sent at', order!.sentAt),
                              // What the outlet asks for. Blank until SAP has the order -- when
                              // SAP was unreachable the office pushes it from the portal later.
                              if (order?.status == OrderStatus.submitted)
                                _row('SAP order', order!.sapNumber ?? 'Not in SAP yet'),
                              if (order?.batch != null) _row('Batch', order!.batch!),
                              _row('Call started', record.startTime),
                              _row('Call ended', record.endTime ?? 'Ongoing'),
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
