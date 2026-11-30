const { DynamoDBClient } = require("@aws-sdk/client-dynamodb");
const { DynamoDBDocumentClient, GetCommand, PutCommand } = require("@aws-sdk/lib-dynamodb");

const tableName = process.env.TABLE_NAME || "url-mappings";

// Region and credentials come from the standard AWS environment variables
// locally, and from the EC2 instance role in production.
// DYNAMODB_ENDPOINT is only set for DynamoDB Local.
const clientConfig = {};
if (process.env.DYNAMODB_ENDPOINT) {
  clientConfig.endpoint = process.env.DYNAMODB_ENDPOINT;
}

const client = new DynamoDBClient(clientConfig);
const docClient = DynamoDBDocumentClient.from(client);

// Saves a new mapping. Returns false if the short code already exists,
// so an existing mapping is never overwritten.
async function saveMapping(shortCode, originalUrl) {
  const command = new PutCommand({
    TableName: tableName,
    Item: { shortCode: shortCode, originalUrl: originalUrl },
    ConditionExpression: "attribute_not_exists(shortCode)",
  });

  try {
    await docClient.send(command);
    return true;
  } catch (error) {
    if (error.name === "ConditionalCheckFailedException") {
      return false;
    }
    throw error;
  }
}

// Returns the original URL for a short code, or null if it does not exist.
async function getOriginalUrl(shortCode) {
  const command = new GetCommand({
    TableName: tableName,
    Key: { shortCode: shortCode },
  });

  const result = await docClient.send(command);
  if (!result.Item) {
    return null;
  }
  return result.Item.originalUrl;
}

module.exports = { docClient, saveMapping, getOriginalUrl };
