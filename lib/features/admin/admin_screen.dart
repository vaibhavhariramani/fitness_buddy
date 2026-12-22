import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design_system/app_spacing.dart';
import '../../core/design_system/app_text_styles.dart';
import '../../core/providers.dart';
import '../../models/admin_overview.dart';
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/empty_state.dart';

final adminOverviewProvider = FutureProvider.autoDispose<AdminOverview>(
  (ref) => ref.watch(adminRepoProvider).fetchOverview(),
);

class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    if (isAdmin.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (isAdmin.valueOrNull != true) return const _NotAdmin();

    final overview = ref.watch(adminOverviewProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(adminOverviewProvider),
          ),
        ],
      ),
      body: overview.when(
        skipLoadingOnRefresh: false,
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (error, _) => EmptyState(
              icon: Icons.cloud_off_outlined,
              title: "Couldn't load users",
              message:
                  error is FirebaseFunctionsException &&
                          error.code == 'not-found'
                      ? 'The adminOverview Cloud Function is not deployed yet.'
                      : '$error',
              actionLabel: 'Try again',
              onAction: () => ref.invalidate(adminOverviewProvider),
            ),
        data: (data) => AdminUserList(overview: data),
      ),
    );
  }
}

/// Shows the signed-in account's own id, because that id is what the project
/// owner has to add to `admins` in the Firebase console to get access.
class _NotAdmin extends ConsumerWidget {
  const _NotAdmin();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authStateProvider).valueOrNull?.uid ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Admin')),
      body: EmptyState(
        icon: Icons.lock_outline,
        title: 'Admins only',
        message: "This account doesn't have admin access.\nYour user ID: $uid",
        actionLabel: 'Copy user ID',
        onAction: () {
          Clipboard.setData(ClipboardData(text: uid));
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Copied')));
        },
      ),
    );
  }
}

class AdminUserList extends StatefulWidget {
  final AdminOverview overview;

  const AdminUserList({required this.overview, super.key});

  @override
  State<AdminUserList> createState() => _AdminUserListState();
}

class _AdminUserListState extends State<AdminUserList> {
  var _filter = AdminUserFilter.all;
  var _search = '';

  @override
  Widget build(BuildContext context) {
    final all = widget.overview.users;
    final byUid = {for (final user in all) user.uid: user};
    final visible = filterAdminUsers(all, filter: _filter, search: _search);
    final weekAgo = DateTime.now().subtract(const Duration(days: 7));

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(AppSpacing.md),
          sliver: SliverList.list(
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  _Stat('Signed up', all.length),
                  _Stat(
                    'Active this week',
                    all.where((u) => u.activeSince(weekAgo)).length,
                  ),
                  _Stat(
                    'New this week',
                    all
                        .where((u) => u.signedUpAt?.isAfter(weekAgo) ?? false)
                        .length,
                  ),
                  _Stat('Friend connections', widget.overview.connectionCount),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search name or email',
                ),
                onChanged: (value) => setState(() => _search = value),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final filter in AdminUserFilter.values)
                    ChoiceChip(
                      label: Text(filter.label),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (visible.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: Icons.person_search_outlined,
              title: 'No matching users',
              message: 'Try another search or filter.',
            ),
          )
        else
          SliverList.builder(
            itemCount: visible.length,
            itemBuilder:
                (context, i) => _UserTile(
                  key: ValueKey(visible[i].uid),
                  user: visible[i],
                  friends: [
                    for (final uid in visible[i].friendUids)
                      byUid[uid]?.label ?? uid,
                  ],
                ),
          ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;

  const _Stat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 160,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$value', style: AppTextStyles.statMedium(scheme.onSurface)),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  final AdminUser user;
  final List<String> friends;

  const _UserTile({required this.user, required this.friends, super.key});

  static String _date(DateTime? date) =>
      date == null ? 'Never' : DateFormat.yMMMd().add_jm().format(date);

  static String _provider(String id) => switch (id) {
    'google.com' => 'Google',
    'apple.com' => 'Apple',
    'password' => 'Email',
    _ => id,
  };

  @override
  Widget build(BuildContext context) {
    final count = friends.length;
    return ExpansionTile(
      leading: CircleAvatar(
        child: Text(user.label.characters.first.toUpperCase()),
      ),
      title: Text(user.label, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (user.name.isNotEmpty && user.email.isNotEmpty) user.email,
          'Last seen ${_date(user.lastSeenAt)}',
          if (!user.onboarded) 'Not onboarded',
          if (user.disabled) 'Disabled',
        ].join('\n'),
      ),
      trailing: Text('$count ${count == 1 ? 'friend' : 'friends'}'),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      expandedAlignment: Alignment.centerLeft,
      childrenPadding: const EdgeInsets.fromLTRB(
        68,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      children: [
        Text('Signed up: ${_date(user.signedUpAt)}'),
        Text('Signs in with: ${user.providers.map(_provider).join(', ')}'),
        Text('Last logged a day: ${_date(user.lastLogAt)}'),
        Text('Friends: ${friends.isEmpty ? 'None yet' : friends.join(', ')}'),
        if (user.pendingCount > 0)
          Text('Pending friend requests: ${user.pendingCount}'),
        SelectableText('User ID: ${user.uid}'),
      ],
    );
  }
}
