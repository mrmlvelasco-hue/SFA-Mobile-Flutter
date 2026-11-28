import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatting.dart';
import '../../core/ui.dart';
import '../master_data/master_data_state.dart';
import 'call_navigation.dart';

/// One receivable document of the customer (download's `receivables`).
class LedgerEntry {
  LedgerEntry(this.raw);
  final Map raw;

  String get docNumber => (raw['doc_number'] ?? '').toString();
  String get docType => (raw['doc_type'] ?? '').toString();
  String get spgl => (raw['spgl'] ?? '').toString();
  num get amount => asNum(raw['amount']) ?? 0;
  String get posted => _day(raw['date_posted']);
  String get due => _day(raw['date_netdue']);

  static String _day(dynamic v) => (v ?? '').toString().split(' ').first.split('T').first;

  bool overdue(DateTime today) => due.isNotEmpty && due.compareTo(dayKey(today)) < 0 && amount > 0;
}

/// The customer's ledger, oldest due date first, with the totals.
({List<LedgerEntry> entries, num balance, num overdue}) ledgerFor(Map<String, dynamic> data, String customerNumber, DateTime today) {
  final list = data['receivables'];
  final entries = <LedgerEntry>[
    if (list is List)
      for (final r in list.whereType<Map>())
        if ((r['customer_number'] ?? '').toString() == customerNumber) LedgerEntry(r),
  ]..sort((a, b) => a.due.compareTo(b.due));
  final balance = entries.fold<num>(0, (s, e) => s + e.amount);
  final overdue = entries.where((e) => e.overdue(today)).fold<num>(0, (s, e) => s + e.amount);
  return (entries: entries, balance: balance, overdue: overdue);
}

/// Subsidiary Ledger -- the customer's open documents (RN SubsidiaryLedger), read-only, from the
/// day's download: balance, overdue part, and each document with its type and due date.
class SubsidiaryLedgerScreen extends StatelessWidget {
  const SubsidiaryLedgerScreen({super.key, required this.ctx});
  final CallContext ctx;

  @override
  Widget build(BuildContext context) {
    final data = context.read<MasterDataState>().data;
    final ledger = ledgerFor(data, ctx.customerNumber, DateTime.now());
    final docTypes = <String, String>{
      for (final d in (data['subsidiarydoc'] is List ? data['subsidiarydoc'] as List : const []).whereType<Map>())
        (d['code'] ?? '').toString(): (d['desc'] ?? '').toString(),
    };
    final today = DateTime.now();
    return Scaffold(
      body: Column(
        children: [
          PageHeader(
            title: 'Subsidiary ledger',
            subtitle: '${ctx.text('outlet_name')} · ${ctx.customerNumber}',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              children: [
                Row(
                  children: [
                    Expanded(child: _Total('Balance', ledger.balance, key: const Key('ledgerBalance'))),
                    const SizedBox(width: 10),
                    Expanded(child: _Total('Overdue', ledger.overdue, tone: ledger.overdue > 0 ? Tone.danger : Tone.success)),
                  ],
                ),
                const SizedBox(height: 10),
                SfaCard(
                  child: Row(
                    children: [
                      Expanded(child: Text('Credit limit ₱ ${numberWithDecimals(asNum(ctx.raw['credit_limit']) ?? 0)}', style: AppText.caption)),
                      Text('Available ₱ ${numberWithDecimals(asNum(ctx.raw['credit_balance']) ?? 0)}', style: AppText.caption),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text('Documents (${ledger.entries.length})', style: AppText.section),
                const SizedBox(height: 8),
                if (ledger.entries.isEmpty)
                  const SfaCard(child: Text('No open documents in today\'s download.', style: AppText.caption)),
                for (final e in ledger.entries) ...[
                  SfaCard(
                    child: Row(
                      children: [
                        TagBadge(e.docType.isEmpty ? '--' : e.docType),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.docNumber, style: AppText.strong),
                              Text(
                                [
                                  if (docTypes[e.docType] != null) docTypes[e.docType]!,
                                  if (e.posted.isNotEmpty) 'posted ${e.posted}',
                                  if (e.due.isNotEmpty) 'due ${e.due}',
                                ].join(' · '),
                                style: AppText.caption,
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('₱ ${numberWithDecimals(e.amount)}', style: AppText.strong),
                            if (e.overdue(today)) const StatusPill('Overdue', tone: Tone.danger),
                          ],
                        ),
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
    );
  }
}

class _Total extends StatelessWidget {
  const _Total(this.label, this.value, {super.key, this.tone = Tone.info});
  final String label;
  final num value;
  final Tone tone;

  @override
  Widget build(BuildContext context) => SfaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppText.caption),
            const SizedBox(height: 4),
            Text('₱ ${numberWithDecimals(value)}', style: AppText.display(18, color: tone.foreground)),
          ],
        ),
      );
}
