import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';

/// Litres per farmer for one session. Anything above this asks "Is that right?"
const _checkAbove = 80.0;

class MilkEntryScreen extends ConsumerStatefulWidget {
  const MilkEntryScreen({super.key, required this.session});

  final String session; // morning | evening

  @override
  ConsumerState<MilkEntryScreen> createState() => _MilkEntryScreenState();
}

class _MilkEntryScreenState extends ConsumerState<MilkEntryScreen> {
  final Map<String, TextEditingController> _boxes = {};
  late DateTime _day;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _day = ref.read(selectedDayProvider);
    final repo = ref.read(repositoryProvider);
    for (final f in repo.farmers()) {
      final existing = repo.collection(f['id'], _day, widget.session);
      _boxes[f['id']] = TextEditingController(text: typedText(existing?['litres']));
    }
  }

  @override
  void dispose() {
    for (final c in _boxes.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _total => _boxes.values.fold(0.0, (s, c) => s + (parseTyped(c.text) ?? 0));

  Future<void> _save() async {
    final repo = ref.read(repositoryProvider);
    final names = {for (final f in repo.farmers()) f['id']: f['name']};
    final big = _boxes.entries.where((e) => (parseTyped(e.value.text) ?? 0) > _checkAbove).toList();
    if (big.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Is this right?'),
          content: Text(
            big.map((e) => '${names[e.key]}: ${e.value.text} L').join('\n'),
            style: const TextStyle(fontSize: 20),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Change it')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(120, 52)),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Yes, save'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() => _busy = true);
    for (final entry in _boxes.entries) {
      final litresValue = parseTyped(entry.value.text);
      final existing = repo.collection(entry.key, _day, widget.session);
      if (litresValue == null || litresValue == 0) {
        if (existing != null) await repo.delete('collections', existing['id']);
        continue;
      }
      if (existing != null && numOf(existing['litres']) == litresValue) continue;
      await repo.save(
        'collections',
        {'farmer_id': entry.key, 'day': isoDay(_day), 'session': widget.session, 'litres': litresValue.toStringAsFixed(2)},
        id: existing?['id'],
      );
    }
    if (!mounted) return;
    showSaved(context, 'Saved: ${widget.session} milk ${litres(_total)}');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final farmers = repo.farmers();
    final yesterday = _day.subtract(const Duration(days: 1));
    final title = widget.session == 'morning' ? 'Morning milk' : 'Evening milk';
    final filled = _boxes.values.where((c) => (parseTyped(c.text) ?? 0) > 0).length;

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: Text(longDay(_day), style: const TextStyle(fontSize: 17, color: AppColors.grey, fontWeight: FontWeight.w700))),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(litres(_total), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: AppColors.green)),
                    Text('$filled of ${farmers.length} entered', style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: farmers.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Notice(kind: NoticeKind.warning, title: 'No farmers yet', body: 'Add farmers in the Farmers tab.'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                    itemCount: farmers.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      if (i == farmers.length) {
                        return const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Text('Leave a box empty if a farmer brought no milk.',
                              style: TextStyle(fontSize: 15, color: AppColors.grey)),
                        );
                      }
                      final f = farmers[i];
                      final before = repo.collection(f['id'], yesterday, widget.session);
                      final hint = f['is_own_supply'] == true
                          ? "Margaret's own cows"
                          : before == null
                              ? 'None yesterday'
                              : 'Yesterday ${litres(before['litres'])}';
                      return EntryRow(
                        title: f['name'],
                        subtitle: hint,
                        box: NumberBox(
                          controller: _boxes.putIfAbsent(f['id'], () => TextEditingController()),
                          unit: 'L',
                          label: '${f['name']} litres',
                          onChanged: (_) => setState(() {}),
                          textInputAction: i == farmers.length - 1 ? TextInputAction.done : TextInputAction.next,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SaveBar(label: 'Save ${widget.session} milk', busy: _busy, onPressed: _save),
    );
  }
}
