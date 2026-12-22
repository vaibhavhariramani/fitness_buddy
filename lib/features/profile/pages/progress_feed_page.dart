import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/progress_day.dart';
import '../providers/progress_feed_providers.dart';
import '../widgets/progress_post.dart';

/// The scrolling feed, opened at the day that was tapped in the grid.
class ProgressFeedPage extends ConsumerWidget {
  final FeedScope scope;
  final String ownerName;
  final DateTime initialDay;

  const ProgressFeedPage({
    super.key,
    required this.scope,
    required this.ownerName,
    required this.initialDay,
  });

  static const _centerKey = ValueKey('initial-day');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days =
        ref.watch(progressFeedProvider(scope)).valueOrNull ??
        const <ProgressDay>[];
    // Posts vary in height, so there's no offset to jump to for a given day.
    // Growing two lists outward from the tapped day avoids needing one:
    // newer days build upward from it, it and older days build downward.
    final newer = days.where((d) => d.date.isAfter(initialDay)).toList();
    final rest = days.where((d) => !d.date.isAfter(initialDay)).toList();

    Widget post(ProgressDay day) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ProgressPost(
          key: ValueKey(day.date),
          day: day,
          scope: scope,
          ownerName: ownerName,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: CustomScrollView(
        center: _centerKey,
        slivers: [
          SliverList.builder(
            itemCount: newer.length,
            itemBuilder: (context, i) => post(newer[newer.length - 1 - i]),
          ),
          SliverList.builder(
            key: _centerKey,
            itemCount: rest.length,
            itemBuilder: (context, i) => post(rest[i]),
          ),
        ],
      ),
    );
  }
}
