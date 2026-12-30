import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/services/dairy_repository.dart';
import '../../../shared/widgets/widgets.dart';
import '../../branches/screens/transfer_mala_screens.dart' show ChoiceGrid;

IconData categoryIcon(String key) => switch (key) {
      'fuel' => Icons.two_wheeler_rounded,
      'electricity' => Icons.bolt_rounded,
      'water' => Icons.water_rounded,
      'cows' => Icons.pets_rounded,
      'worker' => Icons.person_rounded,
      'rent' => Icons.storefront_rounded,
      'family' => Icons.family_restroom_rounded,
      _ => Icons.receipt_long_rounded,
    };

/// The Money tab: this month's money out, fixed costs and prepaid customers.
class MoneyScreen extends ConsumerWidget {
  const MoneyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    final day = ref.watch(selectedDayProvider);
    final monthPrefix = isoDay(day).substring(0, 7);
    final expenses = repo.rows('expenses').where((e) => (e['day'] as String).startsWith(monthPrefix)).toList()
      ..sort((a, b) => (b['day'] as String).compareTo(a['day'] as String));
    final business = expenses.where((e) => e['category'] != 'family').fold(0.0, (s, e) => s + numOf(e['amount']));
    final family = expenses.where((e) => e['category'] == 'family').fold(0.0, (s, e) => s + numOf(e['amount']));
    final branchNames = {for (final b in repo.branches()) b['id']: b['name']};

    return Scaffold(
      appBar: AppBar(title: const Text('Money')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const SyncBanner(),
          FilledButton.icon(
            onPressed: () => context.push('/money/add'),
            icon: const Icon(Icons.add_rounded, size: 28),
            label: const Text('Add money out'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.push('/branches'),
            icon: const Icon(Icons.storefront_rounded),
            label: const Text('Money from branches'),
          ),
          const SectionLabel('This month'),
          DCard(
            child: Column(
              children: [
                _line('Business costs', ksh(business)),
                _line('Family money (not a cost)', ksh(family)),
              ],
            ),
          ),
          const SectionLabel('Prepaid customers'),
          DCard(
            onTap: () => context.push('/prepaid'),
            child: Row(
              children: [
                const Icon(Icons.people_alt_outlined, color: AppColors.green, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${repo.rows('prepaid_customers').length} customers · tap to see or add',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.grey),
              ],
            ),
          ),
          const SectionLabel('Fixed every month'),
          for (final r in repo.rows('recurring_expenses').where((r) => r['active'] != false))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DCard(
                onTap: () => _editFixed(context, repo, r),
                child: Row(
                  children: [
                    Icon(categoryIcon(r['category']), color: AppColors.grey),
                    const SizedBox(width: 12),
                    Expanded(child: Text(r['note'] ?? ExpenseCategory.byKey(r['category']).label, style: const TextStyle(fontSize: 17))),
                    Text(ksh(r['amount']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 4),
                    const Icon(Icons.edit_outlined, color: AppColors.grey, size: 20),
                  ],
                ),
              ),
            ),
          const SectionLabel('Money out this month'),
          if (expenses.isEmpty) const Text('Nothing yet.', style: TextStyle(fontSize: 17, color: AppColors.grey)),
          for (final e in expenses)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DCard(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(
                  children: [
                    Icon(categoryIcon(e['category']), color: e['category'] == 'family' ? AppColors.amber : AppColors.grey),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(ExpenseCategory.byKey(e['category']).label,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                          Text(
                            [
                              shortDay(parseDay(e['day'])),
                              if (e['branch_id'] != null) branchNames[e['branch_id']],
                              if (e['note'] != null) e['note'],
                            ].join(' · '),
                            style: const TextStyle(fontSize: 15, color: AppColors.grey),
                          ),
                        ],
                      ),
                    ),
                    Text(ksh(e['amount']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    IconButton(
                      tooltip: 'Remove',
                      onPressed: () => _confirmDelete(context, repo, e),
                      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, DairyRepository repo, Map<String, dynamic> e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this?'),
        content: Text('${ExpenseCategory.byKey(e['category']).label}: ${ksh(e['amount'])}', style: const TextStyle(fontSize: 19)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove', style: TextStyle(color: AppColors.red))),
        ],
      ),
    );
    if (ok == true) await repo.delete('expenses', e['id']);
  }

  Future<void> _editFixed(BuildContext context, DairyRepository repo, Map<String, dynamic> r) async {
    final box = TextEditingController(text: typedText(r['amount']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(r['note'] ?? 'Monthly amount'),
        content: Row(
          children: [
            const Expanded(child: Text('Every month', style: TextStyle(fontSize: 18))),
            NumberBox(controller: box, unit: 'KSh', decimals: false),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    final amount = parseTyped(box.text);
    if (ok == true && amount != null && amount > 0) {
      await repo.save('recurring_expenses', {'amount': amount.toStringAsFixed(2)}, id: r['id']);
    }
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 17)),
            Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}

/// Add fuel, electricity, water, cows, family money...
class AddExpenseScreen extends ConsumerStatefulWidget {
  const AddExpenseScreen({super.key});

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _category = 'fuel';
  String? _branch;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseTyped(_amount.text);
    if (amount == null || amount <= 0) {
      showProblem(context, 'Type the amount.');
      return;
    }
    setState(() => _busy = true);
    final day = ref.read(selectedDayProvider);
    await ref.read(repositoryProvider).save('expenses', {
      'day': isoDay(day),
      'category': _category,
      'amount': amount.toStringAsFixed(2),
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      'branch_id': _branch,
    });
    if (!mounted) return;
    showSaved(context, 'Saved: ${ExpenseCategory.byKey(_category).label} ${ksh(amount)}');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final day = ref.watch(selectedDayProvider);
    final category = ExpenseCategory.byKey(_category);
    final needsBranch = {'rent', 'electricity', 'water'}.contains(_category);
    return Scaffold(
      appBar: AppBar(title: const Text('Money out')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(longDay(day), style: const TextStyle(fontSize: 17, color: AppColors.grey, fontWeight: FontWeight.w700)),
          const SectionLabel('What for'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.3,
            children: [
              for (final c in ExpenseCategory.all)
                Material(
                  color: _category == c.key ? AppColors.green : AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => setState(() => _category = c.key),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _category == c.key ? AppColors.green : AppColors.track, width: 2),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Icon(categoryIcon(c.key), color: _category == c.key ? Colors.white : AppColors.grey),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(c.label,
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: _category == c.key ? Colors.white : AppColors.ink)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(category.hint, style: const TextStyle(fontSize: 15, color: AppColors.grey)),
          if (!category.countsAgainstProfit) ...[
            const SizedBox(height: 8),
            const Notice(kind: NoticeKind.warning, title: 'Shown apart from profit', body: 'Family money is not a business cost.'),
          ],
          if (needsBranch) ...[
            const SectionLabel('Which branch (optional)'),
            ChoiceGrid(
              options: {for (final b in repo.branches()) b['id'] as String: b['name'] as String},
              selected: _branch,
              onSelected: (v) => setState(() => _branch = _branch == v ? null : v),
            ),
          ],
          const SizedBox(height: 16),
          EntryRow(title: 'Amount', box: NumberBox(controller: _amount, unit: 'KSh', decimals: false)),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
        ],
      ),
      bottomNavigationBar: SaveBar(label: 'Save', busy: _busy, onPressed: _save),
    );
  }
}

/// Customers who pay ahead (at Subukia Centre) and take ¾ L or 1 L a day.
class PrepaidScreen extends ConsumerWidget {
  const PrepaidScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    final today = isoDay(dayOnly(DateTime.now()));
    final branchNames = {for (final b in repo.branches()) b['id']: b['name']};
    final customers = repo.rows('prepaid_customers')..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));

    return Scaffold(
      appBar: AppBar(title: const Text('Prepaid customers')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          FilledButton.icon(
            onPressed: () => _addCustomer(context, repo),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('Add customer'),
          ),
          const SizedBox(height: 12),
          for (final c in customers) ...[
            Builder(builder: (context) {
              final payments = repo.rows('prepaid_payments').where((p) => p['customer_id'] == c['id']).toList()
                ..sort((a, b) => (a['end_day'] as String).compareTo(b['end_day'] as String));
              final paidUntil = payments.isEmpty ? null : payments.last['end_day'] as String;
              final active = paidUntil != null && paidUntil.compareTo(today) >= 0;
              final endingSoon = active &&
                  parseDay(paidUntil).difference(parseDay(today)).inDays <= 3;
              return DCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c['name'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    Text('${litres(c['daily_litres'])} a day · ${branchNames[c['branch_id']] ?? ''}',
                        style: const TextStyle(fontSize: 16, color: AppColors.grey)),
                    const SizedBox(height: 6),
                    Text(
                      paidUntil == null
                          ? 'Not paid yet'
                          : active
                              ? 'Paid until ${shortDay(parseDay(paidUntil))}'
                              : 'Ended ${shortDay(parseDay(paidUntil))}',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: endingSoon || !active ? AppColors.amber : AppColors.green,
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: () => _addPayment(context, repo, c), child: const Text('They paid')),
                  ],
                ),
              );
            }),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Future<void> _addCustomer(BuildContext context, DairyRepository repo) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    var daily = '1';
    final subukia = repo.branches().where((b) => b['name'] == 'Subukia Centre').firstOrNull ?? repo.branches().firstOrNull;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('New prepaid customer'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name')),
                const SizedBox(height: 10),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone (optional)')),
                const SizedBox(height: 14),
                ChoiceGrid(
                  options: const {'0.75': '¾ L a day', '1': '1 L a day'},
                  selected: daily,
                  onSelected: (v) => setState(() => daily = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty && subukia != null) {
      await repo.save('prepaid_customers', {
        'name': name.text.trim(),
        'phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
        'branch_id': subukia['id'],
        'daily_litres': daily,
        'active': true,
      });
    }
  }

  Future<void> _addPayment(BuildContext context, DairyRepository repo, Map<String, dynamic> customer) async {
    final amount = TextEditingController();
    var weeks = '2';
    final start = dayOnly(DateTime.now());
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('${customer['name']} paid'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChoiceGrid(
                options: const {'2': '2 weeks', '4': '1 month'},
                selected: weeks,
                onSelected: (v) => setState(() => weeks = v),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(child: Text('Amount', style: TextStyle(fontSize: 18))),
                  NumberBox(controller: amount, unit: 'KSh', decimals: false),
                ],
              ),
              const SizedBox(height: 8),
              Text('From ${shortDay(start)}', style: const TextStyle(fontSize: 15, color: AppColors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    final value = parseTyped(amount.text);
    if (ok == true && value != null && value > 0) {
      final days = weeks == '2' ? 14 : DateTime(start.year, start.month + 1, start.day).difference(start).inDays;
      await repo.save('prepaid_payments', {
        'customer_id': customer['id'],
        'paid_on': isoDay(start),
        'amount': value.toStringAsFixed(2),
        'method': 'cash',
        'start_day': isoDay(start),
        'end_day': isoDay(start.add(Duration(days: days - 1))),
      });
    }
  }
}
