import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/app_spacing.dart';
import '../../../core/design_system/app_text_styles.dart';
import '../../../core/providers.dart';
import '../../../core/utils/streak.dart';
import '../../../models/user_profile.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../social/friends/friends_tab.dart' show acceptedFriendsProvider;
import '../models/progress_day.dart';
import '../providers/progress_feed_providers.dart';
import '../widgets/progress_grid.dart';
import 'progress_feed_page.dart';

/// The signed-in user's profile: who they are, then their progress feed.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider).valueOrNull;
    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final scope = ownFeedScope(profile.uid);
    final feed = ref.watch(progressFeedProvider(scope));

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _ProfileHeader(
                  profile: profile,
                  dayCount: feed.valueOrNull?.length,
                  friendCount:
                      ref.watch(acceptedFriendsProvider).valueOrNull?.length,
                ),
              ),
              feed.when(
                loading:
                    () => const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.xxl),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                error:
                    (_, __) => const SliverToBoxAdapter(
                      child: EmptyState(
                        icon: Icons.cloud_off_outlined,
                        title: "Couldn't load your progress",
                        message: 'Check your connection and try again.',
                      ),
                    ),
                data:
                    (days) =>
                        days.isEmpty
                            ? SliverToBoxAdapter(
                              child: EmptyState(
                                icon: Icons.photo_library_outlined,
                                title: 'No progress yet',
                                message:
                                    'Log a workout, or add a photo to a meal '
                                    'or weigh-in. Each day becomes a post here.',
                                actionLabel: 'Log something',
                                onAction: () => context.go('/tracking'),
                              ),
                            )
                            : ProgressGrid(
                              uid: scope.uid,
                              days: days,
                              onOpen:
                                  (i) => openProgressFeed(
                                    context,
                                    scope: scope,
                                    ownerName: profile.displayName,
                                    day: days[i],
                                  ),
                            ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void openProgressFeed(
  BuildContext context, {
  required FeedScope scope,
  required String ownerName,
  required ProgressDay day,
}) {
  Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder:
          (context) => ProgressFeedPage(
            scope: scope,
            ownerName: ownerName,
            initialDay: day.date,
          ),
    ),
  );
}

class _ProfileHeader extends StatelessWidget {
  final UserProfile profile;
  final int? dayCount;
  final int? friendCount;

  const _ProfileHeader({
    required this.profile,
    required this.dayCount,
    required this.friendCount,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final streak = StreakCalculator.currentDisplayStreak(
      storedStreak: profile.streakCount,
      lastLogDate: profile.lastLogDate,
    );
    final shared = friendFeedScope(profile) != null;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: scheme.primaryContainer,
                child: Text(
                  (profile.displayName.isNotEmpty
                          ? profile.displayName[0]
                          : '?')
                      .toUpperCase(),
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                    fontSize: 30,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              _Stat(value: dayCount, label: 'Days'),
              _Stat(value: streak, label: 'Streak'),
              _Stat(value: friendCount, label: 'Friends'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(profile.displayName, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.go('/settings'),
                  child: const Text('Edit profile'),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.go('/settings'),
                  icon: Icon(
                    shared ? Icons.people_outline : Icons.lock_outline,
                    size: 18,
                  ),
                  label: Text(shared ? 'Friends can see' : 'Only you'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  /// Null while loading.
  final int? value;
  final String label;

  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            value?.toString() ?? '–',
            style: AppTextStyles.statMedium(scheme.onSurface),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
