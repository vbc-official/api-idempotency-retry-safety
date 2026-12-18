#!/usr/bin/env bash
set -euo pipefail

SKILL_ID="029"
SKILL_SLUG="api-idempotency-retry-safety"
REPO_URL="https://github.com/vbc-official/api-idempotency-retry-safety.git"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

show_help() {
  cat <<EOF
Usage: bash scripts/quickstart.sh [--info | --inputs | --checklist | --template FILE | --validate FILE | --install DIR]
Skill: [${SKILL_ID}] ${SKILL_SLUG}
EOF
}

show_info() {
  printf 'Skill ID: %s\n' "${SKILL_ID}"
  printf 'Slug:     %s\n' "${SKILL_SLUG}"
  printf 'Repo:     %s\n' "${REPO_URL}"
}

show_inputs() {
  printf 'Required inputs for %s:\n' "${SKILL_SLUG}"
  printf '  - %s: %s\n' "Protected Endpoints" "List of mutating routes (POST/PATCH/DELETE) requiring Idempotency-Key headers."
  printf '  - %s: %s\n' "Backing Store" "Transactional SQL database (PostgreSQL/MySQL) or Redis cluster with persistence."
  printf '  - %s: %s\n' "Retention Window" "How long keys remain valid (commonly 24 hours to 7 days) before expiration/pruning."
  printf '  - %s: %s\n' "Conflict Policy" "Behavior for concurrent in-flight duplicates (409 Conflict with Retry-After vs short poll)."
}

show_checklist() {
  printf 'Verification checklist for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. [ ] Idempotency middleware/service with atomic lock acquisition and SHA-256 payload hashing."
  printf '%s\n' "2. [ ] Database migration or Redis key schema with TTL cleanup."
  printf '%s\n' "3. [ ] Concurrency test firing 10 simultaneous identical requests and asserting exactly 1 business mutation."
  printf '%s\n' "4. [ ] Mismatch test verifying 422/409 when reusing a key with a modified body."
}

MODE="${1:---info}"
case "${MODE}" in
  --help|-h) show_help ;;
  --info) show_info ;;
  --inputs) show_inputs ;;
  --checklist) show_checklist ;;
  --playbook)
    printf 'Workflow Playbook for %s:\n' "${SKILL_SLUG}"
  printf '%s\n' "1. Design the Idempotency Record Schema"
  printf '   - %s\n' "Create an idempotency_keys table or keyspace storing: composite key (tenant_id, key), request_hash (SHA-256), status, response_status, response_headers, response_body, locked_at, and expires_at."
  printf '   - %s\n' "Enforce a unique constraint on (tenant_id, idempotency_key) to guarantee single-writer semantics."
  printf '%s\n' "2. Acquire Lock and Validate Request Fingerprint"
  printf '   - %s\n' "Validate that Idempotency-Key is a well-formed UUID/ULID or bounded string (max 255 chars) and compute SHA-256 of canonical request body."
  printf '   - %s\n' "Attempt atomic insert with status = IN_PROGRESS; if a record exists, compare request_hash and return 422 Unprocessable Entity on mismatch."
  printf '%s\n' "3. Handle In-Flight Collisions and Replays"
  printf '   - %s\n' "If the existing record is COMPLETED, immediately replay the stored HTTP status code, selected headers, and response body with an Idempotent-Replayed: true header."
  printf '   - %s\n' "If the existing record is IN_PROGRESS and within lock TTL, return 409 Conflict (with Retry-After: 1) so clients retry safely."
  printf '%s\n' "4. Commit Side Effects and Response Atomically"
  printf '   - %s\n' "When using a SQL database, update the idempotency record to COMPLETED inside the same database transaction as the business write."
  printf '   - %s\n' "For external side effects (like Stripe/payment gateways), forward the idempotency key downstream and persist the final outcome."
  printf '%s\n' "5. Schedule Stale Lock Recovery and TTL Pruning"
  printf '   - %s\n' "Handle crashed workers by releasing IN_PROGRESS locks only if locked_at exceeds the maximum handler timeout and no downstream commit occurred."
  printf '   - %s\n' "Run a periodic background job or TTL index to purge expired idempotency records."
    printf '\nRules & Guardrails:\n'
  printf '  * %s\n' "Composite uniqueness: Idempotency keys MUST be scoped by (tenant_id/user_id, endpoint_group, idempotency_key) to prevent cross-tenant collisions."
  printf '  * %s\n' "Do not cache 5xx transient server errors as COMPLETED; either delete the key on rollback or allow safe retry."
  printf '  * %s\n' "Key TTL must exceed the maximum client retry window (minimum 24 hours recommended)."
    ;;
  --template)
    OUT_FILE="${2:-input-template.json}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --template "${OUT_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --template "${OUT_FILE}"; fi
    ;;
  --validate)
    IN_FILE="${2:?Missing input JSON file path}"
    if command -v python >/dev/null 2>&1; then python "${SCRIPT_DIR}/run_skill.py" --validate "${IN_FILE}"; else node "${SCRIPT_DIR}/validate_skill.js" --validate "${IN_FILE}"; fi
    ;;
  --install)
    TARGET_DIR="${2:-.agents/skills/${SKILL_SLUG}}"
    git clone "${REPO_URL}" "${TARGET_DIR}"
    ;;
  *)
    show_help
    exit 1
    ;;
esac
