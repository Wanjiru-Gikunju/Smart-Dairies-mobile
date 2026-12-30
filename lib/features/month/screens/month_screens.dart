import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/services/slip_pdf.dart';
import '../../../shared/widgets/widgets.dart';

/// The month shown on the Month tab (first day of it).
final monthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
});

const _moneyOutLabels = {
  'farmers': 'Farmers',
  'attendants': 'Branch attendants (5/= a litre)',
  'worker': 'Worker',
  'rent': 'Rent',
  'electricity': 'Electricity',
  'water': 'Water',
  'fuel': 'Fuel',
  'cows': 'Cows',
  'other': 'Other',
};

/// The Month tab: profit, money in and out, farmers to pay, gaps.
class MonthScreen extends ConsumerWidget {
  const MonthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(monthProvider);
    final ym = '${month.year}-${month.month}';
    final report = ref.watch(reportProvider(ym));
    final statements = ref.watch(statementsProvider(ym));
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;

    return Scaffold(
      appBar: AppBar(title: const Text('Month')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(repositoryProvider).sync(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const SyncBanner(),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Month before',
                  onPressed: () => ref.read(monthProvider.notifier).state = DateTime(month.year, month.month - 1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(monthName(month.year, month.month),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                ),
                IconButton.filledTonal(
                  tooltip: 'Next month',
                  onPressed: isCurrent ? null : () => ref.read(monthProvider.notifier).state = DateTime(month.year, month.month + 1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            report.when(
              loading: () => const ViewStatus(),
              error: (e, _) => ViewStatus(error: e, onRetry: () => ref.invalidate(reportProvider(ym))),
              data: (result) => _Report(result.data, stale: result.stale, savedAt: result.savedAt),
            ),
            const SectionLabel('Pay farmers'),
            statements.when(
              loading: () => const ViewStatus(),
              error: (e, _) => ViewStatus(error: e, onRetry: () => ref.invalidate(statementsProvider(ym))),
              data: (result) => Column(
                children: [
                  if (result.data.isEmpty) const Text('No farmers this month.', style: TextStyle(fontSize: 17, color: AppColors.grey)),
                  for (final s in result.data)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: DCard(
                        onTap: () => context.push('/slip/${s['farmer_id']}/${month.year}/${month.month}'),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s['farmer_name'], style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                                  Text(
                                    [
                                      litres(s['total_litres']),
                                      if (numOf(s['advances_total']) > 0) 'advances ${ksh(s['advances_total'])}',
                                      if ((s['missing_rate_days'] ?? 0) > 0) 'no rate on ${s['missing_rate_days']} days',
                                    ].join(' · '),
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: (s['missing_rate_days'] ?? 0) > 0 ? AppColors.amber : AppColors.grey,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(ksh(s['amount_to_pay']), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                                _PaidChip(paid: s['paid'] != null),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaidChip extends StatelessWidget {
  const _PaidChip({required this.paid});

  final bool paid;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: paid ? AppColors.greenTint : AppColors.amberTint,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(paid ? 'Paid' : 'Not paid',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: paid ? AppColors.greenDark : AppColors.amber)),
      );
}

class _Report extends StatelessWidget {
  const _Report(this.r, {required this.stale, this.savedAt});

  final Map<String, dynamic> r;
  final bool stale;
  final DateTime? savedAt;

  Widget _line(String label, Object? value, {bool strong = false, Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label, style: TextStyle(fontSize: strong ? 18 : 17, fontWeight: strong ? FontWeight.w800 : FontWeight.w500))),
            Text(ksh(value), style: TextStyle(fontSize: strong ? 19 : 17, fontWeight: FontWeight.w800, color: color)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final profit = numOf(r['profit']);
    final milk = (r['milk'] as Map).cast<String, dynamic>();
    final moneyIn = (r['money_in'] as Map).cast<String, dynamic>();
    final moneyOut = (r['money_out'] as Map).cast<String, dynamic>();
    final own = (r['own_cows'] as Map).cast<String, dynamic>();
    final gaps = (r['gaps'] as List).cast<Map>();
    final branches = (r['branches'] as List).cast<Map>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stale) StaleNote(savedAt: savedAt),
        DCard(
          color: profit >= 0 ? AppColors.green : AppColors.red,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(profit >= 0 ? 'PROFIT' : 'LOSS',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 1, color: Colors.white)),
              Text(ksh(profit.abs()), style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: Colors.white)),
              Text('Money in ${ksh(moneyIn['total'])} − money out ${ksh(r['money_out_total'])}',
                  style: const TextStyle(fontSize: 15, color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _Stat(label: 'Milk collected', value: litres(milk['total_collected']))),
            const SizedBox(width: 10),
            Expanded(child: _Stat(label: 'Home use', value: litres(milk['home_use']))),
          ],
        ),
        const SizedBox(height: 10),
        Notice(
          kind: NoticeKind.good,
          title: 'Gikunju: ${litres(own['litres'])} worth ${ksh(own['value'])}',
          body: 'Margaret\'s own cows. Sold with the rest of the milk; not paid out.',
        ),
        if (numOf(r['family_money']) > 0) ...[
          const SizedBox(height: 10),
          Notice(
            kind: NoticeKind.warning,
            title: 'Family money: ${ksh(r['family_money'])}',
            body: 'Shown apart. Not taken off the profit.',
          ),
        ],
        const SectionLabel('Money in'),
        DCard(
          child: Column(
            children: [
              for (final b in branches) _line(b['name'], numOf(b['money_received']) + numOf(b['attendant_share'])),
              if (numOf(moneyIn['prepaid_customers']) > 0) _line('Prepaid customers', moneyIn['prepaid_customers']),
              const Divider(),
              _line('Total in', moneyIn['total'], strong: true, color: AppColors.greenDark),
            ],
          ),
        ),
        const SectionLabel('Money out'),
        DCard(
          child: Column(
            children: [
              for (final e in moneyOut.entries)
                if (numOf(e.value) > 0) _line(_moneyOutLabels[e.key] ?? e.key, e.value),
              const Divider(),
              _line('Total out', r['money_out_total'], strong: true, color: AppColors.red),
            ],
          ),
        ),
        if (gaps.isNotEmpty) ...[
          SectionLabel('Gaps (${gaps.length})'),
          for (final g in gaps.take(15))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Notice(
                kind: g['kind'] == 'mala' ? NoticeKind.mala : NoticeKind.gap,
                title: switch (g['kind']) {
                  'money' => '${g['branch']}: ${ksh(numOf(g['amount']).abs())} ${numOf(g['amount']) > 0 ? 'missing' : 'extra'}',
                  'mala' => '${g['branch']}: mala count off by ${litres(numOf(g['litres']).abs())}',
                  _ => 'Milk not accounted for: ${litres(g['litres'])}',
                },
                body: longDay(parseDay(g['day'])),
              ),
            ),
          if (gaps.length > 15) Text('and ${gaps.length - 15} more', style: const TextStyle(fontSize: 15, color: AppColors.grey)),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => DCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 15, color: AppColors.grey)),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}

/// A farmer's slip for one month: share it on WhatsApp and mark it paid.
class SlipScreen extends ConsumerStatefulWidget {
  const SlipScreen({super.key, required this.farmerId, required this.year, required this.month});

  final String farmerId;
  final int year;
  final int month;

  @override
  ConsumerState<SlipScreen> createState() => _SlipScreenState();
}

class _SlipScreenState extends ConsumerState<SlipScreen> {
  bool _sharing = false;

  String get _key => '${widget.farmerId}|${widget.year}|${widget.month}';

  Map<String, dynamic>? _payment() {
    for (final p in ref.read(repositoryProvider).rows('farmer_payments')) {
      if (p['farmer_id'] == widget.farmerId && p['year'] == widget.year && p['month'] == widget.month) return p;
    }
    return null;
  }

  Future<void> _share(Map<String, dynamic> s) async {
    setState(() => _sharing = true);
    try {
      await SlipPdf.share(s);
    } catch (e) {
      if (mounted) showProblem(context, 'Could not make the slip: $e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _markPaid(Map<String, dynamic> s) async {
    final repo = ref.read(repositoryProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Paid ${s['farmer_name']}?'),
        content: Text('${ksh(s['amount_to_pay'])} for ${monthName(widget.year, widget.month)}.\n\nAfter this, the month is closed for this farmer.',
            style: const TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not yet')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yes, paid')),
        ],
      ),
    );
    if (ok != true) return;
    await repo.save('farmer_payments', {
      'farmer_id': widget.farmerId,
      'year': widget.year,
      'month': widget.month,
      'amount_paid': numOf(s['amount_to_pay']).toStringAsFixed(2),
      'paid_on': isoDay(dayOnly(DateTime.now())),
    }, id: _payment()?['id']);
    await repo.sync();
    if (mounted) showSaved(context, 'Marked as paid');
  }

  Future<void> _undoPaid() async {
    final p = _payment();
    if (p == null) {
      showProblem(context, 'Sync first, then try again.');
      return;
    }
    final repo = ref.read(repositoryProvider);
    await repo.delete('farmer_payments', p['id']);
    await repo.sync();
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(statementProvider(_key));
    return Scaffold(
      appBar: AppBar(title: const Text('Slip')),
      body: view.when(
        loading: () => const ViewStatus(),
        error: (e, _) => ViewStatus(error: e, onRetry: () => ref.invalidate(statementProvider(_key))),
        data: (result) {
          final s = result.data;
          final segments = (s['segments'] as List).cast<Map>();
          final advances = (s['advances'] as List).cast<Map>();
          final paid = s['paid'] as Map?;
          final missing = (s['missing_rate_days'] as List).length;
          Widget line(String label, Object? value, {bool strong = false}) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: TextStyle(fontSize: strong ? 19 : 17, fontWeight: strong ? FontWeight.w800 : FontWeight.w500))),
                    Text(value is String ? value : ksh(value), style: TextStyle(fontSize: strong ? 22 : 17, fontWeight: FontWeight.w800)),
                  ],
                ),
              );
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              if (result.stale) StaleNote(savedAt: result.savedAt),
              Text(s['farmer_name'], style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              Text(monthName(widget.year, widget.month), style: const TextStyle(fontSize: 17, color: AppColors.grey)),
              const SizedBox(height: 12),
              if (missing > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Notice(
                    kind: NoticeKind.warning,
                    title: 'No rate on $missing days',
                    body: 'Set the rate for this month first.',
                    onTap: () => context.push('/rates'),
                  ),
                ),
              DCard(
                child: Column(
                  children: [
                    line('Morning', litres(s['morning_litres'])),
                    line('Evening', litres(s['evening_litres'])),
                    line('Total milk', litres(s['total_litres']), strong: true),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              DCard(
                child: Column(
                  children: [
                    for (final g in segments)
                      line(
                        segments.length > 1
                            ? '${shortDay(parseDay(g['start']))}–${shortDay(parseDay(g['end']))}: ${litres(g['litres'])} × ${g['rate'] == null ? '?' : ksh(g['rate'])}'
                            : '${litres(g['litres'])} × ${g['rate'] == null ? '?' : ksh(g['rate'])}',
                        g['amount'],
                      ),
                    for (final a in advances) line('Advance ${shortDay(parseDay(a['day']))}', '− ${ksh(a['amount'])}'),
                    if (numOf(s['brought_forward']) > 0) line('Owed from last month', '− ${ksh(s['brought_forward'])}'),
                    const Divider(),
                    line('To pay', s['amount_to_pay'], strong: true),
                    if (numOf(s['carried_forward']) > 0) line('Taken off next month', s['carried_forward']),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _sharing ? null : () => _share(s),
                icon: const Icon(Icons.share_rounded),
                label: Text(_sharing ? 'Making slip...' : 'Send slip (PDF)'),
              ),
              const SizedBox(height: 12),
              if (paid == null)
                OutlinedButton.icon(
                  onPressed: () => _markPaid(s),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: const Text('Mark as paid'),
                )
              else ...[
                Notice(
                  kind: NoticeKind.good,
                  title: 'Paid ${ksh(paid['amount_paid'])}',
                  body: 'On ${longDay(parseDay(paid['paid_on'].toString()))}',
                ),
                TextButton(onPressed: _undoPaid, child: const Text('Not paid after all')),
              ],
            ],
          );
        },
      ),
    );
  }
}
