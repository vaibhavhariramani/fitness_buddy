const express = require("express");
const cors = require("cors");
const {z} = require("zod");
const {McpServer} = require("@modelcontextprotocol/sdk/server/mcp.js");
const {StreamableHTTPServerTransport} =
  require("@modelcontextprotocol/sdk/server/streamableHttp.js");
const {logger} = require("firebase-functions");
const {verifyApiKey} = require("./apiKeyAuth");
const {logMealEntry, logActivityEntry, MEAL_TYPES} = require("./actions");

/**
 * Builds the Express app Cloud Functions serves at the `mcp` HTTPS
 * endpoint. A fresh McpServer + stateless StreamableHTTPServerTransport is
 * created per request (no session persisted between calls) since Cloud
 * Functions instances aren't guaranteed to survive between invocations —
 * this is the SDK's documented pattern for stateless HTTP hosting.
 * @param {import("firebase-admin/firestore").Firestore} db
 * @return {import("express").Express}
 */
function buildMcpApp(db) {
  const app = express();
  app.use(cors({origin: true}));
  app.use(express.json());

  app.post("/", async (req, res) => {
    let uid;
    try {
      uid = await verifyApiKey(db, req);
    } catch (err) {
      res.status(err.status || 401).json({error: err.message || "Unauthorized"});
      return;
    }

    const server = new McpServer({name: "fitness-buddy", version: "1.0.0"});

    server.tool(
        "log_meal",
        "Log one meal for the signed-in Fitness Buddy user. Call this once " +
        "per distinct meal — e.g. call it twice for 'oats for breakfast and " +
        "a spice bag for lunch'. You (the assistant) are responsible for " +
        "estimating calories/protein/carbs/fat from the food description.",
        {
          mealType: z.enum(MEAL_TYPES)
              .describe("Which meal this is."),
          foodName: z.string()
              .describe("Short name of what was eaten, e.g. 'Spice bag'."),
          calories: z.number().min(0)
              .describe("Estimated total calories (kcal)."),
          proteinG: z.number().min(0).optional()
              .describe("Estimated protein in grams."),
          carbG: z.number().min(0).optional()
              .describe("Estimated carbohydrates in grams."),
          fatG: z.number().min(0).optional()
              .describe("Estimated fat in grams."),
        },
        async (args) => {
          try {
            const id = await logMealEntry(db, uid, args);
            return {
              content: [{
                type: "text",
                text: `Logged ${args.foodName} (${args.calories} kcal) as ` +
                  `${args.mealType}. (id: ${id})`,
              }],
            };
          } catch (err) {
            return {
              isError: true,
              content: [{type: "text", text: err.message || String(err)}],
            };
          }
        },
    );

    server.tool(
        "log_activity",
        "Log one exercise/activity for the signed-in Fitness Buddy user, " +
        "e.g. 'I did 200 skips with a skipping rope' -> exerciseName " +
        "'Skipping Rope', reps 200.",
        {
          exerciseName: z.string()
              .describe("Name of the exercise, e.g. 'Skipping Rope', 'Push-Up'."),
          reps: z.number().positive()
              .describe("Number of reps (or total count, e.g. skips) performed."),
          weightKg: z.number().min(0).optional()
              .describe("Weight used in kg, if any. Omit for bodyweight/cardio."),
          muscleGroup: z.string().optional()
              .describe("One of Chest, Back, Legs, Shoulders, Arms, Core, Full body. " +
                "Defaults to 'Full body' if unknown/cardio."),
          notes: z.string().optional(),
        },
        async (args) => {
          try {
            const id = await logActivityEntry(db, uid, args);
            return {
              content: [{
                type: "text",
                text: `Logged ${args.reps} reps of ${args.exerciseName}. (id: ${id})`,
              }],
            };
          } catch (err) {
            return {
              isError: true,
              content: [{type: "text", text: err.message || String(err)}],
            };
          }
        },
    );

    const transport = new StreamableHTTPServerTransport({
      sessionIdGenerator: undefined,
    });
    res.on("close", () => {
      transport.close();
      server.close();
    });

    try {
      await server.connect(transport);
      await transport.handleRequest(req, res, req.body);
    } catch (err) {
      logger.error("mcp: request handling failed", err);
      if (!res.headersSent) {
        res.status(500).json({error: "Internal error"});
      }
    }
  });

  // Stateless server: GET/DELETE (session management) aren't supported.
  app.get("/", (req, res) => res.status(405).json({error: "Method not allowed"}));
  app.delete("/", (req, res) => res.status(405).json({error: "Method not allowed"}));

  return app;
}

module.exports = {buildMcpApp};
