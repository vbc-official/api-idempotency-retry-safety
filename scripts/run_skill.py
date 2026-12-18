#!/usr/bin/env python3
"""Python runner and input validator for api-idempotency-retry-safety."""

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List

SKILL_SPEC: Dict[str, Any] = json.loads(r"""{
  "id": "029",
  "slug": "api-idempotency-retry-safety",
  "title": "Idempotency Keys and Safe Retry Semantics for Payments and Writes",
  "description": "Implements atomic idempotency key storage, request payload fingerprinting, in-flight locking, and deterministic replay for payments, orders, and state-mutating APIs.",
  "category": "Backend & API Architecture",
  "language": "en",
  "nd30Compliant": false,
  "inputsRequired": [
    {
      "field": "Protected Endpoints",
      "detail": "List of mutating routes (POST/PATCH/DELETE) requiring Idempotency-Key headers."
    },
    {
      "field": "Backing Store",
      "detail": "Transactional SQL database (PostgreSQL/MySQL) or Redis cluster with persistence."
    },
    {
      "field": "Retention Window",
      "detail": "How long keys remain valid (commonly 24 hours to 7 days) before expiration/pruning."
    },
    {
      "field": "Conflict Policy",
      "detail": "Behavior for concurrent in-flight duplicates (409 Conflict with Retry-After vs short poll)."
    }
  ],
  "workflowSteps": [
    {
      "stepTitle": "Design the Idempotency Record Schema",
      "actions": [
        "Create an idempotency_keys table or keyspace storing: composite key (tenant_id, key), request_hash (SHA-256), status, response_status, response_headers, response_body, locked_at, and expires_at.",
        "Enforce a unique constraint on (tenant_id, idempotency_key) to guarantee single-writer semantics."
      ]
    },
    {
      "stepTitle": "Acquire Lock and Validate Request Fingerprint",
      "actions": [
        "Validate that Idempotency-Key is a well-formed UUID/ULID or bounded string (max 255 chars) and compute SHA-256 of canonical request body.",
        "Attempt atomic insert with status = IN_PROGRESS; if a record exists, compare request_hash and return 422 Unprocessable Entity on mismatch."
      ]
    },
    {
      "stepTitle": "Handle In-Flight Collisions and Replays",
      "actions": [
        "If the existing record is COMPLETED, immediately replay the stored HTTP status code, selected headers, and response body with an Idempotent-Replayed: true header.",
        "If the existing record is IN_PROGRESS and within lock TTL, return 409 Conflict (with Retry-After: 1) so clients retry safely."
      ]
    },
    {
      "stepTitle": "Commit Side Effects and Response Atomically",
      "actions": [
        "When using a SQL database, update the idempotency record to COMPLETED inside the same database transaction as the business write.",
        "For external side effects (like Stripe/payment gateways), forward the idempotency key downstream and persist the final outcome."
      ]
    },
    {
      "stepTitle": "Schedule Stale Lock Recovery and TTL Pruning",
      "actions": [
        "Handle crashed workers by releasing IN_PROGRESS locks only if locked_at exceeds the maximum handler timeout and no downstream commit occurred.",
        "Run a periodic background job or TTL index to purge expired idempotency records."
      ]
    }
  ],
  "rules": [
    "Composite uniqueness: Idempotency keys MUST be scoped by (tenant_id/user_id, endpoint_group, idempotency_key) to prevent cross-tenant collisions.",
    "Do not cache 5xx transient server errors as COMPLETED; either delete the key on rollback or allow safe retry.",
    "Key TTL must exceed the maximum client retry window (minimum 24 hours recommended)."
  ],
  "pitfalls": [
    "Checking for key existence with SELECT then INSERT without a unique constraint, creating a race condition under concurrent requests.",
    "Caching the response in Redis after the DB commit succeeds, leaving a window where a crash drops the idempotency record.",
    "Ignoring payload mismatches, allowing a client bug to silently receive an old order response for a completely different cart."
  ],
  "checklist": [
    "Idempotency middleware/service with atomic lock acquisition and SHA-256 payload hashing.",
    "Database migration or Redis key schema with TTL cleanup.",
    "Concurrency test firing 10 simultaneous identical requests and asserting exactly 1 business mutation.",
    "Mismatch test verifying 422/409 when reusing a key with a modified body."
  ]
}""")


def build_template() -> Dict[str, str]:
    """Create starter JSON keyed by every required field."""
    return {item["field"]: "" for item in SKILL_SPEC["inputsRequired"]}


def validate_payload(payload: Dict[str, Any]) -> Dict[str, Any]:
    """Validate input JSON against required fields."""
    missing: List[str] = []
    present: List[str] = []
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        val = payload.get(field)
        if val is None or (isinstance(val, str) and not val.strip()):
            missing.append(field)
        else:
            present.append(field)
    total = len(SKILL_SPEC["inputsRequired"])
    score = round((len(present) / total) * 100, 1) if total else 100.0
    return {
        "skill": SKILL_SPEC["slug"],
        "ready": len(missing) == 0,
        "readinessPercent": score,
        "presentFields": present,
        "missingFields": missing,
    }


def render_runbook(payload: Dict[str, Any]) -> str:
    """Render structured Markdown runbook from supplied inputs."""
    lines = [
        f"# Runbook: [{SKILL_SPEC['id']}] {SKILL_SPEC['title']}",
        f"- Category: {SKILL_SPEC['category']}",
        "",
        "## Provided Inputs",
    ]
    for item in SKILL_SPEC["inputsRequired"]:
        field = item["field"]
        lines.append(f"- **{field}**: {payload.get(field, '<missing>')}")
    lines.append("")
    lines.append("## Workflow Steps")
    for idx, step in enumerate(SKILL_SPEC["workflowSteps"], start=1):
        lines.append(f"{idx}. **{step['stepTitle']}**")
        for act in step["actions"]:
            lines.append(f"   - {act}")
    lines.append("")
    lines.append("## Checklist")
    for chk in SKILL_SPEC["checklist"]:
        lines.append(f"- [ ] {chk}")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=f"Runner for {SKILL_SPEC['slug']}")
    parser.add_argument("--info", action="store_true")
    parser.add_argument("--checklist", action="store_true")
    parser.add_argument("--template", metavar="FILE")
    parser.add_argument("--validate", metavar="FILE")
    parser.add_argument("--runbook", metavar="FILE")
    args = parser.parse_args()

    if args.template:
        out_path = Path(args.template)
        out_path.write_text(json.dumps(build_template(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Wrote starter input template to {out_path}")
        return 0
    if args.validate:
        data = json.loads(Path(args.validate).read_text(encoding="utf-8"))
        report = validate_payload(data)
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0 if report["ready"] else 2
    if args.runbook:
        data = json.loads(Path(args.runbook).read_text(encoding="utf-8"))
        print(render_runbook(data))
        return 0
    if args.checklist:
        for idx, chk in enumerate(SKILL_SPEC["checklist"], start=1):
            print(f"{idx}. [ ] {chk}")
        return 0

    print(json.dumps({
        "id": SKILL_SPEC["id"],
        "slug": SKILL_SPEC["slug"],
        "title": SKILL_SPEC["title"],
        "category": SKILL_SPEC["category"],
        "requiredInputCount": len(SKILL_SPEC["inputsRequired"]),
        "workflowStepCount": len(SKILL_SPEC["workflowSteps"]),
    }, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
