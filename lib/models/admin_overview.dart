/// One account as shown on the admin page. Account and activity fields only —
/// the `adminOverview` Cloud Function never sends health data.
class AdminUser {
  final String uid;
  final String name;
  final String email;
  final List<String> providers;
  final bool disabled;

  /// False for accounts that signed up but never finished onboarding (or that
  /// belong to another app sharing the same Firebase project).
  final bool onboarded;
  final DateTime? signedUpAt;
  final DateTime? lastSeenAt;
  final DateTime? lastLogAt;
  final List<String> friendUids;
  final int pendingCount;

  const AdminUser({
    required this.uid,
    required this.name,
    required this.email,
    this.providers = const [],
    this.disabled = false,
    this.onboarded = true,
    this.signedUpAt,
    this.lastSeenAt,
    this.lastLogAt,
    this.friendUids = const [],
    this.pendingCount = 0,
  });

  String get label => name.isNotEmpty ? name : (email.isEmpty ? uid : email);

  bool activeSince(DateTime cutoff) =>
      (lastSeenAt?.isAfter(cutoff) ?? false) ||
      (lastLogAt?.isAfter(cutoff) ?? false);

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    DateTime? date(String key) {
      final ms = json[key] as num?;
      return ms == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(ms.toInt());
    }

    return AdminUser(
      uid: json['uid'] as String,
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      providers: List<String>.from(json['providers'] as List? ?? const []),
      disabled: json['disabled'] as bool? ?? false,
      onboarded: json['onboarded'] as bool? ?? false,
      signedUpAt: date('signedUpAt'),
      lastSeenAt: date('lastSeenAt'),
      lastLogAt: date('lastLogAt'),
      friendUids: List<String>.from(json['friendUids'] as List? ?? const []),
      pendingCount: (json['pendingCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminOverview {
  final List<AdminUser> users;
  final int connectionCount;

  const AdminOverview({required this.users, required this.connectionCount});

  factory AdminOverview.fromJson(Map<String, dynamic> json) => AdminOverview(
    users: [
      for (final user in json['users'] as List? ?? const [])
        AdminUser.fromJson(Map<String, dynamic>.from(user as Map)),
    ],
    connectionCount: (json['connectionCount'] as num?)?.toInt() ?? 0,
  );
}

enum AdminUserFilter {
  all('All'),
  active('Active this week'),
  connected('Has friends'),
  notOnboarded('Not onboarded');

  final String label;
  const AdminUserFilter(this.label);
}

/// Applies the admin page's search box (name or email) and filter chip.
List<AdminUser> filterAdminUsers(
  List<AdminUser> users, {
  required AdminUserFilter filter,
  String search = '',
  DateTime? now,
}) {
  final weekAgo = (now ?? DateTime.now()).subtract(const Duration(days: 7));
  final needle = search.trim().toLowerCase();
  return users.where((user) {
    final matchesFilter = switch (filter) {
      AdminUserFilter.all => true,
      AdminUserFilter.active => user.activeSince(weekAgo),
      AdminUserFilter.connected => user.friendUids.isNotEmpty,
      AdminUserFilter.notOnboarded => !user.onboarded,
    };
    return matchesFilter &&
        (needle.isEmpty ||
            user.name.toLowerCase().contains(needle) ||
            user.email.toLowerCase().contains(needle));
  }).toList();
}
