const crypto = require("crypto");
const express = require("express");
const db = require("./db");

const CODE_CHARACTERS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
const CODE_LENGTH = 7;
const MAX_ATTEMPTS = 5;
const MAX_URL_LENGTH = 2048;

function isValidUrl(value) {
  if (typeof value !== "string" || value.length > MAX_URL_LENGTH) {
    return false;
  }

  try {
    const url = new URL(value);
    return url.protocol === "http:" || url.protocol === "https:";
  } catch {
    return false;
  }
}

function generateShortCode() {
  let code = "";
  for (let i = 0; i < CODE_LENGTH; i++) {
    const index = crypto.randomInt(CODE_CHARACTERS.length);
    code += CODE_CHARACTERS[index];
  }
  return code;
}

// Uses PUBLIC_BASE_URL if set, otherwise the address the user is visiting.
function getBaseUrl(req) {
  if (process.env.PUBLIC_BASE_URL) {
    return process.env.PUBLIC_BASE_URL.replace(/\/$/, "");
  }
  return req.protocol + "://" + req.get("host");
}

const app = express();

// Read the original protocol from the Nginx or load balancer proxy headers.
app.set("trust proxy", true);
app.use(express.json());

app.use((req, res, next) => {
  res.on("finish", () => {
    console.log(req.method + " " + req.originalUrl + " " + res.statusCode);
  });
  next();
});

app.get("/api/health", (req, res) => {
  res.json({ status: "ok" });
});

app.post("/api/shorten", async (req, res) => {
  const originalUrl = req.body ? req.body.url : undefined;

  if (!isValidUrl(originalUrl)) {
    return res
      .status(400)
      .json({ error: "Please enter a valid URL starting with http:// or https://" });
  }

  try {
    for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt++) {
      const shortCode = generateShortCode();
      const saved = await db.saveMapping(shortCode, originalUrl);

      if (saved) {
        const shortUrl = getBaseUrl(req) + "/r/" + shortCode;
        return res.status(201).json({ shortCode: shortCode, shortUrl: shortUrl });
      }
      console.log("Short code collision, trying again");
    }

    console.error("Could not generate a unique short code");
    return res.status(500).json({ error: "Could not create a short link. Please try again." });
  } catch (error) {
    console.error("Failed to save URL mapping:", error);
    return res.status(500).json({ error: "Could not create a short link. Please try again." });
  }
});

app.get("/r/:code", async (req, res) => {
  const code = req.params.code;

  if (!/^[A-Za-z0-9]+$/.test(code)) {
    return res.status(404).type("text").send("Short link not found.");
  }

  try {
    const originalUrl = await db.getOriginalUrl(code);
    if (!originalUrl) {
      return res.status(404).type("text").send("Short link not found.");
    }
    return res.redirect(302, originalUrl);
  } catch (error) {
    console.error("Failed to look up short code:", error);
    return res.status(500).type("text").send("Something went wrong. Please try again.");
  }
});

// Handles errors such as invalid JSON in the request body.
app.use((error, req, res, next) => {
  console.error("Request error:", error.message);
  const status = error.status || 500;
  res.status(status).json({ error: "Invalid request." });
});

module.exports = { app, isValidUrl, generateShortCode };
