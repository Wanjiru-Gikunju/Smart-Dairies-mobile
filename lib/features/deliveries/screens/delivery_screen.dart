import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';

/// Where a session's milk went: litres to each branch, plus home use.
class DeliveryScreen extends ConsumerStatefulWidget {
  const DeliveryScreen({super.key, required this.session});

  final String session;

  @override
  ConsumerState<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends ConsumerState<DeliveryScreen> {
  final Map<String, TextEditingController> _boxes = {};
  final _homeLitres = TextEditingController();
  final _homeNote = TextEditingController();
  late DateTime _day;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _day = ref.read(selectedDayProvider);
    final repo = ref.read(repositoryProvider);
    final branches = repo.branches();
    final anyEntered = branches.any((b) => repo.delivery(b['id'], _day, widget.session) != null);
    final collected = repo.collected(_day, session: widget.session);
    for (final b in branches) {
      final existing = repo.delivery(b['id'], _day, widget.session);
      var text = typedText(existing?['litres']);
      // Morning milk usually all goes to Kahiga: suggest it.
      if (!anyEntered && widget.session == 'morning' && b['name'] == 'Kahiga' && collected > 0) {
        text = litresNumber(collected);
      }
      _boxes[b['id']] = TextEditingController(text: text);
    }
  }

  @override
  void dispose() {
    for (final c in _boxes.values) {
      c.dispose();
    }
    _homeLitres.dispose();
    _homeNote.dispose();
    super.dispose();
  }

  double get _shared => _boxes.values.fold(0.0, (s, c) => s + (parseTyped(c.text) ?? 0));

  Future<void> _addHomeUse() async {
    final amount = parseTyped(_homeLitres.text);
    if (amount == null || amount <= 0) return;
    await ref.read(repositoryProvider).save('home_use', {
      'day': isoDay(_day),
      'litres': amount.toStringAsFixed(2),
      'note': _homeNote.text.trim().isEmpty ? null : _homeNote.text.trim(),
    });
    _homeLitres.clear();
    _homeNote.clear();
    if (mounted) showSaved(context, 'Saved: ${litres(amount)} home use');
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final repo = ref.read(repositoryProvider);
    if (parseTyped(_homeLitres.text) != null) await _addHomeUse();
    for (final entry in _boxes.entries) {
      final amount = parseTyped(entry.value.text);
      final existing = repo.delivery(entry.key, _day, widget.session);
      if (amount == null || amount == 0) {
        if (existing != null) await repo.delete('deliveries', existing['id']);
        continue;
      }
      if (existing != null && numOf(existing['litres']) == amount) continue;
      await repo.save(
        'deliveries',
        {'branch_id': entry.key, 'day': isoDay(_day), 'session': widget.session, 'litres': amount.toStringAsFixed(2)},
        id: existing?['id'],
      );
    }
    if (!mounted) return;
    showSaved(context, 'Saved: ${widget.session} delivery ${litres(_shared)}');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final branches = repo.branches();
    final collected = repo.collected(_day, session: widget.session);
    final left = collected - _shared;
    final homeToday = repo.onDay('home_use', _day);
    final title = widget.session == 'morning' ? 'Morning delivery' : 'Evening delivery';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(longDay(_day), style: const TextStyle(fontSize: 17, color: AppColors.grey, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          DCard(
            child: Column(
              children: [
                _line('${widget.session == 'morning' ? 'Morning' : 'Evening'} milk collected', litres(collected)),
                _line('Shared out below', litres(_shared)),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(left.abs() < 0.005 ? 'All shared out' : left > 0 ? 'Still to share' : 'More than collected',
                        style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: left.abs() < 0.005 ? AppColors.green : left > 0 ? AppColors.amber : AppColors.red)),
                    Text(litres(left.abs()), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  ],
                ),
              ],
            ),
          ),
          const SectionLabel('Milk taken to'),
          for (final b in branches) ...[
            EntryRow(
              title: b['name'],
              subtitle: b['name'] == 'Kahiga' ? 'Usually the morning milk' : 'Usually evening milk',
              box: NumberBox(
                controller: _boxes.putIfAbsent(b['id'], () => TextEditingController()),
                unit: 'L',
                label: '${b['name']} litres',
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SectionLabel('Home use'),
          for (final h in homeToday) ...[
            DCard(
              padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${litres(h['litres'])}${h['note'] != null ? ' · ${h['note']}' : ''}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: () => repo.delete('home_use', h['id']),
                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          DCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('Milk kept at home', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                    NumberBox(controller: _homeLitres, unit: 'L', label: 'Home use litres'),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _homeNote,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(fontSize: 18),
                  decoration: const InputDecoration(labelText: 'What for? (optional)', hintText: 'e.g. Grandfather'),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SaveBar(label: 'Save ${widget.session} delivery', busy: _busy, onPressed: _save),
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 17)),
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}
