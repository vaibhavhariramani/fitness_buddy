const {Timestamp} = require("firebase-admin/firestore");

const MEAL_TYPES = [
  "breakfast", "morningSnack", "lunch",
  "afternoonSnack", "dinner", "eveningSnack",
];

/**
 * Writes one meal entry for `uid`, in the exact shape
 * `MealEntry.toJson()` produces client-side (lib/models/meal_entry.dart) so
 * it reads back identically in the app and fires the existing
 * `onMealLogged` trigger. Used by both the `logMeal` REST handler and the
 * `log_meal` MCP tool.
 * @param {import("firebase-admin/firestore").Firestore} db
 * @param {string} uid
 * @param {object} payload {mealType, foodName, calories, proteinG?, carbG?, fatG?}
 * @return {Promise<string>} the new document id.
 */
async function logMealEntry(db, uid, payload) {
  const {mealType, foodName, calories} = payload;
  if (!MEAL_TYPES.includes(mealType)) {
    throw {status: 400, message: `mealType must be one of: ${MEAL_TYPES.join(", ")}`};
  }
  if (!foodName || typeof foodName !== "string") {
    throw {status: 400, message: "foodName is required."};
  }
  if (typeof calories !== "number" || calories < 0) {
    throw {status: 400, message: "calories must be a non-negative number."};
  }

  const now = Timestamp.now();
  const doc = {
    date: now,
    mealType,
    calories,
    proteinG: numOr(payload.proteinG, 0),
    carbG: numOr(payload.carbG, 0),
    fatG: numOr(payload.fatG, 0),
    fiberG: null,
    sugarG: null,
    sodiumMg: null,
    satFatG: null,
    foodName,
    brand: null,
    quantity: 1.0,
    servingDescription: null,
    source: "aiAssistant",
    sourceFoodId: null,
    photoUrl: null,
    manualEntry: false,
    createdAt: now,
  };
  const ref = await db.collection("users").doc(uid).collection("meals").add(doc);
  return ref.id;
}

/**
 * Writes one workout entry for `uid` containing a single logged exercise,
 * in the exact shape `WorkoutEntry.toJson()`/`ExerciseLog.toJson()` produce
 * client-side (lib/models/workout_entry.dart). Cardio/bodyweight activities
 * (e.g. "200 skips") map onto this the same way the app already logs
 * bodyweight exercises like Push-Up: one exercise, one set, reps set,
 * weightKg defaulting to 0.
 * @param {import("firebase-admin/firestore").Firestore} db
 * @param {string} uid
 * @param {object} payload {exerciseName, reps, weightKg?, muscleGroup?, notes?}
 * @return {Promise<string>} the new document id.
 */
async function logActivityEntry(db, uid, payload) {
  const {exerciseName, reps} = payload;
  if (!exerciseName || typeof exerciseName !== "string") {
    throw {status: 400, message: "exerciseName is required."};
  }
  if (typeof reps !== "number" || reps <= 0) {
    throw {status: 400, message: "reps must be a positive number."};
  }

  const now = Timestamp.now();
  const doc = {
    date: now,
    createdAt: now,
    photoUrl: null,
    exercises: [
      {
        name: exerciseName,
        muscleGroup: payload.muscleGroup || "Full body",
        exerciseId: null,
        isPr: false,
        notes: payload.notes || null,
        sets: [
          {
            reps,
            weightKg: numOr(payload.weightKg, 0),
            rir: null,
            rpe: null,
            isWarmup: false,
            isFailure: false,
          },
        ],
      },
    ],
  };
  const ref = await db.collection("users").doc(uid).collection("workouts").add(doc);
  return ref.id;
}

/**
 * @param {unknown} value
 * @param {number} fallback
 * @return {number}
 */
function numOr(value, fallback) {
  return typeof value === "number" ? value : fallback;
}

module.exports = {logMealEntry, logActivityEntry, MEAL_TYPES};
