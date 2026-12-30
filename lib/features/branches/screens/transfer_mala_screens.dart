import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';

/// Big tappable choices (used instead of dropdowns, which are fiddly).
class ChoiceGrid extends StatelessWidget {
  const ChoiceGrid({super.key, required this.options, required this.selected, required this.onSelected});

  final Map<String, String> options; // value -> label
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final e in options.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: selected == e.key,
            onSelected: (_) => onSelected(e.key),
            labelStyle: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: selected == e.key ? Colors.white : AppColors.ink,
            ),
            selectedColor: AppColors.green,
            backgroundColor: AppColors.card,
            showCheckmark: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            side: BorderSide(color: selected == e.key ? AppColors.green : AppColors.track, width: 2),
          ),
      ],
    );
  }
}

/// Milk or mala moved from one branch to another.
class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _litres = TextEditingController();
  final _note = TextEditingController();
  String? _from;
  String? _to;
  String _product = 'milk';
  bool _busy = false;

  @override
  void dispose() {
    _litres.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseTyped(_litres.text);
    if (_from == null || _to == null || _from == _to || amount == null || amount <= 0) {
      showProblem(context, 'Choose two different branches and type the litres.');
      return;
    }
    setState(() => _busy = true);
    final day = ref.read(selectedDayProvider);
    await ref.read(repositoryProvider).save('transfers', {
      'day': isoDay(day),
      'from_branch_id': _from,
      'to_branch_id': _to,
      'product': _product,
      'litres': amount.toStringAsFixed(2),
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
    });
    if (!mounted) return;
    showSaved(context, 'Saved: ${litres(amount)} of $_product moved');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final day = ref.watch(selectedDayProvider);
    final branches = {for (final b in repo.branches()) b['id'] as String: b['name'] as String};
    final malaBranches = {
      for (final b in repo.branches())
        if (b['sells_mala'] == true) b['id'] as String: b['name'] as String,
    };
    final names = {for (final b in repo.branches()) b['id']: b['name']};
    final today = repo.onDay('transfers', day);

    return Scaffold(
      appBar: AppBar(title: const Text('Move milk or mala')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(longDay(day), style: const TextStyle(fontSize: 17, color: AppColors.grey, fontWeight: FontWeight.w700)),
          const SectionLabel('What'),
          ChoiceGrid(
            options: const {'milk': 'Milk', 'mala': 'Mala'},
            selected: _product,
            onSelected: (v) => setState(() {
              _product = v;
              if (v == 'mala') {
                if (!malaBranches.containsKey(_from)) _from = null;
                if (!malaBranches.containsKey(_to)) _to = null;
              }
            }),
          ),
          const SectionLabel('From'),
          ChoiceGrid(
            options: _product == 'mala' ? malaBranches : branches,
            selected: _from,
            onSelected: (v) => setState(() => _from = v),
          ),
          const SectionLabel('To'),
          ChoiceGrid(
            options: _product == 'mala' ? malaBranches : branches,
            selected: _to,
            onSelected: (v) => setState(() => _to = v),
          ),
          const SizedBox(height: 16),
          EntryRow(title: 'How much', box: NumberBox(controller: _litres, unit: 'L')),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          if (today.isNotEmpty) ...[
            const SectionLabel('Moved today'),
            for (final t in today)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DCard(
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${litres(t['litres'])} ${t['product']}: ${names[t['from_branch_id']]} → ${names[t['to_branch_id']]}',
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => repo.delete('transfers', t['id']),
                        icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
      bottomNavigationBar: SaveBar(label: 'Save', busy: _busy, onPressed: _save),
    );
  }
}

/// Mala already at the branch (to start from), a real end-of-day count, or
/// mala thrown away because it went bad.
class MalaScreen extends ConsumerStatefulWidget {
  const MalaScreen({super.key, required this.branchId});

  final String branchId;

  @override
  ConsumerState<MalaScreen> createState() => _MalaScreenState();
}

class _MalaScreenState extends ConsumerState<MalaScreen> {
  final _litres = TextEditingController();
  final _note = TextEditingController();
  late String _kind;
  bool _busy = false;

  static const _labels = {
    'start': 'Mala already here',
    'count': 'Counted at end of day',
    'discard': 'Thrown away (went bad)',
  };

  @override
  void initState() {
    super.initState();
    // A branch with no mala entries yet starts with what is already there.
    final hasHistory = ref.read(repositoryProvider).rows('mala_events').any((e) => e['branch_id'] == widget.branchId);
    _kind = hasHistory ? 'count' : 'start';
  }

  @override
  void dispose() {
    _litres.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseTyped(_litres.text);
    if (amount == null || (_kind == 'discard' && amount <= 0)) {
      showProblem(context, 'Type the litres.');
      return;
    }
    setState(() => _busy = true);
    final day = ref.read(selectedDayProvider);
    await ref.read(repositoryProvider).save('mala_events', {
      'branch_id': widget.branchId,
      'day': isoDay(day),
      'kind': _kind,
      'litres': amount.toStringAsFixed(2),
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
    });
    if (!mounted) return;
    showSaved(
      context,
      switch (_kind) {
        'start' => 'Saved: ${litres(amount)} mala already here',
        'count' => 'Saved: mala count ${litres(amount)}',
        _ => 'Saved: ${litres(amount)} thrown away',
      },
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final branch = repo.row('branches', widget.branchId);
    final day = ref.watch(selectedDayProvider);
    final today = repo
        .onDay('mala_events', day)
        .where((e) => e['branch_id'] == widget.branchId)
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text('Mala at ${branch?['name'] ?? ''}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(longDay(day), style: const TextStyle(fontSize: 17, color: AppColors.grey, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ChoiceGrid(
            options: _labels,
            selected: _kind,
            onSelected: (v) => setState(() => _kind = v),
          ),
          const SizedBox(height: 16),
          EntryRow(
            title: switch (_kind) {
              'start' => 'Mala here this morning',
              'count' => 'Mala in the container now',
              _ => 'Mala thrown away',
            },
            titleColor: AppColors.blue,
            box: NumberBox(controller: _litres, unit: 'L', tint: AppColors.blueTint),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
          const SizedBox(height: 16),
          Notice(
            kind: NoticeKind.mala,
            title: switch (_kind) {
              'start' => 'Where the app starts from',
              'count' => 'Count after today\'s sales and moves',
              _ => 'Thrown away mala',
            },
            body: switch (_kind) {
              'start' => 'Weigh the mala before selling today. Sales and mala moved in today are added to this. It is not a gap.',
              'count' => 'This replaces the app\'s estimate. If it is less than expected, the difference shows as missing mala.',
              _ => 'It leaves the stock, so it is not counted as missing.',
            },
          ),
          if (today.isNotEmpty) ...[
            const SectionLabel('Entered for this day'),
            for (final e in today)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DCard(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('${_labels[e['kind']] ?? e['kind']}: ${litres(e['litres'])}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => repo.delete('mala_events', e['id']),
                        icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
      bottomNavigationBar: SaveBar(label: 'Save', busy: _busy, onPressed: _save),
    );
  }
}
