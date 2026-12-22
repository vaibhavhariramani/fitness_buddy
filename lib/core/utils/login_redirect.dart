/// Where to send someone who opened [target] while signed out: the login
/// page, remembering the address so `/admin` or a bookmarked page still opens
/// after signing in.
String loginLocationFor(Uri target) =>
    target.path == '/' || target.path == '/dashboard'
        ? '/login'
        : Uri(path: '/login', queryParameters: {'from': '$target'}).toString();

/// Where to go once signed in. Only in-app paths are honoured, so a crafted
/// `?from=` link can't send someone elsewhere.
String afterLoginLocation(Uri loginUri) {
  final from = loginUri.queryParameters['from'];
  if (from == null || !from.startsWith('/') || from.startsWith('//')) {
    return '/dashboard';
  }
  return from;
}
