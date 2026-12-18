import fs from "node:fs";
import path from "node:path";

export interface SkillInputSpec {
  field: string;
  detail: string;
}

export interface WorkflowStepSpec {
  stepTitle: string;
  actions: string[];
}

export interface SkillSpecification {
  id: string;
  slug: string;
  title: string;
  description: string;
  category: string;
  language: string;
  inputsRequired: SkillInputSpec[];
  workflowSteps: WorkflowStepSpec[];
  rules: string[];
  pitfalls: string[];
  checklist: string[];
}

export interface ValidationSummary {
  slug: string;
  ready: boolean;
  readinessPercent: number;
  presentFields: string[];
  missingFields: string[];
}

export const SKILL_SPEC: SkillSpecification = {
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
};

export function createInputTemplate(): Record<string, string> {
  const template: Record<string, string> = {};
  for (const item of SKILL_SPEC.inputsRequired) {
    template[item.field] = "";
  }
  return template;
}

export function validateSkillInput(payload: Record<string, unknown>): ValidationSummary {
  const presentFields: string[] = [];
  const missingFields: string[] = [];
  for (const item of SKILL_SPEC.inputsRequired) {
    const raw = payload[item.field];
    const hasValue = raw !== undefined && raw !== null && String(raw).trim().length > 0;
    if (hasValue) presentFields.push(item.field);
    else missingFields.push(item.field);
  }
  const total = SKILL_SPEC.inputsRequired.length;
  const readinessPercent = total > 0 ? Math.round((presentFields.length / total) * 1000) / 10 : 100;
  return { slug: SKILL_SPEC.slug, ready: missingFields.length === 0, readinessPercent, presentFields, missingFields };
}

function runCli(): void {
  const args = process.argv.slice(2);
  if (args.includes("--checklist")) {
    console.log(SKILL_SPEC.checklist.map((item, idx) => `${idx + 1}. [ ] ${item}`).join("\n"));
    return;
  }
  const tplIdx = args.indexOf("--template");
  if (tplIdx !== -1 && args[tplIdx + 1]) {
    const outPath = path.resolve(args[tplIdx + 1]);
    fs.writeFileSync(outPath, JSON.stringify(createInputTemplate(), null, 2) + "\n", "utf8");
    console.log("Wrote template:", outPath);
    return;
  }
  const valIdx = args.indexOf("--validate");
  if (valIdx !== -1 && args[valIdx + 1]) {
    const parsed = JSON.parse(fs.readFileSync(path.resolve(args[valIdx + 1]), "utf8")) as Record<string, unknown>;
    const result = validateSkillInput(parsed);
    console.log(JSON.stringify(result, null, 2));
    if (!result.ready) process.exitCode = 2;
    return;
  }
  console.log(JSON.stringify({
    id: SKILL_SPEC.id,
    slug: SKILL_SPEC.slug,
    title: SKILL_SPEC.title,
    category: SKILL_SPEC.category,
    inputs: SKILL_SPEC.inputsRequired.map((x) => x.field),
  }, null, 2));
}

if (process.argv[1] && process.argv[1].endsWith("skill_runner.ts")) {
  runCli();
}
