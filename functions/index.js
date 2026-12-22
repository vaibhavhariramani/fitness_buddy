const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue, Timestamp} = require("firebase-admin/firestore");
const {getMessaging} = require("firebase-admin/messaging");
const {getAuth} = require("firebase-admin/auth");
const {getStorage} = require("firebase-admin/storage");
const {onDocumentCreated} = require("firebase-functions/v2/firestore");
const {onSchedule} = require("firebase-functions/v2/scheduler");
const {onCall, onRequest, HttpsError} = require("firebase-functions/v2/https");
const {logger} = require("firebase-functions");
const fs = require("fs");
const path = require("path");
const {generateKeyPair, verifyApiKey} = require("./lib/apiKeyAuth");
const {logMealEntry, logActivityEntry} = require("./lib/actions");
const {buildMcpApp} = require("./lib/mcpServer");
const {loadAdminOverview} = require("./lib/admin");

const OPENAPI_SPEC = fs.readFileSync(
    path.join(__dirname, "openapi.yaml"), "utf8",
);

initializeApp();
const db = getFirestore();
const messaging = getMessaging();

/**
 * Loads the acting user's profile, finds their accepted friends who are
 * allowed (per privacy settings) to see this activity type, writes a
 * notification doc for each, and pushes to their registered devices.
 *
 * @param {string} actorUid Uid of the user whose activity fired the trigger.
 * @param {"shareWeight"|"shareMeals"|"shareWorkouts"} privacyField Which
 *   privacy flag on the actor's profile gates this activity type.
 * @param {(actorName: string) => string} messageFor Builds the notification
 *   body from the actor's display name.
 */
async function notifyFriendsOfActivity(actorUid, privacyField, messageFor) {
  const actorSnap = await db.collection("users").doc(actorUid).get();
  if (!actorSnap.exists) return;
  const actor = actorSnap.data();

  // Matches firestore.rules' isAcceptedFriend() gate for the same
  // subcollection — a friend only gets notified about what they're also
  // allowed to read.
  if (actor.privacy && actor.privacy[privacyField] === false) return;

  const actorName = actor.displayName || "A friend";
  const message = messageFor(actorName);
  const route = "/social";

  const friendships = await db
      .collection("friendships")
      .where("uids", "array-contains", actorUid)
      .where("status", "==", "accepted")
      .get();
  if (friendships.empty) {
    logger.info(`notifyFriendsOfActivity: ${actorUid} has no accepted friends, skipping`);
    return;
  }

  const friendUids = friendships.docs.map(
      (doc) => doc.data().uids.find((uid) => uid !== actorUid),
  ).filter(Boolean);

  const batch = db.batch();
  for (const friendUid of friendUids) {
    const notifRef = db
        .collection("users")
        .doc(friendUid)
        .collection("notifications")
        .doc();
    batch.set(notifRef, {
      type: "friend_activity",
      actorUid,
      actorName,
      actorPhotoUrl: actor.photoUrl || null,
      message,
      route,
      read: false,
      createdAt: FieldValue.serverTimestamp(),
    });
  }
  await batch.commit();

  const tokenSnaps = await Promise.all(
      friendUids.map((friendUid) =>
        db
            .collection("users")
            .doc(friendUid)
            .collection("fcmTokens")
            .get(),
      ),
  );
  const tokens = tokenSnaps.flatMap((snap) => snap.docs.map((d) => d.id));
  logger.info(
      `notifyFriendsOfActivity: ${actorUid} -> ${friendUids.length} friend(s), ${tokens.length} device token(s): "${message}"`,
  );
  if (tokens.length === 0) return;

  const response = await messaging.sendEachForMulticast({
    tokens,
    notification: {title: "Fitness Buddy", body: message},
    data: {route},
  });
  logger.info(
      `notifyFriendsOfActivity: sent ${response.successCount}/${tokens.length} pushes successfully`,
  );

  // Prune tokens the device has since invalidated (uninstalled app, etc.)
  // so the collection doesn't grow stale forever.
  const staleTokens = [];
  response.responses.forEach((result, i) => {
    const code = result.error && result.error.code;
    if (
      code === "messaging/registration-token-not-registered" ||
      code === "messaging/invalid-registration-token"
    ) {
      staleTokens.push(tokens[i]);
    }
  });
  if (staleTokens.length > 0) {
    await Promise.all(
        friendUids.map(async (friendUid) => {
          const col = db
              .collection("users")
              .doc(friendUid)
              .collection("fcmTokens");
          await Promise.all(
              staleTokens.map((token) =>
                col
                    .doc(token)
                    .delete()
                    .catch(() => {}),
              ),
          );
        }),
    );
  }
}

exports.onWeightLogged = onDocumentCreated(
    "users/{uid}/weightLogs/{logId}",
    async (event) => {
      const {uid} = event.params;
      try {
        await notifyFriendsOfActivity(
            uid,
            "shareWeight",
            (name) => `${name} logged a new weight check-in 📉`,
        );
      } catch (err) {
        logger.error("onWeightLogged notify failed", err);
      }
    },
);

exports.onMealLogged = onDocumentCreated(
    "users/{uid}/meals/{mealId}",
    async (event) => {
      const {uid} = event.params;
      try {
        await notifyFriendsOfActivity(
            uid,
            "shareMeals",
            (name) => `${name} logged a meal 🍽️`,
        );
      } catch (err) {
        logger.error("onMealLogged notify failed", err);
      }
    },
);

exports.onWorkoutLogged = onDocumentCreated(
    "users/{uid}/workouts/{workoutId}",
    async (event) => {
      const {uid} = event.params;
      try {
        await notifyFriendsOfActivity(
            uid,
            "shareWorkouts",
            (name) => `${name} just logged a workout 💪`,
        );
      } catch (err) {
        logger.error("onWorkoutLogged notify failed", err);
      }
    },
);

/**
 * Local hour (0-23) in `timeZone` at instant `date`, or null if `timeZone`
 * isn't a valid IANA name.
 *
 * @param {Date} date Instant to evaluate.
 * @param {string} timeZone IANA timezone name, e.g. "Asia/Kolkata".
 * @return {?number} Local hour, or null on an invalid timezone.
 */
function getLocalHour(date, timeZone) {
  try {
    const dtf = new Intl.DateTimeFormat("en-US", {
      timeZone,
      hour: "2-digit",
      hourCycle: "h23",
    });
    return parseInt(dtf.format(date), 10);
  } catch (err) {
    return null;
  }
}

/**
 * Offset of `timeZone` from UTC, in minutes, at instant `date` — computed by
 * formatting `date` in that zone and comparing to its UTC representation, so
 * DST is handled correctly for whichever moment `date` falls on.
 *
 * @param {Date} date Instant to evaluate the offset at.
 * @param {string} timeZone IANA timezone name.
 * @return {number} Offset in minutes (positive = ahead of UTC).
 */
function getTimezoneOffsetMinutes(date, timeZone) {
  const dtf = new Intl.DateTimeFormat("en-US", {
    timeZone,
    hourCycle: "h23",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
  });
  const parts = {};
  for (const p of dtf.formatToParts(date)) parts[p.type] = p.value;
  const asUtc = Date.UTC(
      Number(parts.year), Number(parts.month) - 1, Number(parts.day),
      Number(parts.hour), Number(parts.minute), Number(parts.second),
  );
  return (asUtc - date.getTime()) / 60000;
}

/**
 * The UTC instants bounding "today" as of `date`, in `timeZone`'s wall-clock
 * calendar — used to query a user's local day of weightLogs/meals without
 * pulling in a date-math dependency.
 *
 * @param {Date} date Instant to evaluate "today" relative to.
 * @param {string} timeZone IANA timezone name.
 * @return {{startUtc: Date, endUtc: Date, dateKey: string}} Local-day bounds
 *   and a "YYYY-MM-DD" key for that local day.
 */
function localDayBoundsUtc(date, timeZone) {
  const offsetMin = getTimezoneOffsetMinutes(date, timeZone);
  const localNow = new Date(date.getTime() + offsetMin * 60000);
  const y = localNow.getUTCFullYear();
  const m = localNow.getUTCMonth();
  const d = localNow.getUTCDate();
  const localMidnightWall = Date.UTC(y, m, d, 0, 0, 0);
  const startUtc = new Date(localMidnightWall - offsetMin * 60000);
  const endUtc = new Date(startUtc.getTime() + 24 * 60 * 60 * 1000);
  const dateKey =
    `${y}-${String(m + 1).padStart(2, "0")}-${String(d).padStart(2, "0")}`;
  return {startUtc, endUtc, dateKey};
}

/**
 * Physically deletes every expired story doc across all users — the client
 * already hides them via `expiresAt` filters, this just reclaims storage.
 *
 * @param {Date} now Current instant.
 * @return {Promise<number>} Count of deleted docs.
 */
async function deleteExpiredStories(now) {
  const expired = await db.collectionGroup("stories")
      .where("expiresAt", "<=", Timestamp.fromDate(now))
      .get();
  if (expired.empty) return 0;

  for (let i = 0; i < expired.docs.length; i += 500) {
    const batch = db.batch();
    for (const doc of expired.docs.slice(i, i + 500)) batch.delete(doc.ref);
    await batch.commit();
  }
  return expired.docs.length;
}

/**
 * For every user whose local clock just hit 23:00 (hourly granularity, so
 * "just hit" means "currently reads 23:xx"), posts a dailySummary story
 * covering their local day — but only if they logged a weight and/or a meal
 * that day, and only once per local day (idempotent on `summaryDateKey`).
 *
 * @param {Date} now Current instant.
 * @return {Promise<number>} Count of summaries posted this run.
 */
async function postDailySummaries(now) {
  const usersSnap = await db.collection("users").get();
  let posted = 0;

  for (const userDoc of usersSnap.docs) {
    const user = userDoc.data();
    const tz = user.timezone;
    if (!tz) continue;
    if (getLocalHour(now, tz) !== 23) continue;

    const uid = userDoc.id;
    const {startUtc, endUtc, dateKey} = localDayBoundsUtc(now, tz);
    const storiesCol = db.collection("users").doc(uid).collection("stories");

    const alreadyPosted = await storiesCol
        .where("type", "==", "dailySummary")
        .where("summaryDateKey", "==", dateKey)
        .limit(1)
        .get();
    if (!alreadyPosted.empty) continue;

    const [weightSnap, mealsSnap] = await Promise.all([
      db.collection("users").doc(uid).collection("weightLogs")
          .where("date", ">=", Timestamp.fromDate(startUtc))
          .where("date", "<", Timestamp.fromDate(endUtc))
          .orderBy("date", "desc")
          .limit(1)
          .get(),
      db.collection("users").doc(uid).collection("meals")
          .where("date", ">=", Timestamp.fromDate(startUtc))
          .where("date", "<", Timestamp.fromDate(endUtc))
          .get(),
    ]);

    // Nothing logged that day — skip entirely, per spec.
    if (weightSnap.empty && mealsSnap.empty) continue;

    let caloriesTotal = 0;
    for (const doc of mealsSnap.docs) caloriesTotal += doc.data().calories || 0;

    const expiresAt = new Date(now.getTime() + 24 * 60 * 60 * 1000);
    await storiesCol.add({
      type: "dailySummary",
      photoUrl: null,
      createdAt: Timestamp.fromDate(now),
      expiresAt: Timestamp.fromDate(expiresAt),
      weightKg: null,
      mealName: null,
      mealTypeLabel: null,
      calories: null,
      proteinG: null,
      carbG: null,
      fatG: null,
      displayName: user.displayName || null,
      streakCount: user.streakCount || 0,
      summaryWeightKg:
        weightSnap.empty ? null : weightSnap.docs[0].data().weightKg,
      summaryMealsCount: mealsSnap.size,
      summaryCaloriesTotal: mealsSnap.empty ? null : caloriesTotal,
      summaryDateKey: dateKey,
    });
    posted++;
  }

  return posted;
}

// Requires the Blaze billing plan (Cloud Scheduler isn't available on Spark).
// Runs every hour to (1) delete expired stories and (2) post each user's
// dailySummary story once their local clock reads 23:xx.
exports.hourlyStoryMaintenance = onSchedule("every 60 minutes", async () => {
  const now = new Date();
  const deletedCount = await deleteExpiredStories(now);
  const postedCount = await postDailySummaries(now);
  logger.info(
      `hourlyStoryMaintenance: deleted ${deletedCount} expired stories, ` +
      `posted ${postedCount} daily summaries`,
  );
});

// Every subcollection nested under users/{uid} that account deletion must
// clear out. Kept as an explicit list (rather than discovered at runtime) so
// a forgotten new subcollection fails loudly in review instead of silently
// surviving account deletion.
const USER_SUBCOLLECTIONS = [
  "weightLogs", "meals", "workouts", "personalRecords", "expenses",
  "workoutPlans", "weeklyRoutine", "weekSchedule", "wellnessReminders",
  "customFoods", "favoriteFoods", "savedMeals", "stories", "userRecipes",
  "fcmTokens", "notifications", "waterLogs", "measurements",
];

/**
 * Deletes every document in `collectionRef`, 500 at a time (Firestore's
 * batch-write limit).
 *
 * @param {FirebaseFirestore.CollectionReference} collectionRef Collection to
 *   empty.
 */
async function deleteCollectionInBatches(collectionRef) {
  const snap = await collectionRef.get();
  for (let i = 0; i < snap.docs.length; i += 500) {
    const batch = db.batch();
    for (const doc of snap.docs.slice(i, i + 500)) batch.delete(doc.ref);
    await batch.commit();
  }
}

/**
 * Permanently deletes the caller's account and every piece of data owned by
 * it: all `users/{uid}` subcollections, the profile doc itself, the
 * directory entry, friendships and chats they're part of, uploaded photos in
 * Storage, and finally the Firebase Auth user — required by App Store
 * Review Guideline 5.1.1(v), which mandates in-app account deletion for any
 * app that offers account creation.
 *
 * Runs entirely under the Admin SDK, so unlike a client-side
 * `currentUser.delete()` it isn't blocked by Firestore's `allow delete:
 * if false` on the user doc, and doesn't need a fresh sign-in
 * (`requires-recent-login`). Deletes data before the Auth user, and each
 * step is individually safe to retry, so a client retry after a transient
 * failure just re-deletes (already-empty collections and already-deleted
 * docs are no-ops rather than errors).
 */
exports.deleteAccount = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must be signed in.");
  }
  const uid = request.auth.uid;

  for (const sub of USER_SUBCOLLECTIONS) {
    await deleteCollectionInBatches(
        db.collection("users").doc(uid).collection(sub),
    );
  }
  await db.collection("users").doc(uid).delete();
  await db.collection("userDirectory").doc(uid).delete();

  // Without this an AI assistant still holding the key could keep writing
  // meals and workouts under a uid that no longer exists.
  const apiKeys = await db.collection("apiKeys").where("uid", "==", uid).get();
  for (const doc of apiKeys.docs) await doc.ref.delete();

  const friendships = await db.collection("friendships")
      .where("uids", "array-contains", uid)
      .get();
  for (const doc of friendships.docs) await doc.ref.delete();

  const chats = await db.collection("chats")
      .where("participantUids", "array-contains", uid)
      .get();
  for (const chatDoc of chats.docs) {
    await deleteCollectionInBatches(chatDoc.ref.collection("messages"));
    await chatDoc.ref.delete();
  }

  try {
    await getStorage().bucket().deleteFiles({prefix: `users/${uid}/`});
  } catch (err) {
    // Storage cleanup is best-effort — an orphaned photo shouldn't block the
    // account (and the Auth identity that owns it) from being deleted.
    logger.error(`deleteAccount: storage cleanup failed for ${uid}`, err);
  }

  await getAuth().deleteUser(uid);

  logger.info(`deleteAccount: fully deleted uid=${uid}`);
  return {success: true};
});

/**
 * Every account with its last activity and friend connections, for the
 * in-app `/admin` page. Limited to uids with an `admins/{uid}` doc, which can
 * only be created from the Firebase console (see firestore.rules). Runs
 * server-side because sign-in times live in Firebase Auth, which clients
 * can't list, and so that health data never has to be readable by an admin's
 * browser: loadAdminOverview returns account and activity fields only.
 */
exports.adminOverview = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must be signed in.");
  }
  const adminDoc = await db.collection("admins").doc(request.auth.uid).get();
  if (!adminDoc.exists) {
    throw new HttpsError("permission-denied", "This account isn't an admin.");
  }
  return loadAdminOverview(db, getAuth());
});

/**
 * Issues a new personal API key for the signed-in user, for connecting an
 * external AI assistant (Claude/ChatGPT/Grok via MCP or the REST API) to
 * their Fitness Buddy data. Single active key per user: any previous key
 * is revoked first. Only the SHA-256 hash is ever persisted (see
 * `apiKeys` in firestore.rules — admin-only, no client access); the raw
 * key is returned once and must be shown to the user immediately, since
 * it cannot be retrieved again.
 */
exports.generateApiKey = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must be signed in.");
  }
  const uid = request.auth.uid;

  const existing = await db.collection("apiKeys")
      .where("uid", "==", uid).get();
  for (const doc of existing.docs) await doc.ref.delete();

  const {rawKey, hash} = generateKeyPair();
  await db.collection("apiKeys").doc(hash).set({
    uid,
    createdAt: Timestamp.now(),
    lastUsedAt: null,
  });
  await db.collection("users").doc(uid).update({
    hasApiKey: true,
    apiKeyCreatedAt: Timestamp.now(),
  });

  logger.info(`generateApiKey: issued new key for uid=${uid}`);
  return {apiKey: rawKey};
});

/**
 * Revokes the signed-in user's active API key, if any (used for both an
 * explicit "Disconnect" and as the first half of "Regenerate").
 */
exports.revokeApiKey = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "You must be signed in.");
  }
  const uid = request.auth.uid;

  const existing = await db.collection("apiKeys")
      .where("uid", "==", uid).get();
  for (const doc of existing.docs) await doc.ref.delete();

  await db.collection("users").doc(uid).update({
    hasApiKey: false,
    apiKeyCreatedAt: null,
  });

  logger.info(`revokeApiKey: revoked key for uid=${uid}`);
  return {success: true};
});

/**
 * REST endpoint for external integrations: POST with
 * `Authorization: Bearer <api key>` and a JSON body
 * `{mealType, foodName, calories, proteinG?, carbG?, fatG?}`.
 * See functions/openapi.yaml for the full schema (used by ChatGPT Custom
 * GPT Actions); the `log_meal` MCP tool (lib/mcpServer.js) calls the same
 * underlying `logMealEntry`.
 */
exports.logMeal = onRequest(async (req, res) => {
  if (req.method !== "POST") {
    res.status(405).json({error: "Method not allowed"});
    return;
  }
  try {
    const uid = await verifyApiKey(db, req);
    const id = await logMealEntry(db, uid, req.body || {});
    res.status(200).json({id});
  } catch (err) {
    const status = err.status || 500;
    if (status === 500) logger.error("logMeal: unexpected error", err);
    res.status(status).json({error: err.message || "Internal error"});
  }
});

/**
 * REST endpoint for external integrations: POST with
 * `Authorization: Bearer <api key>` and a JSON body
 * `{exerciseName, reps, weightKg?, muscleGroup?, notes?}`. See
 * functions/openapi.yaml; the `log_activity` MCP tool calls the same
 * underlying `logActivityEntry`.
 */
exports.logActivity = onRequest(async (req, res) => {
  if (req.method !== "POST") {
    res.status(405).json({error: "Method not allowed"});
    return;
  }
  try {
    const uid = await verifyApiKey(db, req);
    const id = await logActivityEntry(db, uid, req.body || {});
    res.status(200).json({id});
  } catch (err) {
    const status = err.status || 500;
    if (status === 500) logger.error("logActivity: unexpected error", err);
    res.status(status).json({error: err.message || "Internal error"});
  }
});

/**
 * Remote MCP server (Streamable HTTP transport) exposing `log_meal` and
 * `log_activity` as tools, for AI clients with native MCP support (Claude,
 * and others as they add it). Authenticated the same way as the REST
 * endpoints above — `Authorization: Bearer <api key>`.
 */
exports.mcp = onRequest(buildMcpApp(db));

/**
 * Serves the OpenAPI schema for `logMeal`/`logActivity`, for ChatGPT
 * Custom GPT Actions (whose "import from URL" setup needs a stable,
 * publicly-reachable spec — see functions/openapi.yaml).
 */
exports.openapiSpec = onRequest((req, res) => {
  res.set("Content-Type", "text/yaml").status(200).send(OPENAPI_SPEC);
});
