# Reporting a vulnerability

Use **Security → Report a vulnerability** on GitHub if available. Otherwise,
contact the repository owner (Member C) privately through the course channel.
Include the affected file, dependency or commit, the expected impact, and any
relevant scanner output with credentials removed. Keep sensitive details private.

Member D reviews the report with the member who owns the affected code. The
owner fixes the issue, and Member D verifies the fix with the relevant checks.
For an exposed credential, notify its owner immediately so they can revoke or
rotate it. After resolution, record the finding, decision and reason here when
safe to disclose. Mandatory checks must pass before merging.

## Resolved findings

- Snyk reported a High infinite-loop risk in `uri-js@4.4.1` through ESLint and Ajv 6. The backend uses a pinned `uri-js-replace@1.0.3` override scoped to Ajv 6 because the affected package had no fixed release.
- Trivy reported CVE-2026-124709 in both runtime images. Member A updated Alpine's `libcrypto3` and `libssl3` to `3.5.10-r0`. Snyk and both Trivy scans passed on [PR #10](https://github.com/laibulous/devops-project/pull/10).
