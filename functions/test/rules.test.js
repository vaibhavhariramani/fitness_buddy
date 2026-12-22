// Run with `npm run test:rules` — needs the Firestore emulator (Java 21+).
const {test, before, beforeEach, after} = require("node:test");
const fs = require("fs");
const path = require("path");
const {
  initializeTestEnvironment, assertFails, assertSucceeds,
} = require("@firebase/rules-unit-testing");
const {
  doc, collection, getDoc, getDocs, setDoc, updateDoc, addDoc, query, where,
  limit,
} = require("firebase/firestore");

let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const seed = (fn) =>
  env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
const request = (extra = {}) => ({
  uids: ["ann", "bob"], requestedBy: "ann", status: "pending", ...extra,
});
const directChat = (extra = {}) => ({
  type: "direct", participantUids: ["ann", "bob"], lastMessage: null,
  lastMessageAt: null, ...extra,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-fitness-buddy",
    firestore: {
      rules: fs.readFileSync(
          path.join(__dirname, "../../firestore.rules"), "utf8"),
    },
  });
});
beforeEach(() => env.clearFirestore());
after(() => env.cleanup());

test("the recipient can accept a friend request", async () => {
  await assertSucceeds(
      setDoc(doc(as("ann"), "friendships/ann_bob"), request()));
  await assertSucceeds(
      updateDoc(doc(as("bob"), "friendships/ann_bob"), {status: "accepted"}));
});

test("the sender cannot accept their own friend request", async () => {
  await seed((db) => setDoc(doc(db, "friendships/ann_bob"), request()));
  await assertFails(
      updateDoc(doc(as("ann"), "friendships/ann_bob"), {status: "accepted"}));
});

test("accepting cannot rewrite who the friendship is between", async () => {
  await seed((db) => setDoc(doc(db, "friendships/ann_bob"), request()));
  await assertFails(updateDoc(doc(as("bob"), "friendships/ann_bob"),
      {status: "accepted", uids: ["bob", "cat"]}));
});

test("a friendship document id must match its members", async () => {
  await assertFails(setDoc(doc(as("ann"), "friendships/ann_cat"), request()));
});

test("friends can chat; strangers cannot start one", async () => {
  await assertFails(addDoc(collection(as("ann"), "chats"), directChat()));
  await seed((db) => setDoc(
      doc(db, "friendships/ann_bob"), request({status: "accepted"})));
  const chat = await assertSucceeds(
      addDoc(collection(as("ann"), "chats"), directChat()));
  await assertSucceeds(addDoc(
      collection(as("ann"), `chats/${chat.id}/messages`),
      {senderUid: "ann", text: "hi"}));
  await assertSucceeds(updateDoc(
      doc(as("ann"), `chats/${chat.id}`), {lastMessage: "hi"}));
});

test("a blocked user cannot turn the chat into a group", async () => {
  await seed((db) => setDoc(doc(db, "chats/c1"), directChat()));
  await assertFails(
      updateDoc(doc(as("ann"), "chats/c1"), {type: "group"}));
  await assertFails(addDoc(collection(as("ann"), "chats/c1/messages"),
      {senderUid: "ann", text: "hi"}));
});

test("the directory allows one-email lookups but not bulk reads", async () => {
  await seed((db) => setDoc(
      doc(db, "userDirectory/bob"), {email: "bob@example.com"}));
  const directory = collection(as("ann"), "userDirectory");
  await assertSucceeds(getDocs(query(
      directory, where("email", "==", "bob@example.com"), limit(1))));
  await assertSucceeds(getDoc(doc(as("ann"), "userDirectory/bob")));
  await assertFails(getDocs(directory));
  await assertFails(getDocs(query(directory, limit(50))));
});

test("nobody can make themselves an admin or list admins", async () => {
  await assertFails(setDoc(doc(as("ann"), "admins/ann"), {}));
  await assertSucceeds(getDoc(doc(as("ann"), "admins/ann")));
  await assertFails(getDoc(doc(as("ann"), "admins/bob")));
  await assertFails(getDocs(collection(as("ann"), "admins")));
});

test("being an admin does not expose other users' data", async () => {
  await seed(async (db) => {
    await setDoc(doc(db, "admins/ann"), {});
    await setDoc(doc(db, "users/bob"), {displayName: "Bob"});
  });
  await assertFails(getDoc(doc(as("ann"), "users/bob")));
});

test("water and measurements are private, even from friends", async () => {
  await seed((db) => setDoc(
      doc(db, "friendships/ann_bob"), request({status: "accepted"})));
  for (const name of ["waterLogs", "measurements"]) {
    await assertSucceeds(
        setDoc(doc(as("bob"), `users/bob/${name}/x`), {ml: 250}));
    await assertFails(getDoc(doc(as("ann"), `users/bob/${name}/x`)));
  }
});
