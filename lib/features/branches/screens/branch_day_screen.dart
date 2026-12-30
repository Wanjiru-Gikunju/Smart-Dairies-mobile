import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/services/dairy_repository.dart';
import '../../../shared/widgets/widgets.dart';

/// Monday of the week holding [day] (Mathare's money is checked weekly).
DateTime weekStart(DateTime day) => dayOnly(day).subtract(Duration(days: day.weekday - 1));

/// Litres prepaid customers at [branchId] take on [day] (already paid for).
double prepaidLitres(DairyRepository repo, String branchId, DateTime day) {
  final iso = isoDay(day);
  final customers = {
    for (final c in repo.rows('prepaid_customers'))
      if (c['branch_id'] == branchId) c['id']: c,
  };
  final covered = <String>{};
  for (final p in repo.rows('prepaid_payments')) {
    if (customers.containsKey(p['customer_id']) &&
        (p['start_day'] as String).compareTo(iso) <= 0 &&
        (p['end_day'] as String).compareTo(iso) >= 0) {
      covered.add(p['customer_id']);
    }
  }
  return covered.fold(0.0, (s, id) => s + numOf(customers[id]?['daily_litres']));
}

/// Milk that reached a branch on a day: deliveries plus milk moved in, minus moved out.
({double delivered, double movedIn, double movedOut}) milkIn(DairyRepository repo, String branchId, DateTime day) {
  final delivered = repo
      .onDay('deliveries', day)
      .where((d) => d['branch_id'] == branchId)
      .fold(0.0, (s, d) => s + numOf(d['litres']));
  var movedIn = 0.0, movedOut = 0.0;
  for (final t in repo.onDay('transfers', day).where((t) => t['product'] == 'milk')) {
    if (t['to_branch_id'] == branchId) movedIn += numOf(t['litres']);
    if (t['from_branch_id'] == branchId) movedOut += numOf(t['litres']);
  }
  return (delivered: delivered, movedIn: movedIn, movedOut: movedOut);
}

/// The three branches and how far each is for the day.
class BranchesScreen extends ConsumerWidget {
  const BranchesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    final day = ref.watch(selectedDayProvider);
    final server = ref.watch(todayViewProvider(isoDay(day))).valueOrNull;
    final cards = {for (final c in (server?.data['branches'] as List? ?? const [])) c['branch_id']: c};

    return Scaffold(
      appBar: AppBar(title: const Text('Branches')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(longDay(day), style: const TextStyle(fontSize: 17, color: AppColors.grey, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          for (final b in repo.branches()) ...[
            _BranchCard(branch: b, done: repo.branchDay(b['id'], day) != null, server: cards[b['id']]),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            onPressed: () => context.push('/transfer'),
            icon: const Icon(Icons.swap_horiz_rounded),
            label: const Text('Move milk or mala'),
          ),
        ],
      ),
    );
  }
}

class _BranchCard extends StatelessWidget {
  const _BranchCard({required this.branch, required this.done, this.server});

  final Map<String, dynamic> branch;
  final bool done;
  final Map? server;

  @override
  Widget build(BuildContext context) {
    final gap = server?['money_gap'];
    final weekly = branch['cash_cycle'] == 'weekly';
    return DCard(
      onTap: () => context.push('/branch/${branch['id']}'),
      child: Row(
        children: [
          Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
              color: done ? AppColors.green : AppColors.track, size: 34),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(branch['name'], style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                Text(
                  done ? 'End of day entered' : 'Leftovers and money to enter',
                  style: const TextStyle(fontSize: 15, color: AppColors.grey),
                ),
                if (weekly) const Text('Money checked weekly', style: TextStyle(fontSize: 15, color: AppColors.grey)),
                if (gap != null && numOf(gap) < 0)
                  Text('${ksh(-numOf(gap))} missing',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.red)),
                if (branch['sells_mala'] == true && server != null)
                  Text('Mala: ${litres(server!['mala_ready'])} ready · ${litres(server!['mala_setting'])} setting',
                      style: const TextStyle(fontSize: 15, color: AppColors.blue, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.grey, size: 30),
        ],
      ),
    );
  }
}

/// End of day at one branch: leftover milk, money, mala.
class BranchDayScreen extends ConsumerStatefulWidget {
  const BranchDayScreen({super.key, required this.branchId});

  final String branchId;

  @override
  ConsumerState<BranchDayScreen> createState() => _BranchDayScreenState();
}

class _BranchDayScreenState extends ConsumerState<BranchDayScreen> {
  final _leftover = TextEditingController();
  final _mpesa = TextEditingController();
  final _cash = TextEditingController();
  final _malaSold = TextEditingController();
  final _weekAmount = TextEditingController();
  String _weekMethod = 'cash';
  late DateTime _day;
  bool _busy = false;

  Map<String, dynamic> get _branch => ref.read(repositoryProvider).row('branches', widget.branchId) ?? {};
  bool get _weekly => _branch['cash_cycle'] == 'weekly';

  Map<String, dynamic>? _receipt(DairyRepository repo, String method) {
    for (final r in repo.onDay('money_receipts', _day)) {
      if (r['branch_id'] == widget.branchId && r['method'] == method) return r;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _day = ref.read(selectedDayProvider);
    final repo = ref.read(repositoryProvider);
    final report = repo.branchDay(widget.branchId, _day);
    _leftover.text = typedText(report?['milk_leftover']);
    _malaSold.text = typedText(report?['mala_sold']);
    if (!_weekly) {
      _mpesa.text = typedText(_receipt(repo, 'mpesa')?['amount']);
      _cash.text = typedText(_receipt(repo, 'cash')?['amount']);
    }
  }

  @override
  void dispose() {
    for (final c in [_leftover, _mpesa, _cash, _malaSold, _weekAmount]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveReceipt(DairyRepository repo, String method, TextEditingController box) async {
    final amount = parseTyped(box.text);
    final existing = _receipt(repo, method);
    if (amount == null || amount == 0) {
      if (existing != null) await repo.delete('money_receipts', existing['id']);
      return;
    }
    if (existing != null && numOf(existing['amount']) == amount) return;
    await repo.save(
      'money_receipts',
      {'branch_id': widget.branchId, 'day': isoDay(_day), 'method': method, 'amount': amount.toStringAsFixed(2)},
      id: existing?['id'],
    );
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    final existing = repo.branchDay(widget.branchId, _day);
    final mala = parseTyped(_malaSold.text);
    await repo.save(
      'branch_days',
      {
        'branch_id': widget.branchId,
        'day': isoDay(_day),
        'milk_leftover': (parseTyped(_leftover.text) ?? 0).toStringAsFixed(2),
        'mala_sold': mala?.toStringAsFixed(2),
      },
      id: existing?['id'],
    );
    if (!_weekly) {
      await _saveReceipt(repo, 'mpesa', _mpesa);
      await _saveReceipt(repo, 'cash', _cash);
    }
    if (!mounted) return;
    showSaved(context, 'Saved: ${_branch['name']}');
    context.pop();
  }

  Future<void> _addWeekMoney() async {
    final amount = parseTyped(_weekAmount.text);
    if (amount == null || amount <= 0) return;
    await ref.read(repositoryProvider).save('money_receipts', {
      'branch_id': widget.branchId,
      'day': isoDay(_day),
      'method': _weekMethod,
      'amount': amount.toStringAsFixed(2),
    });
    _weekAmount.clear();
    if (mounted) showSaved(context, 'Saved: ${ksh(amount)} from ${_branch['name']}');
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final branch = repo.row('branches', widget.branchId);
    if (branch == null) return const Scaffold(body: Center(child: Text('Branch not found')));
    final sellsMala = branch['sells_mala'] == true;
    final share = numOf(branch['attendant_rate_per_litre']);
    final milkPrice = repo.priceOn('milk', _day);
    final malaPrice = repo.priceOn('mala', _day);
    final flow = milkIn(repo, widget.branchId, _day);
    final prepaid = prepaidLitres(repo, widget.branchId, _day);
    final leftover = parseTyped(_leftover.text) ?? 0;
    final milkSold = (flow.delivered + flow.movedIn - flow.movedOut - leftover - prepaid).clamp(0, double.infinity).toDouble();
    final weekFrom = weekStart(_day);
    final ledgerKey = '${widget.branchId}|${isoDay(_weekly ? weekFrom : _day)}|${isoDay(_weekly ? weekFrom.add(const Duration(days: 6)) : _day)}';
    final ledger = ref.watch(ledgerProvider(ledgerKey)).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(branch['name'])),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text('${longDay(_day)} · end of day',
              style: const TextStyle(fontSize: 17, color: AppColors.grey, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          DCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('MILK IN TODAY',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: AppColors.grey)),
                const SizedBox(height: 6),
                _line('Delivered', litres(flow.delivered)),
                if (flow.movedIn > 0) _line('Moved in from other branches', litres(flow.movedIn)),
                if (flow.movedOut > 0) _line('Moved to other branches', '- ${litres(flow.movedOut)}'),
                if (prepaid > 0) _line('Prepaid customers (already paid)', '- ${litres(prepaid)}'),
                TextButton.icon(
                  onPressed: () => context.push('/transfer'),
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: const Text('Move milk or mala'),
                ),
              ],
            ),
          ),
          const SectionLabel('What the attendant told you'),
          EntryRow(
            title: 'Milk left over',
            subtitle: sellsMala ? 'It becomes mala' : 'Move it to a branch that makes mala',
            box: NumberBox(controller: _leftover, unit: 'L', onChanged: (_) => setState(() {})),
          ),
          if (sellsMala) ...[
            const SizedBox(height: 10),
            EntryRow(
              title: 'Mala sold',
              titleColor: AppColors.blue,
              subtitle: 'Only if they know',
              box: NumberBox(controller: _malaSold, unit: 'L', hint: '?', tint: AppColors.blueTint, onChanged: (_) => setState(() {})),
            ),
          ],
          if (!_weekly) ...[
            const SectionLabel('Money'),
            EntryRow(
              title: branch['name'] == 'Kahiga' ? 'M-Pesa till' : 'M-Pesa',
              subtitle: branch['name'] == 'Kahiga' ? 'Check the till' : 'Pochi la Biashara',
              box: NumberBox(controller: _mpesa, unit: 'KSh', decimals: false, onChanged: (_) => setState(() {})),
            ),
            const SizedBox(height: 10),
            EntryRow(
              title: 'Cash you collected',
              subtitle: share > 0 ? 'After the attendant\'s share' : null,
              box: NumberBox(controller: _cash, unit: 'KSh', decimals: false, onChanged: (_) => setState(() {})),
            ),
            const SizedBox(height: 14),
            _check(milkSold, share, milkPrice, malaPrice, sellsMala),
          ] else ...[
            const SectionLabel('Money this week'),
            _weekMoney(repo, weekFrom),
          ],
          if (ledger != null) ..._serverCheck(ledger, sellsMala),
          if (sellsMala) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => context.push('/mala/${widget.branchId}'),
              icon: const Icon(Icons.water_drop_outlined),
              label: const Text('Mala here, count or thrown away'),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SaveBar(label: 'Save ${branch['name']}', busy: _busy, onPressed: _save),
    );
  }

  /// The check worked out on the phone as Margaret types.
  Widget _check(double milkSold, double share, double milkPrice, double malaPrice, bool sellsMala) {
    final received = (parseTyped(_mpesa.text) ?? 0) + (parseTyped(_cash.text) ?? 0);
    final malaKnown = parseTyped(_malaSold.text);
    final milkDue = milkSold * (milkPrice - share);
    final malaDue = (malaKnown ?? 0) * (malaPrice - share);
    final expected = milkDue + malaDue;
    final difference = received - expected;
    final shareTotal = (milkSold + (malaKnown ?? 0)) * share;

    String title;
    NoticeKind kind;
    if (difference.abs() < 1) {
      title = 'All the money is here';
      kind = NoticeKind.good;
    } else if (difference < 0) {
      title = '${ksh(-difference)} missing';
      kind = NoticeKind.gap;
    } else if (sellsMala && malaKnown == null) {
      final guess = difference / (malaPrice - share);
      title = '${ksh(difference)} from mala (about ${litres(guess.toStringAsFixed(1))})';
      kind = NoticeKind.mala;
    } else {
      title = '${ksh(difference)} more than expected';
      kind = NoticeKind.warning;
    }
    final (bg, fg) = switch (kind) {
      NoticeKind.gap => (AppColors.redTint, AppColors.red),
      NoticeKind.good => (AppColors.greenTint, AppColors.greenDark),
      NoticeKind.mala => (AppColors.blueTint, AppColors.blue),
      NoticeKind.warning => (AppColors.amberTint, AppColors.amber),
    };
    return DCard(
      color: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: fg)),
          const SizedBox(height: 8),
          _line('Milk sold ${litresNumber(milkSold)} L × ${litresNumber(milkPrice)}', ksh(milkSold * milkPrice)),
          if (malaKnown != null)
            _line('Mala sold ${litresNumber(malaKnown)} L × ${litresNumber(malaPrice)}', ksh(malaKnown * malaPrice)),
          if (share > 0) _line('Attendant keeps ${litresNumber(share)} per litre', '- ${ksh(shareTotal)}'),
          const Divider(),
          _line('Should reach you', ksh(expected), strong: true),
          _line('You received', ksh(received), strong: true),
        ],
      ),
    );
  }

  Widget _weekMoney(DairyRepository repo, DateTime from) {
    final to = from.add(const Duration(days: 6));
    final receipts = repo.rows('money_receipts').where((r) {
      final d = r['day'] as String;
      return r['branch_id'] == widget.branchId && d.compareTo(isoDay(from)) >= 0 && d.compareTo(isoDay(to)) <= 0;
    }).toList()
      ..sort((a, b) => (a['day'] as String).compareTo(b['day'] as String));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${shortDay(from)} to ${shortDay(to)}', style: const TextStyle(fontSize: 16, color: AppColors.grey)),
        const SizedBox(height: 8),
        for (final r in receipts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DCard(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${shortDay(parseDay(r['day']))} · ${r['method'] == 'mpesa' ? 'M-Pesa' : 'Cash'}',
                        style: const TextStyle(fontSize: 17)),
                  ),
                  Text(ksh(r['amount']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: () => repo.delete('money_receipts', r['id']),
                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                  ),
                ],
              ),
            ),
          ),
        DCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Money received', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                  NumberBox(controller: _weekAmount, unit: 'KSh', decimals: false),
                ],
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'cash', label: Text('Cash')),
                  ButtonSegment(value: 'mpesa', label: Text('M-Pesa')),
                ],
                selected: {_weekMethod},
                onSelectionChanged: (s) => setState(() => _weekMethod = s.first),
              ),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: _addWeekMoney, child: const Text('Add money')),
            ],
          ),
        ),
      ],
    );
  }

  /// The app's own check (from the server), including mala worked out from the money.
  List<Widget> _serverCheck(ViewResult<Map<String, dynamic>> ledger, bool sellsMala) {
    final days = (ledger.data['days'] as List).cast<Map>();
    final closing = days.where((d) => d['money_gap'] != null).toList();
    final today = days.where((d) => d['day'] == isoDay(_day)).firstOrNull;
    return [
      const SectionLabel('Checked by the app'),
      if (ledger.stale) StaleNote(savedAt: ledger.savedAt),
      for (final d in closing)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Notice(
            kind: numOf(d['money_gap']) < -0.5 ? NoticeKind.gap : NoticeKind.good,
            title: numOf(d['money_gap']) < -0.5
                ? '${ksh(-numOf(d['money_gap']))} missing${_weekly ? ' this week' : ''}'
                : 'Money matches${_weekly ? ' for the week' : ''}',
            body: 'Expected ${ksh(d['expected_money'])}, received ${ksh(d['money_received'])}'
                '${d['mala_sold_source'] == 'worked_out' ? '. Mala sold worked out from the money: ${litres(d['mala_sold'])}.' : '.'}',
          ),
        ),
      if (_weekly && closing.isEmpty)
        const Notice(kind: NoticeKind.warning, title: 'Checked when the week ends', body: 'Mathare money is compared on Sunday.'),
      if (sellsMala && today != null)
        Notice(
          kind: NoticeKind.mala,
          title: 'Mala: ${litres(today['mala_ready'])} ready · ${litres(today['mala_setting'])} setting',
          body: 'After today. New mala is ready next day, or after 2 days if the container was empty.',
        ),
      for (final w in (today?['warnings'] as List? ?? const []))
        Padding(padding: const EdgeInsets.only(top: 8), child: Notice(kind: NoticeKind.warning, title: w as String)),
    ];
  }

  Widget _line(String label, String value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(label, style: TextStyle(fontSize: 16, fontWeight: strong ? FontWeight.w800 : FontWeight.w400))),
            Text(value, style: TextStyle(fontSize: strong ? 18 : 16, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}
