import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_spacing.dart';
import '../../../core/utils/date_utils.dart';
import '../../../models/meal_entry.dart';
import '../models/progress_day.dart';
import '../providers/progress_feed_providers.dart';
import 'photo_stats.dart';
import 'progress_grid.dart';
import 'workout_infographic.dart';

/// One day of the feed: a swipeable carousel, then what was trained,
/// eaten and weighed that day.
class ProgressPost extends StatelessWidget {
  final ProgressDay day;
  final FeedScope scope;
  final String ownerName;

  const ProgressPost({
    super.key,
    required this.day,
    required this.scope,
    required this.ownerName,
  });

  String get _dateLabel {
    final today = dateOnly(DateTime.now());
    if (day.date == today) return 'Today';
    if (day.date == DateTime(today.year, today.month, today.day - 1)) {
      return 'Yesterday';
    }
    return DateFormat.yMMMEd().format(day.date);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(
                    (ownerName.isNotEmpty ? ownerName[0] : '?').toUpperCase(),
                    style: TextStyle(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    ownerName,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  _dateLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          _Carousel(uid: scope.uid, slides: day.slides),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              0,
            ),
            child: _DayCaption(scope: scope, day: day.date),
          ),
        ],
      ),
    );
  }
}

class _Carousel extends StatefulWidget {
  final String uid;
  final List<ProgressSlide> slides;

  const _Carousel({required this.uid, required this.slides});

  @override
  State<_Carousel> createState() => _CarouselState();
}

class _CarouselState extends State<_Carousel> {
  final _controller = PageController();
  int _index = 0;

  @override
  void didUpdateWidget(_Carousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A log can be deleted while this post is on screen.
    if (_index >= widget.slides.length) _index = widget.slides.length - 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPageChanged(int i) {
    setState(() => _index = i);
    // Someone swiping will most likely swipe again.
    if (i + 1 >= widget.slides.length) return;
    final next = widget.slides[i + 1].photoUrl;
    if (next == null) return;
    precacheImage(
      ProgressPhotoImage.fullImage(next),
      context,
      onError: (_, _) {},
    );
  }

  void _step(int delta) => _controller.animateToPage(
    _index + delta,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final slides = widget.slides;
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    return Column(
      children: [
        AspectRatio(
          aspectRatio: 4 / 5,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Flutter ignores mouse drags on scrollables by default, which
              // would leave the web app's carousel unswipeable.
              ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  scrollbars: false,
                  dragDevices: PointerDeviceKind.values.toSet(),
                ),
                child: PageView.builder(
                  controller: _controller,
                  itemCount: slides.length,
                  onPageChanged: _onPageChanged,
                  itemBuilder:
                      (context, i) => _Slide(uid: widget.uid, slide: slides[i]),
                ),
              ),
              if (slides.length > 1)
                Positioned(
                  top: AppSpacing.sm,
                  right: AppSpacing.sm,
                  child: _Pill(child: Text('${_index + 1}/${slides.length}')),
                ),
              if (isWide && _index > 0)
                Align(
                  alignment: Alignment.centerLeft,
                  child: _ArrowButton(
                    icon: Icons.chevron_left,
                    tooltip: 'Previous',
                    onPressed: () => _step(-1),
                  ),
                ),
              if (isWide && _index < slides.length - 1)
                Align(
                  alignment: Alignment.centerRight,
                  child: _ArrowButton(
                    icon: Icons.chevron_right,
                    tooltip: 'Next',
                    onPressed: () => _step(1),
                  ),
                ),
            ],
          ),
        ),
        if (slides.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (var i = 0; i < slides.length; i++)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          i == _index ? scheme.primary : scheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Slide extends StatelessWidget {
  final String uid;
  final ProgressSlide slide;

  const _Slide({required this.uid, required this.slide});

  @override
  Widget build(BuildContext context) {
    final photoUrl = slide.photoUrl;
    if (photoUrl == null) return WorkoutInfographic(workout: slide.workout!);
    return Semantics(
      image: true,
      label: slide.label,
      excludeSemantics: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ProgressPhotoImage(uid: uid, slide: slide),
          Positioned(
            top: AppSpacing.sm,
            left: AppSpacing.sm,
            child: switch (slide) {
              ProgressSlide(:final meal?) => MealPhotoStats(meal: meal),
              ProgressSlide(:final workout?) => WorkoutPhotoStats(
                workout: workout,
              ),
              _ => const SizedBox.shrink(),
            },
          ),
          Positioned(
            left: AppSpacing.sm,
            right: AppSpacing.sm,
            bottom: AppSpacing.sm,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: _Pill(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      switch (slide.kind) {
                        ProgressSlideKind.weight =>
                          Icons.monitor_weight_outlined,
                        ProgressSlideKind.workout => Icons.fitness_center,
                        ProgressSlideKind.meal => Icons.restaurant,
                      },
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        slide.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final Widget child;

  const _Pill({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        child: child,
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _ArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: IconButton(
        icon: Icon(icon),
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black.withValues(alpha: 0.5),
          foregroundColor: Colors.white,
        ),
      ),
    );
  }
}

/// The text under a post. Covers everything logged that day, including
/// entries that had no photo.
class _DayCaption extends ConsumerWidget {
  final FeedScope scope;
  final DateTime day;

  const _DayCaption({required this.scope, required this.day});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(dayLogProvider((scope: scope, day: day)));
    return log.when(
      loading: () => const SizedBox(height: 40),
      error:
          (_, __) => Text(
            "Couldn't load this day's details.",
            style: Theme.of(context).textTheme.bodySmall,
          ),
      data: (log) => _CaptionBody(log: log),
    );
  }
}

class _CaptionBody extends StatelessWidget {
  final DayLog log;

  const _CaptionBody({required this.log});

  @override
  Widget build(BuildContext context) {
    final exercises = [for (final w in log.workouts) ...w.exercises];
    final prCount = exercises.where((e) => e.isPr).length;
    final setCount = exercises.fold<int>(0, (n, e) => n + e.sets.length);
    final calories = log.meals.fold<double>(0, (n, m) => n + m.calories);
    final protein = log.meals.fold<double>(0, (n, m) => n + m.proteinG);
    final number = NumberFormat.decimalPattern();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (log.weights.isNotEmpty)
          _CaptionSection(
            icon: Icons.monitor_weight_outlined,
            color: AppColors.recovery,
            title: 'Weighed',
            summary: '${log.weights.last.weightKg.toStringAsFixed(1)} kg',
          ),
        if (exercises.isNotEmpty)
          _CaptionSection(
            icon: Icons.fitness_center,
            color: AppColors.workout,
            title: 'Trained',
            summary:
                '$setCount set${setCount == 1 ? '' : 's'}'
                '${prCount > 0 ? ' · $prCount PR${prCount == 1 ? '' : 's'}' : ''}',
            lines: [
              for (final e in exercises)
                // setSummary averages over the sets, so it can't take none.
                e.sets.isEmpty ? e.name : '${e.name}: ${e.setSummary}',
            ],
          ),
        if (log.meals.isNotEmpty)
          _CaptionSection(
            icon: Icons.restaurant,
            color: AppColors.nutrition,
            title: 'Ate',
            summary:
                '${number.format(calories.round())} kcal'
                ' · ${number.format(protein.round())} g protein',
            lines: [
              for (final type in MealType.values)
                if (log.meals.any((m) => m.mealType == type))
                  '${type.label}: ${log.meals.where((m) => m.mealType == type).map((m) => m.foodName ?? '${m.calories.round()} kcal').join(', ')}',
            ],
          ),
      ],
    );
  }
}

class _CaptionSection extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String summary;
  final List<String> lines;

  const _CaptionSection({
    required this.icon,
    required this.color,
    required this.title,
    required this.summary,
    this.lines = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$title  ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: summary),
                    ],
                  ),
                  style: theme.textTheme.bodyMedium,
                ),
                for (final line in lines)
                  Text(
                    line,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
