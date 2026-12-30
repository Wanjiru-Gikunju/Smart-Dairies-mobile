import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/services/api_client.dart';
import '../../../shared/services/dairy_repository.dart';
import '../../../shared/widgets/widgets.dart';

/// Litres a farmer brought in the month of [day], from what is on the phone.
double monthLitres(DairyRepository repo, String farmerId, DateTime day) {
  final prefix = isoDay(day).substring(0, 7);
  return repo
      .rows('collections')
      .where((c) => c['farmer_id'] == farmerId && (c['day'] as String).startsWith(prefix))
      .fold(0.0, (s, c) => s + numOf(c['litres']));
}

/// The Farmers tab.
class FarmersScreen extends ConsumerWidget {
  const FarmersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    final day = ref.watch(selectedDayProvider);
    final farmers = repo.farmers();
    final stopped = repo.farmers(activeOnly: false).where((f) => f['active'] == false).toList();
    final monthStart = DateTime(day.year, day.month);
    final unrated = farmers
        .where((f) => f['is_own_supply'] != true)
        .where((f) => !repo.rows('farmer_rates').any((r) => r['farmer_id'] == f['id'] && r['effective_from'] == isoDay(monthStart)))
        .length;

    Widget tile(Map<String, dynamic> f) {
      final own = f['is_own_supply'] == true;
      final rate = own ? repo.priceOn('milk', day) : repo.rateOn(f['id'], day);
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DCard(
          color: own ? AppColors.greenTint : null,
          onTap: () => context.push('/farmer/${f['id']}'),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: own ? AppColors.green : AppColors.track,
                child: Text((f['name'] as String).substring(0, 1).toUpperCase(),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: own ? Colors.white : AppColors.ink)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f['name'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    Text(
                      own
                          ? 'Margaret\'s cows · valued at ${ksh(rate)}/L'
                          : rate == null
                              ? 'No rate yet'
                              : '${ksh(rate)} per litre',
                      style: TextStyle(fontSize: 16, color: rate == null ? AppColors.amber : AppColors.grey, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(litres(monthLitres(repo, f['id'], day)), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  const Text('this month', style: TextStyle(fontSize: 14, color: AppColors.grey)),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Farmers')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const SyncBanner(),
          if (unrated > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Notice(
                kind: NoticeKind.warning,
                title: 'Rates for ${monthName(day.year, day.month)} not confirmed',
                body: 'Tap to set each farmer\'s rate for the month.',
                onTap: () => context.push('/rates'),
              ),
            ),
          for (final f in farmers) tile(f),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/rates'),
                  icon: const Icon(Icons.price_change_outlined),
                  label: const Text('Rates'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => editFarmer(context, repo, null),
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('Add farmer'),
                ),
              ),
            ],
          ),
          if (stopped.isNotEmpty) ...[
            const SectionLabel('Stopped bringing milk'),
            for (final f in stopped)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(f['name'], style: const TextStyle(fontSize: 18, color: AppColors.grey)),
                trailing: TextButton(
                  onPressed: () => repo.save('farmers', {'active': true}, id: f['id']),
                  child: const Text('Bring back'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Add a farmer (when [farmer] is null) or change their name and phone.
Future<void> editFarmer(BuildContext context, DairyRepository repo, Map<String, dynamic>? farmer) async {
  final name = TextEditingController(text: farmer?['name'] ?? '');
  final phone = TextEditingController(text: farmer?['phone'] ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(farmer == null ? 'New farmer' : 'Change details'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            autofocus: farmer == null,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 19),
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            style: const TextStyle(fontSize: 19),
            decoration: const InputDecoration(labelText: 'Phone (optional)'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
      ],
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  final others = repo.rows('farmers').where((f) => f['id'] != farmer?['id']);
  await repo.save('farmers', {
    'name': name.text.trim(),
    'phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
    if (farmer == null) ...{
      'is_own_supply': false,
      'active': true,
      'sort_order': others.fold<int>(0, (m, f) => (f['sort_order'] ?? 0) > m ? f['sort_order'] : m) + 1,
    },
  }, id: farmer?['id']);
}

/// One farmer: this month, rate, advances, slip.
class FarmerScreen extends ConsumerWidget {
  const FarmerScreen({super.key, required this.farmerId});

  final String farmerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    final day = ref.watch(selectedDayProvider);
    final farmer = repo.row('farmers', farmerId);
    if (farmer == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Farmer not found.')));
    }
    final own = farmer['is_own_supply'] == true;
    final prefix = isoDay(day).substring(0, 7);
    final rates = repo.rows('farmer_rates').where((r) => r['farmer_id'] == farmerId && (r['effective_from'] as String).startsWith(prefix)).toList()
      ..sort((a, b) => (a['effective_from'] as String).compareTo(b['effective_from'] as String));
    final advances = repo.rows('advances').where((a) => a['farmer_id'] == farmerId && (a['day'] as String).startsWith(prefix)).toList()
      ..sort((a, b) => (a['day'] as String).compareTo(b['day'] as String));
    final advancesTotal = advances.fold(0.0, (s, a) => s + numOf(a['amount']));
    final litresThisMonth = monthLitres(repo, farmerId, day);

    return Scaffold(
      appBar: AppBar(
        title: Text(farmer['name']),
        actions: [
          IconButton(tooltip: 'Change details', onPressed: () => editFarmer(context, repo, farmer), icon: const Icon(Icons.edit_outlined)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          if (farmer['phone'] != null)
            Text(farmer['phone'], style: const TextStyle(fontSize: 17, color: AppColors.grey)),
          SectionLabel(monthName(day.year, day.month)),
          DCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Milk brought', style: TextStyle(fontSize: 16, color: AppColors.grey)),
                      Text(litres(litresThisMonth), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                if (!own)
                  FilledButton.tonal(
                    onPressed: () => context.push('/slip/$farmerId/${day.year}/${day.month}'),
                    child: const Text('Slip'),
                  ),
              ],
            ),
          ),
          if (own) ...[
            const SizedBox(height: 12),
            Notice(
              kind: NoticeKind.good,
              title: 'Worth ${ksh(litresThisMonth * repo.priceOn('milk', day))}',
              body: 'Margaret\'s own milk at ${ksh(repo.priceOn('milk', day))} a litre. Never paid out.',
            ),
          ] else ...[
            const SectionLabel('Rate'),
            DCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (rates.isEmpty)
                    Text(
                      repo.rateOn(farmerId, day) == null
                          ? 'No rate yet.'
                          : '${ksh(repo.rateOn(farmerId, day))} per litre (from before; not confirmed for this month)',
                      style: const TextStyle(fontSize: 17, color: AppColors.amber, fontWeight: FontWeight.w700),
                    ),
                  for (final r in rates)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text(
                        '${ksh(r['rate_per_litre'])} per litre from ${shortDay(parseDay(r['effective_from']))}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => _changeRate(context, ref, farmer, day),
                    child: const Text('Rate changed in the month'),
                  ),
                ],
              ),
            ),
            const SectionLabel('Advances'),
            FilledButton.icon(
              onPressed: () => _giveAdvance(context, repo, farmer, day),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Give advance'),
            ),
            const SizedBox(height: 10),
            if (advances.isEmpty) const Text('No advances this month.', style: TextStyle(fontSize: 17, color: AppColors.grey)),
            for (final a in advances)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DCard(
                  padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          [shortDay(parseDay(a['day'])), if (a['note'] != null) a['note']].join(' · '),
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                      Text(ksh(a['amount']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => repo.delete('advances', a['id']),
                        icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                      ),
                    ],
                  ),
                ),
              ),
            if (advances.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Total ${ksh(advancesTotal)}', textAlign: TextAlign.end, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text('${farmer['name']} stopped bringing milk?'),
                    content: const Text('They will be hidden from the milk list. Their past milk stays.', style: TextStyle(fontSize: 17)),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
                      TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Yes, stopped')),
                    ],
                  ),
                );
                if (ok == true) {
                  await repo.save('farmers', {'active': false}, id: farmerId);
                  if (context.mounted) context.pop();
                }
              },
              child: const Text('Stopped bringing milk', style: TextStyle(color: AppColors.red)),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _giveAdvance(BuildContext context, DairyRepository repo, Map<String, dynamic> farmer, DateTime day) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Advance to ${farmer['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(longDay(day), style: const TextStyle(fontSize: 15, color: AppColors.grey)),
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: Text('Amount', style: TextStyle(fontSize: 18))),
                NumberBox(controller: amount, unit: 'KSh', decimals: false),
              ],
            ),
            const SizedBox(height: 10),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'Note (optional)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    final value = parseTyped(amount.text);
    if (ok == true && value != null && value > 0) {
      await repo.save('advances', {
        'farmer_id': farmer['id'],
        'day': isoDay(day),
        'amount': value.toStringAsFixed(2),
        'note': note.text.trim().isEmpty ? null : note.text.trim(),
      });
      if (context.mounted) showSaved(context, 'Advance saved: ${ksh(value)}');
    }
  }

  /// A mid-month change: the new rate starts on a chosen day, and the slip
  /// shows two lines.
  Future<void> _changeRate(BuildContext context, WidgetRef ref, Map<String, dynamic> farmer, DateTime day) async {
    final repo = ref.read(repositoryProvider);
    final rate = TextEditingController();
    var from = day;
    final first = DateTime(day.year, day.month, 2);
    final last = DateTime(day.year, day.month + 1, 0);
    if (from.isBefore(first)) from = first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('New rate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Per litre', style: TextStyle(fontSize: 18))),
                  NumberBox(controller: rate, unit: 'KSh'),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Starting from', style: TextStyle(fontSize: 16, color: AppColors.grey)),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(context: context, initialDate: from, firstDate: first, lastDate: last);
                  if (picked != null) setState(() => from = picked);
                },
                icon: const Icon(Icons.calendar_today_rounded),
                label: Text(longDay(from)),
              ),
              const SizedBox(height: 8),
              Text('Milk before ${shortDay(from)} keeps the old rate.', style: const TextStyle(fontSize: 15, color: AppColors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    final value = parseTyped(rate.text);
    if (ok != true || value == null || value <= 0) return;
    try {
      await repo.sync(); // the farmer must be on the server first
      await repo.post('/farmers/${farmer['id']}/rate-change', {
        'rate_per_litre': value.toStringAsFixed(2),
        'effective_from': isoDay(from),
      });
      await repo.sync();
      if (context.mounted) showSaved(context, 'New rate ${ksh(value)} from ${shortDay(from)}');
    } catch (e) {
      if (context.mounted) showProblem(context, friendlyError(e));
    }
  }
}

/// Set every farmer's rate once, at the start of the month.
class RatesScreen extends ConsumerStatefulWidget {
  const RatesScreen({super.key});

  @override
  ConsumerState<RatesScreen> createState() => _RatesScreenState();
}

class _RatesScreenState extends ConsumerState<RatesScreen> {
  final _boxes = <String, TextEditingController>{};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _boxes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _confirm(String ym, List<dynamic> rows) async {
    final entries = <Map<String, dynamic>>[];
    for (final r in rows) {
      final value = parseTyped(_boxes[r['farmer_id']]?.text ?? '');
      if (value == null || value <= 0) {
        showProblem(context, 'Type a rate for ${r['farmer_name']}.');
        return;
      }
      entries.add({'farmer_id': r['farmer_id'], 'rate_per_litre': value.toStringAsFixed(2)});
    }
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    try {
      final parts = ym.split('-');
      await repo.post('/months/${parts[0]}/${parts[1]}/rates', {'rates': entries});
      await repo.sync();
      if (!mounted) return;
      showSaved(context, 'Rates confirmed');
      context.pop();
    } catch (e) {
      if (mounted) showProblem(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(selectedDayProvider);
    final ym = '${day.year}-${day.month}';
    final view = ref.watch(ratesProvider(ym));
    return Scaffold(
      appBar: AppBar(title: Text('Rates · ${monthName(day.year, day.month)}')),
      body: view.when(
        loading: () => const ViewStatus(),
        error: (e, _) => ViewStatus(error: e, onRetry: () => ref.invalidate(ratesProvider(ym))),
        data: (result) {
          final rows = result.data;
          for (final r in rows) {
            _boxes.putIfAbsent(r['farmer_id'], () => TextEditingController(text: r['rate'] == null ? '' : typedText(r['rate'])));
          }
          final allConfirmed = rows.isNotEmpty && rows.every((r) => r['confirmed'] == true);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              if (result.stale) StaleNote(savedAt: result.savedAt),
              Notice(
                kind: allConfirmed ? NoticeKind.good : NoticeKind.warning,
                title: allConfirmed ? 'Confirmed for this month' : 'Check each rate, then confirm',
                body: 'One rate for the whole month. If a rate changes mid-month, open the farmer and use "Rate changed in the month".',
              ),
              const SizedBox(height: 12),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DCard(
                    child: EntryRow(
                      title: r['farmer_name'],
                      subtitle: [
                        if (r['last_month_rate'] != null) 'Last month ${ksh(r['last_month_rate'])}',
                        for (final c in (r['mid_month_changes'] as List)) '${ksh(c['rate'])} from ${shortDay(parseDay(c['effective_from']))}',
                      ].join(' · '),
                      box: NumberBox(controller: _boxes[r['farmer_id']]!, unit: 'KSh/L'),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      bottomNavigationBar: view.valueOrNull == null || view.valueOrNull!.data.isEmpty
          ? null
          : SaveBar(label: 'Confirm rates', busy: _busy, onPressed: () => _confirm(ym, view.valueOrNull!.data)),
    );
  }
}
