const test = require("node:test");
const assert = require("node:assert/strict");
const {buildAdminOverview} = require("../lib/admin");

const authUser = (uid, created, extra = {}) => ({
  uid,
  email: `${uid}@example.com`,
  metadata: {creationTime: created, lastSignInTime: created},
  providerData: [{providerId: "password"}],
  ...extra,
});

test("joins accounts, profiles and friendships, newest sign-up first", () => {
  const result = buildAdminOverview(
      [
        authUser("ann", "2026-01-01T00:00:00Z"),
        authUser("bob", "2026-02-01T00:00:00Z"),
        authUser("cat", "2026-03-01T00:00:00Z"),
      ],
      new Map([["ann", {displayName: "Ann"}], ["bob", {displayName: "Bob"}]]),
      [
        {uids: ["ann", "bob"], status: "accepted"},
        {uids: ["bob", "cat"], status: "pending"},
      ],
  );
  assert.deepEqual(result.users.map((u) => u.uid), ["cat", "bob", "ann"]);
  const [cat, bob, ann] = result.users;
  assert.equal(result.connectionCount, 1);
  assert.deepEqual(ann.friendUids, ["bob"]);
  assert.deepEqual(bob.friendUids, ["ann"]);
  assert.equal(bob.pendingCount, 1);
  assert.equal(cat.onboarded, false);
  assert.equal(ann.name, "Ann");
});

test("last seen uses the most recent of sign-in and token refresh", () => {
  const {users} = buildAdminOverview(
      [authUser("ann", "2026-01-01T00:00:00Z", {metadata: {
        creationTime: "2026-01-01T00:00:00Z",
        lastSignInTime: "2026-01-02T00:00:00Z",
        lastRefreshTime: "2026-01-09T00:00:00Z",
      }})],
      new Map(), [],
  );
  assert.equal(users[0].lastSeenAt, Date.parse("2026-01-09T00:00:00Z"));
});

test("never passes health data through", () => {
  const {users} = buildAdminOverview(
      [authUser("ann", "2026-01-01T00:00:00Z")],
      new Map([["ann", {displayName: "Ann", currentWeightKg: 70, bmi: 22}]]),
      [],
  );
  assert.equal("currentWeightKg" in users[0], false);
  assert.equal("bmi" in users[0], false);
});

test("skips friendships with deleted accounts or malformed data", () => {
  const result = buildAdminOverview(
      [authUser("ann", "2026-01-01T00:00:00Z")],
      new Map(),
      [{uids: ["ann", "gone"], status: "accepted"}, {status: "accepted"}],
  );
  assert.equal(result.connectionCount, 0);
  assert.deepEqual(result.users[0].friendUids, []);
});
