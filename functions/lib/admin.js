const PROFILE_FIELDS = [
  "displayName", "email", "lastLogDate",
];

/**
 * @param {unknown} value Firestore Timestamp, date string, or nothing.
 * @return {?number} Epoch milliseconds, or null.
 */
function toMillis(value) {
  if (!value) return null;
  if (typeof value.toMillis === "function") return value.toMillis();
  const ms = Date.parse(value);
  return Number.isNaN(ms) ? null : ms;
}

/**
 * Joins Auth accounts, profiles and friendships into the admin page's
 * payload. Pure, so it can be tested without Firebase. Deliberately copies a
 * fixed set of account and activity fields: weight, meals and the rest of a
 * profile never leave the server.
 *
 * @param {Array<object>} authUsers Firebase Auth UserRecords.
 * @param {Map<string, object>} profiles users/{uid} data, keyed by uid.
 * @param {Array<object>} friendships friendships/{id} data.
 * @return {{users: Array<object>, connectionCount: number}} Newest sign-up
 *   first.
 */
function buildAdminOverview(authUsers, profiles, friendships) {
  const friendsByUid = new Map();
  const pendingByUid = new Map();
  const push = (map, key, value) => {
    if (!map.has(key)) map.set(key, []);
    map.get(key).push(value);
  };
  const known = new Set(authUsers.map((u) => u.uid));
  let connectionCount = 0;
  for (const {uids, status} of friendships) {
    if (!Array.isArray(uids) || uids.length !== 2) continue;
    const [a, b] = uids;
    if (!known.has(a) || !known.has(b)) continue;
    if (status === "accepted") {
      connectionCount++;
      push(friendsByUid, a, b);
      push(friendsByUid, b, a);
    } else if (status === "pending") {
      push(pendingByUid, a, b);
      push(pendingByUid, b, a);
    }
  }

  const users = authUsers.map((user) => {
    const profile = profiles.get(user.uid);
    const metadata = user.metadata || {};
    const lastSeen = Math.max(
        toMillis(metadata.lastRefreshTime) || 0,
        toMillis(metadata.lastSignInTime) || 0,
    );
    return {
      uid: user.uid,
      name: (profile && profile.displayName) || user.displayName || "",
      email: user.email || (profile && profile.email) || "",
      providers: (user.providerData || []).map((p) => p.providerId),
      disabled: Boolean(user.disabled),
      onboarded: Boolean(profile),
      signedUpAt: toMillis(metadata.creationTime),
      lastSeenAt: lastSeen || null,
      lastLogAt: profile ? toMillis(profile.lastLogDate) : null,
      friendUids: friendsByUid.get(user.uid) || [],
      pendingCount: (pendingByUid.get(user.uid) || []).length,
    };
  });
  users.sort((a, b) => (b.signedUpAt || 0) - (a.signedUpAt || 0));
  return {users, connectionCount};
}

/**
 * @param {import("firebase-admin/firestore").Firestore} db
 * @param {import("firebase-admin/auth").Auth} auth
 * @return {Promise<object>} See buildAdminOverview.
 */
async function loadAdminOverview(db, auth) {
  const listAuthUsers = async () => {
    const all = [];
    let pageToken;
    do {
      const page = await auth.listUsers(1000, pageToken);
      all.push(...page.users);
      pageToken = page.pageToken;
    } while (pageToken);
    return all;
  };
  const [authUsers, profileSnap, friendshipSnap] = await Promise.all([
    listAuthUsers(),
    db.collection("users").select(...PROFILE_FIELDS).get(),
    db.collection("friendships").select("uids", "status").get(),
  ]);
  return buildAdminOverview(
      authUsers,
      new Map(profileSnap.docs.map((d) => [d.id, d.data()])),
      friendshipSnap.docs.map((d) => d.data()),
  );
}

module.exports = {buildAdminOverview, loadAdminOverview};
