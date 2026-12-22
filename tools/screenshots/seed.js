// Fills the local Firebase emulators with a month of sample data for the
// README screenshots. It refuses to touch a real project. See README.md.
process.env.FIRESTORE_EMULATOR_HOST ??= 'localhost:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= 'localhost:9099';
process.env.FIREBASE_STORAGE_EMULATOR_HOST ??= 'localhost:9199';

const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, '../..');
const requireFromFunctions = require('node:module').createRequire(
  path.join(root, 'functions/package.json'),
);
const { initializeApp } = requireFromFunctions('firebase-admin/app');
const { getAuth } = requireFromFunctions('firebase-admin/auth');
const { getFirestore, Timestamp } = requireFromFunctions('firebase-admin/firestore');
const { getStorage } = requireFromFunctions('firebase-admin/storage');

const projectId = 'demo-fitness-buddy';
const bucketName = `${projectId}.firebasestorage.app`;
initializeApp({ projectId, storageBucket: bucketName });
const db = getFirestore();
const exercises = new Map(
  [JSON.parse(fs.readFileSync(path.join(root, 'assets/data/exercises.json'), 'utf8'))]
    .flat()
    .map((e) => [e.id, e]),
);

const me = 'alex';
const people = {
  alex: 'Alex Morgan',
  priya: 'Priya Nair',
  sam: 'Sam Carter',
  leo: 'Leo Rossi',
};

const daysAgo = (days, hour = 8, minute = 0) => {
  const date = new Date();
  date.setDate(date.getDate() - days);
  date.setHours(hour, minute, 0, 0);
  return Timestamp.fromDate(date);
};
const dayKey = (days) => {
  const d = daysAgo(days).toDate();
  const pad = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

async function uploadPhoto(storagePath, exerciseId) {
  const token = `sample-${exerciseId}`;
  await getStorage()
    .bucket()
    .file(storagePath)
    .save(fs.readFileSync(path.join(root, `assets/images/exercises/${exerciseId}.jpg`)), {
      resumable: false,
      metadata: {
        contentType: 'image/jpeg',
        metadata: { firebaseStorageDownloadTokens: token },
      },
    });
  return (
    `http://localhost:9199/v0/b/${bucketName}/o/` +
    `${encodeURIComponent(storagePath)}?alt=media&token=${token}`
  );
}

function profile(uid, name) {
  return {
    displayName: name,
    email: `${uid}@example.com`,
    photoUrl: null,
    age: 29,
    gender: 'male',
    heightCm: 178,
    currentWeightKg: 76.4,
    targetWeightKg: 74,
    activityLevel: 'moderatelyActive',
    bmi: 24.1,
    bmiCategory: 'normal',
    tdee: 2620,
    calorieTargets: {
      maintenance: 2620,
      mildDeficit: 2370,
      moderateDeficit: 2120,
      aggressiveDeficit: 1870,
      surplus: 2870,
    },
    macros: { proteinG: 150, carbG: 245, fatG: 60 },
    nutritionGoal: 'loseWeight',
    streakCount: 23,
    lastLogDate: Timestamp.now(),
    createdAt: daysAgo(60),
    privacy: { shareProgressFeed: true },
    reminders: { enabled: false },
  };
}

const sessions = [
  { photo: 'barbell-bench-press', lifts: [['barbell-bench-press', 70], ['incline-dumbbell-press', 24], ['lateral-raise', 10], ['triceps-pushdown', 27.5]] },
  { photo: 'deadlift', lifts: [['deadlift', 120], ['lat-pulldown', 55], ['seated-cable-row', 50], ['hammer-curl', 14]] },
  { photo: 'barbell-back-squat', lifts: [['barbell-back-squat', 95], ['romanian-deadlift', 80], ['leg-press', 160], ['standing-calf-raise', 60]] },
  { photo: 'overhead-barbell-press', lifts: [['overhead-barbell-press', 45], ['dumbbell-bench-press', 28], ['face-pull', 20], ['skull-crusher', 25]] },
  { photo: 'pull-up', lifts: [['pull-up', 0], ['barbell-bent-over-row', 65], ['dumbbell-row', 32], ['barbell-bicep-curl', 30]] },
];

function logged([id, topWeight], weeksAgo, isPr) {
  const exercise = exercises.get(id);
  const weightKg = Math.max(0, topWeight - weeksAgo * 2.5);
  return {
    name: exercise.name,
    muscleGroup: exercise.primaryMuscles[0],
    exerciseId: id,
    notes: null,
    isPr,
    sets: [10, 8, 8].map((reps, i) => ({
      reps, weightKg, rir: 3 - i, rpe: null, isWarmup: false, isFailure: false,
    })),
  };
}

const menu = [
  ['breakfast', 8, 'Masala oats with whey', 412, 34, 52, 9],
  ['morningSnack', 11, 'Banana and almonds', 214, 6, 29, 10],
  ['lunch', 13, 'Chicken curry, rice and salad', 638, 46, 74, 17],
  ['afternoonSnack', 17, 'Greek yogurt with berries', 178, 17, 20, 4],
  ['dinner', 20, 'Paneer tikka with roti', 521, 32, 44, 21],
];

async function main() {
  for (const [uid, name] of Object.entries(people)) {
    await getAuth().createUser({
      uid, email: `${uid}@example.com`, password: 'password1', displayName: name,
    });
    await db.doc(`users/${uid}`).set(profile(uid, name));
    await db.doc(`userDirectory/${uid}`).set({
      displayName: name, email: `${uid}@example.com`,
    });
  }

  const mine = (name) => db.collection(`users/${me}/${name}`);
  const writes = [];
  const add = (name, data) => writes.push(mine(name).add(data));

  for (let day = 34; day >= 0; day--) {
    const wobble = Math.sin(day * 1.7) * 0.25;
    if (day % 2 === 0) {
      add('weightLogs', {
        date: daysAgo(day, 7),
        weightKg: Math.round((76.4 + day * 0.12 + (day ? wobble : 0)) * 10) / 10,
        note: null,
        photoUrl: null,
      });
    }
    for (const [mealType, hour, foodName, calories, proteinG, carbG, fatG] of menu) {
      const scale = 1 + Math.sin(day + hour) * (day ? 0.08 : 0);
      add('meals', {
        date: daysAgo(day, hour), createdAt: daysAgo(day, hour), mealType, foodName,
        calories: Math.round(calories * scale), proteinG, carbG, fatG,
        source: 'foodSearch', servingDescription: '1 serving', quantity: 1, photoUrl: null,
      });
    }
    if (day % 7 === 2 || day % 7 === 6) continue;
    const session = sessions[(34 - day) % sessions.length];
    const id = `workout-${day}`;
    // Every third workout goes without a photo, to show the drawn summary.
    const photoUrl =
      day % 3 === 1 ? null : await uploadPhoto(`users/${me}/workouts/${id}.jpg`, session.photo);
    writes.push(
      mine('workouts').doc(id).set({
        date: daysAgo(day, 18),
        createdAt: daysAgo(day, 18),
        photoUrl,
        thumbUrl: photoUrl,
        exercises: session.lifts.map((lift, i) =>
          logged(lift, Math.floor(day / 7), day < 5 && i === 0)),
      }),
    );
  }

  for (const { lifts } of sessions) {
    const [id, weight] = lifts[0];
    const { name } = exercises.get(id);
    writes.push(
      mine('personalRecords').doc(name.toLowerCase()).set({
        exerciseName: name, bestWeightKg: weight, bestReps: 10,
        estOneRepMax: Math.round(weight * (1 + 10 / 30)), achievedAt: daysAgo(2, 18),
      }),
    );
  }

  writes.push(
    mine('waterLogs').doc(dayKey(0)).set({ date: daysAgo(0, 0), ml: 2000 }),
  );
  [[60, 91, 98, 98, 34], [30, 87.5, 99, 97, 34.8], [1, 84, 100.5, 96, 35.6]].forEach(
    ([day, waist, chest, hips, arm]) =>
      add('measurements', { date: daysAgo(day), valuesCm: { waist, chest, hips, arm } }),
  );
  [
    ['Gym', 40, 'Monthly membership', 20], ['Groceries', 62.4, 'Weekly shop', 2],
    ['Supplements', 34.99, 'Whey protein, 1 kg', 9], ['Groceries', 48.15, 'Weekly shop', 9],
    ['Food', 14.5, 'Post-run brunch', 4], ['Transport', 18, 'Bus pass', 12],
  ].forEach(([category, amount, note, day]) =>
    add('expenses', { date: daysAgo(day), category, amount, note }));
  [
    ['Morning yoga', 'yoga', 390, [1, 2, 3, 4, 5]], ['Vitamin D', 'medicine', 540, [1, 2, 3, 4, 5, 6, 7]],
    ['Evening meditation', 'meditation', 1290, [1, 2, 3, 4, 5, 6, 7]], ['Stretch break', 'other', 930, [1, 3, 5]],
  ].forEach(([name, type, minutesSinceMidnight, repeatDays]) =>
    add('wellnessReminders', {
      name, type, minutesSinceMidnight, repeatDays, enabled: true, soundId: 'default', alarmMode: false,
    }));

  const planNames = ['Push day', 'Pull day', 'Leg day'];
  planNames.forEach((name, i) =>
    writes.push(
      mine('workoutPlans').doc(`plan-${i}`).set({
        name, createdAt: daysAgo(30), updatedAt: daysAgo(3),
        exercises: sessions[i].lifts.map(([exerciseId]) => ({
          exerciseId, exerciseName: exercises.get(exerciseId).name,
          sets: 3, targetReps: 10, isTimed: false, restSeconds: 90,
        })),
      }),
    ));
  writes.push(
    db.doc(`users/${me}/weeklyRoutine/current`).set({
      days: { 1: 'plan-0', 2: 'plan-1', 3: null, 4: 'plan-2', 5: 'plan-0', 6: 'plan-1', 7: null },
    }),
  );

  for (const friend of ['priya', 'sam', 'leo']) {
    const uids = [me, friend].sort();
    writes.push(
      db.doc(`friendships/${uids.join('_')}`).set({
        uids, requestedBy: friend, status: 'accepted', createdAt: daysAgo(40),
      }),
    );
  }
  const now = Date.now();
  writes.push(
    db.collection('users/priya/stories').add({
      type: 'workout', createdAt: Timestamp.fromMillis(now - 7.2e6),
      expiresAt: Timestamp.fromMillis(now + 7.9e7), photoUrl: null,
      workoutExerciseCount: 4, workoutSetCount: 12, workoutHasPr: true,
      workoutSetsByGroup: { Quads: 6, Hamstrings: 6 },
      workoutExerciseNames: ['Barbell Back Squat', 'Romanian Deadlift'],
      displayName: people.priya, streakCount: 12,
    }),
  );
  const chat = db.collection('chats').doc('sample-group');
  const talk = [
    ['priya', 'Leg day done. New squat PR! 🎉', 50], ['sam', 'Huge! What did you hit?', 46],
    ['priya', '85 kg for 5, felt smooth', 44], ['alex', 'Love it 💪 Pull day for me tonight', 30],
    ['leo', 'Run on Saturday, 8 am?', 12], ['alex', 'I’m in!', 9],
  ];
  writes.push(
    chat.set({
      type: 'group', groupName: 'Morning Crew', participantUids: Object.keys(people),
      participantNames: people, lastMessage: talk.at(-1)[1],
      lastMessageAt: Timestamp.fromMillis(now - 9 * 6e4), createdAt: daysAgo(30),
    }),
    ...talk.map(([senderUid, text, minutes]) =>
      chat.collection('messages').add({
        senderUid, text, sentAt: Timestamp.fromMillis(now - minutes * 6e4),
      })),
  );
  await Promise.all(writes);
  console.log('Seeded. Sign in as alex@example.com / password1');
}

main().then(() => process.exit(), (error) => {
  console.error(error);
  process.exit(1);
});
