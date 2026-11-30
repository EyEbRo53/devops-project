# URL Shortener — DevOps Final Project

A university DevOps project to build and deploy a minimal URL shortener. Users will submit an HTTP or HTTPS URL, receive a short link, and use that link to reach the original URL.


## Member A — Application and containerization

### What the app does

- Enter a long `http://` or `https://` URL and get a short link with a copy button.
- Visiting the short link (`/r/<code>`) redirects to the original URL.
- Invalid URLs and unknown short codes show a simple error message.
- Mappings are stored in DynamoDB (`url-mappings`, partition key `shortCode`). New codes are saved with a conditional write, so an existing mapping is never overwritten; on a collision a new code is generated.

### Run the local stack

Requires Docker with Compose.

```bash
docker compose up --build
```

- Frontend: http://localhost:8080
- Backend: http://localhost:3000
- DynamoDB Local: http://localhost:8000 (the `dynamodb-init` container creates the table automatically and exits)

Stop the stack:

```bash
docker compose down
```

### Tests, coverage, lint and formatting

Run from `backend/` after `npm install`. Unit tests mock DynamoDB, so no database or AWS credentials are needed.

```bash
npm test                # Jest unit tests
npm run test:coverage   # tests + coverage report in backend/coverage/
npm run lint            # ESLint (backend and frontend/script.js)
npm run format:check    # Prettier check
npm start               # run the backend on its own
```

ESLint and Prettier settings are in the root `eslint.config.mjs` and `.prettierrc`.

### Endpoints

| Method | Path | Service | Description |
|---|---|---|---|
| POST | `/api/shorten` | backend | Body `{"url": "https://..."}`. Returns `201` with `shortCode` and `shortUrl`, or `400` for an invalid URL |
| GET | `/r/:code` | backend | `302` redirect to the original URL, or `404` if the code does not exist |
| GET | `/api/health` | backend | Returns `{"status":"ok"}` |
| GET | `/health` | frontend | Returns `ok` |

Locally, Nginx forwards `/api/` and `/r/` to the backend. On AWS, the ALB routes `/api/*` and `/r/*` to the backend and everything else to the frontend. The frontend calls the API with relative URLs.

### Environment variables (backend)

| Variable | Default | Description |
|---|---|---|
| `PORT` | `3000` | Backend port |
| `TABLE_NAME` | `url-mappings` | DynamoDB table name |
| `AWS_REGION` | none | AWS region (required) |
| `DYNAMODB_ENDPOINT` | not set | DynamoDB Local URL. Leave unset in production to use Amazon DynamoDB |
| `PUBLIC_BASE_URL` | not set | Optional base for short links. If unset, the address the user is visiting is used |

Only `docker-compose.yml` sets dummy AWS keys, and only DynamoDB Local accepts them. In production the AWS SDK uses the EC2 instance role, so no AWS keys are configured.

### Production Compose

`docker-compose.prod.yml` runs the versioned frontend and backend images from ECR against the shared Amazon DynamoDB table, without DynamoDB Local. Copy `.env.example` to `.env`, set `BACKEND_IMAGE`, `FRONTEND_IMAGE` and `AWS_REGION`, then run:

```bash
docker compose -f docker-compose.prod.yml up -d
```
