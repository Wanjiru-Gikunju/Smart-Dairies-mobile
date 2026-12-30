import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../providers/providers.dart';

/// A white rounded card, the basic building block of every screen.
class DCard extends StatelessWidget {
  const DCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: color == null ? Border.all(color: AppColors.border) : null,
      ),
      child: child,
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: card),
    );
  }
}

/// Small uppercase heading above a group of cards.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8, left: 4),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: AppColors.grey),
        ),
      );
}

/// A big box for typing litres or shillings, with the unit beside it.
class NumberBox extends StatelessWidget {
  const NumberBox({
    super.key,
    required this.controller,
    required this.unit,
    this.label,
    this.width = 116,
    this.hint = '0',
    this.decimals = true,
    this.tint,
    this.onChanged,
    this.textInputAction = TextInputAction.next,
  });

  final TextEditingController controller;
  final String unit;
  final String? label;
  final double width;
  final String hint;
  final bool decimals;
  final Color? tint;
  final ValueChanged<String>? onChanged;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: width,
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            textInputAction: textInputAction,
            keyboardType: TextInputType.numberWithOptions(decimal: decimals),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(decimals ? r'[0-9.,]' : r'[0-9]'))],
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.ink),
            decoration: InputDecoration(
              hintText: hint,
              fillColor: tint,
              semanticCounterText: label,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 36,
          child: Text(unit, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.grey)),
        ),
      ],
    );
  }
}

/// A card with a name (and a small line under it) on the left and a number
/// box on the right: one farmer, one branch, one kind of money.
class EntryRow extends StatelessWidget {
  const EntryRow({super.key, required this.title, this.subtitle, required this.box, this.titleColor});

  final String title;
  final String? subtitle;
  final Widget box;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    return DCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: titleColor ?? AppColors.ink)),
                if (subtitle != null) Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          box,
        ],
      ),
    );
  }
}

enum NoticeKind { gap, warning, good, mala }

/// A coloured message: red for a gap, amber for a warning, green for all
/// good, blue for mala.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.kind, required this.title, this.body, this.onTap});

  final NoticeKind kind;
  final String title;
  final String? body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (kind) {
      NoticeKind.gap => (AppColors.redTint, AppColors.red, Icons.error_outline_rounded),
      NoticeKind.warning => (AppColors.amberTint, AppColors.amber, Icons.warning_amber_rounded),
      NoticeKind.good => (AppColors.greenTint, AppColors.greenDark, Icons.check_circle_outline_rounded),
      NoticeKind.mala => (AppColors.blueTint, AppColors.blue, Icons.water_drop_outlined),
    };
    return DCard(
      color: bg,
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg)),
                if (body != null) ...[
                  const SizedBox(height: 2),
                  Text(body!, style: const TextStyle(fontSize: 15, color: AppColors.ink)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The big green button pinned to the bottom of entry screens.
class SaveBar extends StatelessWidget {
  const SaveBar({super.key, required this.label, required this.onPressed, this.busy = false});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: const BoxDecoration(
          color: AppColors.milk,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: FilledButton.icon(
          onPressed: busy ? null : onPressed,
          icon: busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
              : const Icon(Icons.check_rounded, size: 28),
          label: Text(label),
        ),
      ),
    );
  }
}

/// "Saved: ..." message after Margaret saves something.
void showSaved(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
}

void showProblem(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: AppColors.red));
}

/// A milk can that fills up as the day's milk is accounted for.
class MilkCanGauge extends StatelessWidget {
  const MilkCanGauge({super.key, required this.fraction, this.size = 72});

  final double fraction;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Milk accounted for: ${(fraction * 100).round()} percent',
      child: CustomPaint(size: Size(size, size * 1.4), painter: _CanPainter(fraction.clamp(0, 1).toDouble())),
    );
  }
}

class _CanPainter extends CustomPainter {
  _CanPainter(this.fraction);

  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = Path()
      ..moveTo(w * 0.28, h * 0.11)
      ..lineTo(w * 0.72, h * 0.11)
      ..lineTo(w * 0.78, h * 0.24)
      ..lineTo(w * 0.78, h * 0.92)
      ..quadraticBezierTo(w * 0.78, h * 0.98, w * 0.70, h * 0.98)
      ..lineTo(w * 0.30, h * 0.98)
      ..quadraticBezierTo(w * 0.22, h * 0.98, w * 0.22, h * 0.92)
      ..lineTo(w * 0.22, h * 0.24)
      ..close();
    canvas.drawPath(body, Paint()..color = AppColors.card);
    canvas.save();
    canvas.clipPath(body);
    final top = h * 0.98 - (h * 0.87) * fraction;
    canvas.drawRect(Rect.fromLTRB(0, top, w, h), Paint()..color = fraction >= 0.999 ? AppColors.green : AppColors.green.withValues(alpha: 0.85));
    canvas.restore();
    final stroke = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(body, stroke);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.36, h * 0.02, w * 0.28, h * 0.09), const Radius.circular(3)),
      stroke,
    );
  }

  @override
  bool shouldRepaint(_CanPainter old) => old.fraction != fraction;
}

/// ‹ Tuesday 6 October › : moves the day Margaret is entering for.
class DaySwitcher extends ConsumerWidget {
  const DaySwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(selectedDayProvider);
    final today = dayOnly(DateTime.now());
    final isToday = day == today;
    return Row(
      children: [
        IconButton(
          tooltip: 'Day before',
          iconSize: 30,
          onPressed: () => ref.read(selectedDayProvider.notifier).state = day.subtract(const Duration(days: 1)),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Column(
            children: [
              // Tap the date to jump straight to any day on a calendar.
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: day,
                    firstDate: DateTime(2026, 1, 1),
                    lastDate: today,
                    helpText: 'Go to a day',
                  );
                  if (picked != null) ref.read(selectedDayProvider.notifier).state = dayOnly(picked);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.calendar_month_rounded, size: 20, color: AppColors.green),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(longDay(day),
                            textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
              ),
              if (!isToday)
                TextButton(
                  onPressed: () => ref.read(selectedDayProvider.notifier).state = today,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 32), padding: EdgeInsets.zero),
                  child: const Text('Back to today'),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Next day',
          iconSize: 30,
          onPressed: isToday ? null : () => ref.read(selectedDayProvider.notifier).state = day.add(const Duration(days: 1)),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

/// Shows when the phone is offline, entries are waiting, or the server
/// refused something.
class SyncBanner extends ConsumerWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repositoryProvider);
    if (repo.problems.isNotEmpty) {
      final p = repo.problems.first;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Notice(
          kind: NoticeKind.gap,
          title: 'An entry was not saved',
          body: '${p.message} Tap to close.',
          onTap: repo.clearProblems,
        ),
      );
    }
    if (repo.offline && repo.pending > 0) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Notice(
          kind: NoticeKind.warning,
          title: 'No internet',
          body: '${repo.pending} entries are saved on the phone and will be sent later.',
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Spinner or error for a calculated screen.
class ViewStatus extends StatelessWidget {
  const ViewStatus({super.key, this.error, this.onRetry});

  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (error == null) {
      return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Notice(
        kind: NoticeKind.warning,
        title: 'Could not load this',
        body: 'Check the internet and tap to try again.',
        onTap: onRetry,
      ),
    );
  }
}

/// "Last saved copy from 9:40" under a screen shown offline.
class StaleNote extends StatelessWidget {
  const StaleNote({super.key, this.savedAt});

  final DateTime? savedAt;

  @override
  Widget build(BuildContext context) {
    final when = savedAt == null ? '' : ' from ${TimeOfDay.fromDateTime(savedAt!).format(context)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('No internet: showing the last saved copy$when.', style: Theme.of(context).textTheme.bodySmall),
    );
  }
}
