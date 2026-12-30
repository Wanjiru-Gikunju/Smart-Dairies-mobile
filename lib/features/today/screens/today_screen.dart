import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/services/dairy_repository.dart';
import '../../../shared/widgets/widgets.dart';

/// One step of Margaret's day.
class DayStep {
  DayStep(this.title, this.summary, this.done, this.route, {this.optional = false, this.todo});

  final String title;
  final String summary;
  final bool done;
  final String route;
  final bool optional;
  final String? todo; // what the big card says when this step is next
}

/// The steps, worked out from what is saved on the phone, so they tick
/// green straight away, even offline.
List<DayStep> buildSteps(DairyRepository repo, DateTime day) {
  final branches = repo.branches();
  String milkSummary(String session) {
    final rows = repo.onDay('collections', day).where((c) => c['session'] == session).toList();
    if (rows.isEmpty) return 'Type each farmer\'s litres';
    return '${litres(repo.collected(day, session: session))} from ${rows.length} entries';
  }

  String deliverySummary(String session) {
    final rows = repo.onDay('deliveries', day).where((d) => d['session'] == session).toList();
    if (rows.isEmpty) {
      return session == 'morning' ? 'Usually all to Kahiga' : 'Subukia Centre and Mathare';
    }
    final names = {for (final b in branches) b['id']: b['name']};
    return rows.map((d) => '${litres(d['litres'])} to ${names[d['branch_id']] ?? 'branch'}').join(' · ');
  }

  final reported = branches.where((b) => repo.branchDay(b['id'], day) != null).length;
  final expenses = repo.onDay('expenses', day).where((e) => e['recurring_id'] == null).toList();
  return [
    DayStep('Morning milk', milkSummary('morning'), repo.collected(day, session: 'morning') > 0 ||
        repo.onDay('collections', day).any((c) => c['session'] == 'morning'), '/milk/morning',
        todo: 'Type each farmer\'s litres'),
    DayStep('Morning delivery', deliverySummary('morning'),
        repo.onDay('deliveries', day).any((d) => d['session'] == 'morning'), '/delivery/morning',
        todo: 'Where the morning milk went'),
    DayStep('Evening milk', milkSummary('evening'),
        repo.onDay('collections', day).any((c) => c['session'] == 'evening'), '/milk/evening',
        todo: 'Type each farmer\'s litres'),
    DayStep('Evening delivery', deliverySummary('evening'),
        repo.onDay('deliveries', day).any((d) => d['session'] == 'evening'), '/delivery/evening',
        todo: 'Where the evening milk went'),
    DayStep('End of day at branches', '$reported of ${branches.length} branches done',
        branches.isNotEmpty && reported == branches.length, '/branches',
        todo: 'Leftovers and money from each branch'),
    DayStep('Money out', expenses.isEmpty ? 'Fuel, water, cows... if any today' : '${expenses.length} entered',
        expenses.isNotEmpty, '/money/add', optional: true),
  ];
}

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    final day = ref.watch(selectedDayProvider);
    final name = ref.watch(authProvider).name ?? 'Margaret';
    final steps = buildSteps(repo, day);
    final nextIndex = steps.indexWhere((s) => !s.done && !s.optional);

    final ownIds = {for (final f in repo.farmers(activeOnly: false)) if (f['is_own_supply'] == true) f['id']};
    final dayCollections = repo.onDay('collections', day);
    final own = dayCollections.where((c) => ownIds.contains(c['farmer_id'])).fold(0.0, (s, c) => s + numOf(c['litres']));
    final collected = repo.collected(day);
    final accounted = repo.delivered(day) + repo.homeUse(day);
    final server = ref.watch(todayViewProvider(isoDay(day)));

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => repo.sync(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('${_greeting()}, $name', style: Theme.of(context).textTheme.headlineMedium),
                  ),
                  _SyncButton(repo: repo),
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    iconSize: 28,
                    onSelected: (v) {
                      if (v == 'out') ref.read(authProvider.notifier).signOut();
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'out', child: Text('Sign out'))],
                  ),
                ],
              ),
              const DaySwitcher(),
              const SizedBox(height: 4),
              const SyncBanner(),
              DCard(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    MilkCanGauge(fraction: collected == 0 ? 0 : accounted / collected),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(TextSpan(children: [
                            TextSpan(text: litresNumber(accounted), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                            TextSpan(
                              text: ' of ${litres(collected)}',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.grey),
                            ),
                          ])),
                          const Text('milk accounted for',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.grey)),
                          const SizedBox(height: 4),
                          Text('Farmers ${litres(collected - own)} · Gikunju ${litres(own)}',
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              ...server.when(
                data: (v) => _gaps(context, v),
                loading: () => const [],
                error: (_, _) => const [],
              ),
              const SizedBox(height: 16),
              Text("Today's path", style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              for (var i = 0; i < steps.length; i++)
                _StepTile(step: steps[i], isNext: i == nextIndex, isLast: i == steps.length - 1),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _gaps(BuildContext context, ViewResult<Map<String, dynamic>> v) {
    final gaps = (v.data['gaps'] as List? ?? const []).cast<Map>();
    return [
      if (v.stale) ...[const SizedBox(height: 8), StaleNote(savedAt: v.savedAt)],
      for (final g in gaps) ...[
        const SizedBox(height: 10),
        Notice(
          kind: g['kind'] == 'mala' ? NoticeKind.mala : NoticeKind.gap,
          title: g['message'] as String,
          body: g['kind'] == 'collection'
              ? 'Check the deliveries and home use.'
              : g['kind'] == 'money'
                  ? 'Check the money entered for this branch.'
                  : 'Shown after a mala count.',
          onTap: g['branch_id'] != null ? () => context.push('/branch/${g['branch_id']}') : null,
        ),
      ],
    ];
  }
}

class _SyncButton extends StatelessWidget {
  const _SyncButton({required this.repo});

  final DairyRepository repo;

  @override
  Widget build(BuildContext context) {
    if (repo.syncing) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3)),
      );
    }
    final waiting = repo.pending > 0;
    return IconButton(
      tooltip: waiting ? '${repo.pending} entries waiting to send' : 'Everything is sent',
      iconSize: 28,
      onPressed: repo.sync,
      icon: Icon(
        waiting ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined,
        color: waiting ? AppColors.amber : AppColors.green,
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.step, required this.isNext, required this.isLast});

  final DayStep step;
  final bool isNext;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final circle = step.done
        ? Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 22),
          )
        : Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.card,
              shape: BoxShape.circle,
              border: Border.all(color: isNext ? AppColors.green : AppColors.track, width: isNext ? 4 : 3),
            ),
          );

    final content = isNext
        ? Material(
            color: AppColors.green,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => context.push(step.route),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('NEXT',
                        style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    const SizedBox(height: 4),
                    Text(step.title, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                    Text(step.todo ?? step.summary, style: const TextStyle(color: Colors.white, fontSize: 16)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                      child: const Text('Start',
                          style: TextStyle(color: AppColors.green, fontSize: 18, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
          )
        : InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => context.push(step.route),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(step.title,
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: step.done ? AppColors.ink : AppColors.grey)),
                        Text(step.summary, style: const TextStyle(fontSize: 15, color: AppColors.grey)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.grey),
                ],
              ),
            ),
          );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                circle,
                if (!isLast)
                  Expanded(
                    child: Container(width: 3, color: step.done ? AppColors.green : AppColors.track),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 16), child: content)),
        ],
      ),
    );
  }
}
