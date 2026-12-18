# Idempotency Keys and Safe Retry Semantics for Payments and Writes (Idempotency Keys và Cơ chế Retry An toàn cho Thanh toán và Ghi Dữ liệu)

> **Category / Danh mục:** Backend & API Architecture | **Repository:** `vbc-official/api-idempotency-retry-safety` | **License:** MIT

- **EN:** Implements atomic idempotency key storage, request payload fingerprinting, in-flight locking, and deterministic replay for payments, orders, and state-mutating APIs.
- **VI:** **Idempotency Keys và Cơ chế Retry An toàn cho Thanh toán và Ghi Dữ liệu** - Triển khai lưu trữ idempotency key nguyên tử, băm payload yêu cầu, khóa tiến trình đang chạy và phát lại kết quả tất định cho API thanh toán, đơn hàng và thay đổi trạng thái.

---

## 1. Overview & Core Capabilities / Tổng quan & Chức năng

This bilingual SEO skill equips AI agents and practitioners with a complete, repeatable execution workflow for **Idempotency Keys and Safe Retry Semantics for Payments and Writes** (**Idempotency Keys và Cơ chế Retry An toàn cho Thanh toán và Ghi Dữ liệu**):
1. **Input Schema Enforcement / Kiểm tra đầu vào:** Validates 4 required input fields before execution begins.
2. **Structured 5-Step Workflow / Quy trình 5 bước chuẩn:** Guides execution from discovery and standards checks through final deliverable generation.
3. **Guardrails & Quality Gate / Kiểm soát chất lượng:** Enforces domain rules, highlights common failure modes, and provides a 4-item verification checklist.

## 2. When to Use & Sample Prompts / Khi nào sử dụng & Câu lệnh mẫu

- Building payment, ledger, checkout, or resource-provisioning endpoints where duplicate execution causes financial or data corruption.
- Supporting unreliable mobile or webhook clients that automatically retry requests on network timeouts or 5xx responses.
- Hardening POST endpoints against double-clicks and concurrent duplicate submissions.

**Sample Prompts (EN / VI):**
- *"Use `api-idempotency-retry-safety` to execute Idempotency Keys and Safe Retry Semantics for Payments and Writes for my current project."*
- *"Áp dụng skill `api-idempotency-retry-safety` (Idempotency Keys và Cơ chế Retry An toàn cho Thanh toán và Ghi Dữ liệu) cho dự án hiện tại và xuất checklist nghiệm thu."*
- *"Generate the required input template and verification checklist for Idempotency Keys and Safe Retry Semantics for Payments and Writes."*

## 3. Core Principles & Standards / Nguyên tắc & Tiêu chuẩn

- Atomic lock acquisition: claim the idempotency key before executing side effects using a unique DB constraint or Redis SET NX PX.
- Payload fingerprint verification: hash the normalized request method, path, and body; reject key reuse with a different payload (422 or 409).
- State-machine lifecycle: track STARTED (in-flight), COMPLETED (cached response), and FAILED (retryable vs terminal) states explicitly.

## 4. Required Inputs / Dữ liệu đầu vào

| Input Field | Requirement & Format |
| :--- | :--- |
| **Protected Endpoints** | List of mutating routes (POST/PATCH/DELETE) requiring Idempotency-Key headers. |
| **Backing Store** | Transactional SQL database (PostgreSQL/MySQL) or Redis cluster with persistence. |
| **Retention Window** | How long keys remain valid (commonly 24 hours to 7 days) before expiration/pruning. |
| **Conflict Policy** | Behavior for concurrent in-flight duplicates (409 Conflict with Retry-After vs short poll). |

**Sample JSON Payload (`input.json`):**
```json
{
  "Protected Endpoints": "<List of mutating routes (POST/PATCH/DELETE) requ>",
  "Backing Store": "<Transactional SQL database (PostgreSQL/MySQL) or>",
  "Retention Window": "<How long keys remain valid (commonly 24 hours to>",
  "Conflict Policy": "<Behavior for concurrent in-flight duplicates (40>"
}
```

## 5. Step-by-Step Workflow / Quy trình thực hiện từng bước

### Step 1: Design the Idempotency Record Schema
  - Create an idempotency_keys table or keyspace storing: composite key (tenant_id, key), request_hash (SHA-256), status, response_status, response_headers, response_body, locked_at, and expires_at.
  - Enforce a unique constraint on (tenant_id, idempotency_key) to guarantee single-writer semantics.

### Step 2: Acquire Lock and Validate Request Fingerprint
  - Validate that Idempotency-Key is a well-formed UUID/ULID or bounded string (max 255 chars) and compute SHA-256 of canonical request body.
  - Attempt atomic insert with status = IN_PROGRESS; if a record exists, compare request_hash and return 422 Unprocessable Entity on mismatch.

### Step 3: Handle In-Flight Collisions and Replays
  - If the existing record is COMPLETED, immediately replay the stored HTTP status code, selected headers, and response body with an Idempotent-Replayed: true header.
  - If the existing record is IN_PROGRESS and within lock TTL, return 409 Conflict (with Retry-After: 1) so clients retry safely.

### Step 4: Commit Side Effects and Response Atomically
  - When using a SQL database, update the idempotency record to COMPLETED inside the same database transaction as the business write.
  - For external side effects (like Stripe/payment gateways), forward the idempotency key downstream and persist the final outcome.

### Step 5: Schedule Stale Lock Recovery and TTL Pruning
  - Handle crashed workers by releasing IN_PROGRESS locks only if locked_at exceeds the maximum handler timeout and no downstream commit occurred.
  - Run a periodic background job or TTL index to purge expired idempotency records.

## 6. Rules, Formulas & Guardrails / Quy tắc & Định mức kiểm soát

- Composite uniqueness: Idempotency keys MUST be scoped by (tenant_id/user_id, endpoint_group, idempotency_key) to prevent cross-tenant collisions.
- Do not cache 5xx transient server errors as COMPLETED; either delete the key on rollback or allow safe retry.
- Key TTL must exceed the maximum client retry window (minimum 24 hours recommended).

## 7. Common Pitfalls & Verification Checklist / Lỗi thường gặp & Checklist nghiệm thu

### Common Pitfalls to Avoid
- [!] Checking for key existence with SELECT then INSERT without a unique constraint, creating a race condition under concurrent requests.
- [!] Caching the response in Redis after the DB commit succeeds, leaving a window where a crash drops the idempotency record.
- [!] Ignoring payload mismatches, allowing a client bug to silently receive an old order response for a completely different cart.

### Verification Checklist
- [ ] Idempotency middleware/service with atomic lock acquisition and SHA-256 payload hashing.
- [ ] Database migration or Redis key schema with TTL cleanup.
- [ ] Concurrency test firing 10 simultaneous identical requests and asserting exactly 1 business mutation.
- [ ] Mismatch test verifying 422/409 when reusing a key with a modified body.

## 8. Installation & Repository Layout / Hướng dẫn Cài đặt & Cấu trúc Kho

### Quick Install / Cài đặt nhanh
```bash
git clone https://github.com/vbc-official/api-idempotency-retry-safety.git
```

- **Antigravity Plugin:** Copy this repository into `%USERPROFILE%\.gemini\config\plugins\api-idempotency-retry-safety` (Windows) or `~/.gemini/config/plugins/api-idempotency-retry-safety` (macOS/Linux).
- **Standalone Skill (Antigravity / Claude Code / Codex / Cursor / Gemini CLI):** Copy `skills/api-idempotency-retry-safety/` into `.agents/skills/api-idempotency-retry-safety` or `.claude/skills/api-idempotency-retry-safety`.

### Repository Layout / Cấu trúc tệp
```text
api-idempotency-retry-safety/
├── SKILL.md                              # Bilingual EN/VI agent instruction specification
├── skills/api-idempotency-retry-safety/SKILL.md         # Plugin-compatible skill path
├── plugin.json                           # Antigravity plugin manifest
├── README.md                             # Bilingual EN/VI user & SEO guide
└── assets/icon.svg
```

## License / Giấy phép

MIT License - Copyright (c) 2026 Vietnam Enterprise Community Development Co., Ltd. (VBC).
