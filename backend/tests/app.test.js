const request = require("supertest");
const db = require("../src/db");
const { app, isValidUrl, generateShortCode } = require("../src/app");

// All DynamoDB calls go through docClient.send, so mocking it means
// the tests need no database or AWS credentials.
let sendMock;

function collisionError() {
  const error = new Error("The conditional request failed");
  error.name = "ConditionalCheckFailedException";
  return error;
}

beforeEach(() => {
  sendMock = jest.spyOn(db.docClient, "send");
  jest.spyOn(console, "log").mockImplementation(() => {});
  jest.spyOn(console, "error").mockImplementation(() => {});
  delete process.env.PUBLIC_BASE_URL;
});

afterEach(() => {
  jest.restoreAllMocks();
});

describe("isValidUrl", () => {
  test("accepts http and https URLs", () => {
    expect(isValidUrl("http://example.com")).toBe(true);
    expect(isValidUrl("https://example.com/path?q=1")).toBe(true);
  });

  test("rejects other protocols and invalid values", () => {
    expect(isValidUrl("ftp://example.com")).toBe(false);
    expect(isValidUrl("javascript:alert(1)")).toBe(false);
    expect(isValidUrl("not a url")).toBe(false);
    expect(isValidUrl("")).toBe(false);
    expect(isValidUrl(undefined)).toBe(false);
    expect(isValidUrl("https://example.com/" + "a".repeat(3000))).toBe(false);
  });
});

describe("generateShortCode", () => {
  test("returns a 7 character alphanumeric code", () => {
    const code = generateShortCode();
    expect(code).toMatch(/^[A-Za-z0-9]{7}$/);
  });

  test("returns different codes", () => {
    expect(generateShortCode()).not.toBe(generateShortCode());
  });
});

describe("GET /api/health", () => {
  test("returns ok", async () => {
    const response = await request(app).get("/api/health");
    expect(response.status).toBe(200);
    expect(response.body).toEqual({ status: "ok" });
  });
});

describe("POST /api/shorten", () => {
  test("shortens a valid URL", async () => {
    sendMock.mockResolvedValue({});

    const response = await request(app).post("/api/shorten").send({ url: "https://example.com" });

    expect(response.status).toBe(201);
    expect(response.body.shortCode).toMatch(/^[A-Za-z0-9]{7}$/);
    expect(response.body.shortUrl).toMatch(/^http:\/\/127\.0\.0\.1:\d+\/r\/[A-Za-z0-9]{7}$/);

    const putInput = sendMock.mock.calls[0][0].input;
    expect(putInput.TableName).toBe("url-mappings");
    expect(putInput.Item).toEqual({
      shortCode: response.body.shortCode,
      originalUrl: "https://example.com",
    });
    expect(putInput.ConditionExpression).toBe("attribute_not_exists(shortCode)");
  });

  test("uses PUBLIC_BASE_URL when it is set", async () => {
    sendMock.mockResolvedValue({});
    process.env.PUBLIC_BASE_URL = "http://my-alb.example.com/";

    const response = await request(app).post("/api/shorten").send({ url: "https://example.com" });

    expect(response.body.shortUrl).toBe("http://my-alb.example.com/r/" + response.body.shortCode);
  });

  test("rejects invalid URLs without touching the database", async () => {
    const invalidUrls = ["ftp://example.com", "not a url", ""];

    for (const url of invalidUrls) {
      const response = await request(app).post("/api/shorten").send({ url: url });
      expect(response.status).toBe(400);
      expect(response.body.error).toBeDefined();
    }

    const missingUrl = await request(app).post("/api/shorten").send({});
    expect(missingUrl.status).toBe(400);
    expect(sendMock).not.toHaveBeenCalled();
  });

  test("rejects invalid JSON", async () => {
    const response = await request(app)
      .post("/api/shorten")
      .set("Content-Type", "application/json")
      .send("{bad json");

    expect(response.status).toBe(400);
    expect(response.body.error).toBe("Invalid request.");
  });

  test("tries a new code when the first one already exists", async () => {
    sendMock.mockRejectedValueOnce(collisionError()).mockResolvedValueOnce({});

    const response = await request(app).post("/api/shorten").send({ url: "https://example.com" });

    expect(response.status).toBe(201);
    expect(sendMock).toHaveBeenCalledTimes(2);
    const secondCode = sendMock.mock.calls[1][0].input.Item.shortCode;
    expect(response.body.shortCode).toBe(secondCode);
  });

  test("returns 500 when every attempt collides", async () => {
    sendMock.mockRejectedValue(collisionError());

    const response = await request(app).post("/api/shorten").send({ url: "https://example.com" });

    expect(response.status).toBe(500);
    expect(sendMock).toHaveBeenCalledTimes(5);
  });

  test("returns 500 when the database fails", async () => {
    sendMock.mockRejectedValue(new Error("Database is down"));

    const response = await request(app).post("/api/shorten").send({ url: "https://example.com" });

    expect(response.status).toBe(500);
  });
});

describe("GET /r/:code", () => {
  test("redirects to the original URL", async () => {
    sendMock.mockResolvedValue({
      Item: { shortCode: "abc1234", originalUrl: "https://example.com/page" },
    });

    const response = await request(app).get("/r/abc1234");

    expect(response.status).toBe(302);
    expect(response.headers.location).toBe("https://example.com/page");
    expect(sendMock.mock.calls[0][0].input.Key).toEqual({ shortCode: "abc1234" });
  });

  test("returns 404 for a code that does not exist", async () => {
    sendMock.mockResolvedValue({});

    const response = await request(app).get("/r/missing1");

    expect(response.status).toBe(404);
    expect(response.text).toBe("Short link not found.");
  });

  test("returns 404 for an invalid code without touching the database", async () => {
    const response = await request(app).get("/r/bad-code!");

    expect(response.status).toBe(404);
    expect(sendMock).not.toHaveBeenCalled();
  });

  test("returns 500 when the database fails", async () => {
    sendMock.mockRejectedValue(new Error("Database is down"));

    const response = await request(app).get("/r/abc1234");

    expect(response.status).toBe(500);
  });
});
