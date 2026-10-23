const crypto = require("crypto");
const {logger} = require("firebase-functions");

const KEY_PREFIX = "fb_live_";

/**
 * Generates a new raw API key and its SHA-256 hash (the hash is what's
 * stored; the raw key is shown to the user exactly once and never
 * persisted).
 * @return {{rawKey: string, hash: string}}
 */
function generateKeyPair() {
  const rawKey = KEY_PREFIX + crypto.randomBytes(32).toString("hex");
  const hash = hashKey(rawKey);
  return {rawKey, hash};
}

/**
 * @param {string} rawKey
 * @return {string} hex-encoded SHA-256 hash of rawKey.
 */
function hashKey(rawKey) {
  return crypto.createHash("sha256").update(rawKey).digest("hex");
}

/**
 * Verifies the `Authorization: Bearer <key>` header on an `onRequest`
 * function against the `apiKeys` collection and resolves the owning uid.
 * Mirrors the auth-check-first style of `deleteAccount` in index.js, but for
 * API-key auth (`onRequest` has no `request.auth` — that's Firebase Auth
 * ID-token-only, which external AI clients can't produce).
 * @param {import("firebase-admin/firestore").Firestore} db
 * @param {import("express").Request} req
 * @return {Promise<string>} the resolved uid.
 * @throws {{status: number, message: string}} on missing/invalid key.
 */
async function verifyApiKey(db, req) {
  const header = req.get ? req.get("authorization") : req.headers.authorization;
  const match = /^Bearer\s+(.+)$/i.exec(header || "");
  if (!match) {
    throw {status: 401, message: "Missing Authorization: Bearer <api key> header."};
  }
  const hash = hashKey(match[1].trim());
  const snap = await db.collection("apiKeys").doc(hash).get();
  if (!snap.exists) {
    throw {status: 401, message: "Invalid or revoked API key."};
  }
  const uid = snap.data().uid;
  // Best-effort — a failed "last used" bump should never block the request.
  snap.ref.update({lastUsedAt: new Date()}).catch((err) => {
    logger.warn(`verifyApiKey: failed to bump lastUsedAt for ${uid}`, err);
  });
  return uid;
}

module.exports = {generateKeyPair, hashKey, verifyApiKey};
