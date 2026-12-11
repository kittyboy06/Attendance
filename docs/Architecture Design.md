# Attendance Management App — Architecture & Design

**Status:** Validated Design  
**Related Spec:** [Project Spec.md](./Project%20Spec.md)  

---

## 1. Understanding Summary

- **What is being built:** A multi-class-capable Attendance Management System with three surfaces sharing one Supabase backend:
  1. **Teacher / Admin Web Portal (`web/app/admin`):** Authenticated via Supabase Auth. Teachers/Admins create classes (`year`, `department`, `academic_start_date`, `timezone`), seed/import student rosters, view an overview of who is using the app (active CRs by Full Name and email), inspect & **edit attendance** (logged in `attendance_audit_log` under the Teacher/Admin's name), export attendance as a **rows-and-columns PDF** (students as rows × session dates as columns + totals/percentage), and revoke CR access if needed.
  2. **CR Android App (`android/`):** Exclusively for CRs (up to **2 CRs per class**, then the class locks) to mark/edit attendance (`present`, `absent`, `od`), manage roster updates, set `academic_start_date`, and export/share daily PDFs.
     - **First-time onboarding:** Select **Year & Department** (from Teacher-created classes) → **Sign up** in Supabase with **Full Name**, Email, and Password → **Claim CR seat** (succeeds if `< 2` CRs currently exist for that class; blocked once 2 CRs are registered) → **Enroll Fingerprint** (if device biometrics are available) **or create a 4-digit app PIN** (fallback if fingerprint is unavailable, stored as a salted hash in `flutter_secure_storage`).
     - **Subsequent opens:** Unlock stored Supabase session via **Fingerprint or 4-digit PIN** and go straight to marking attendance.
  3. **Student Web Dashboard (`web/`):** Unauthenticated roll-number lookup (with Year/Dept selection when >1 class exists, or defaulting when 1 class exists), protected by Cloudflare Turnstile + Upstash IP rate limiting.
- **Explicit non-goals (MVP):** Student accounts/login, iOS app, offline attendance/background sync, per-hour/subject periods beyond the two daily slots (`morning`, `afternoon`), parent accounts, timetables, leave requests, and self-service roster editing.

---

## 2. Assumptions & Non-Functional Requirements

- **Scale:** MVP is one class (~60–300 students, ~100–250 sessions/year); schema and indexes (`class_id` leading keys) cleanly support tens/hundreds of classes later.
- **Performance:** Standard mobile/web responsiveness (<1–2s for roster load, attendance save, and student lookup) without pagination needed at MVP per-class scale.
- **Security & Privacy:**
  - RLS enabled on all tables, strictly checking `class_memberships` for `class_id` + `role = 'cr'`.
  - Flutter uses only the Supabase anon/publishable key; Next.js server endpoint holds `SUPABASE_SERVICE_ROLE_KEY` and returns a generic `404` "Record not found" for unknown/inactive roll numbers.
  - No personal attendance data is placed in URLs, page titles, or browser caches (`Cache-Control: no-store`).
- **Reliability & Availability:** Baseline availability of Supabase + Vercel + Upstash hosted tiers; failed saves preserve local edits and surface per-record/batch errors for manual retry.
- **Maintenance & Ownership:** Single-project ownership by the developer/CR; schema and RLS managed via versioned Supabase SQL migrations; classes and CR accounts provisioned via Supabase Dashboard/SQL.

---

## 3. Key Risks & Mitigations

| Risk | Mitigation |
|---|---|
| **Roll-number privacy:** Roll numbers are not secrets; anyone who knows a classmate's roll number could look it up. | Accepted product trade-off. Mitigate automated enumeration via Cloudflare Turnstile + Upstash IP rate limiting + generic `404` response + minimal returned fields. |
| **Partial/inconsistent session initialization:** Creating a held session without `absent` rows would shrink the percentage denominator. | Atomic `create_or_open_session` Postgres RPC initializes all active enrolled students as `absent` in one transaction. |
| **Missing or tampered audit entries:** Client-side audit inserts could be skipped or forged. | `AFTER INSERT OR UPDATE` Postgres trigger on `attendance_records` writes `attendance_audit_log` automatically using `auth.uid()`; clients have zero write policies on `attendance_audit_log`. |
| **Serverless rate-limit bypass:** In-memory rate limits reset across Vercel instances/cold starts. | Use Upstash Redis (`@upstash/ratelimit`) over HTTP for consistent global rate limiting. |

---

## 4. Decision Log

| Decision | Choice | Alternatives Considered | Reason |
|---|---|---|---|
| **Architecture pattern** | Pragmatic Hybrid (Postgres RPCs/triggers + Upstash Redis + feature-first clients) | Pure Supabase rate-limit table; Client-orchestrated writes | Keeps multi-row writes atomic, guarantees audit integrity, and provides reliable serverless rate limiting without over-engineering. |
| **Multi-class scalability** | Hidden multi-tenancy (`class_id` everywhere, single-class MVP UI) | Hardcoded single-class tables/queries | Enables scaling to multiple classes later by adding UI/provisioning without schema, RLS, or query refactors. |
| **CR onboarding & class lock** | Self-service Year + Dept → Supabase signup (with Full Name) → First-come **2-CR limit** per class (`COUNT(*) < 2`), then class locks; Teacher/Admin can revoke in `/admin` | Manual SQL provisioning; Class Join Code; 1-CR limit | Matches requested onboarding flow, supports Main + Assistant CR, and prevents further unauthorized signups once 2 CRs are registered. |
| **CR local unlock** | Fingerprint (`local_auth`) if available, else an app-level **4-digit PIN** (salted hash in `flutter_secure_storage`) | Biometrics-only (fails on devices without fingerprint sensor) | Guarantees every CR has fast daily unlock over their stored Supabase JWT session even without fingerprint hardware. |
| **Teacher / Admin portal** | Authenticated `/admin` routes in Next.js (`role = 'admin'`) for class creation, student seeding, CR activity overview, attendance editing (audited), and rows-and-columns PDF export | Separate admin web app; Read-only teacher view | Keeps deployment in one Vercel project while giving Teachers full oversight, correction ability, and printable register exports. |
| **Twice-daily sessions** | Session-based: `morning` & `afternoon` each count as 1 independent session | Day-based (both slots required for 1 day) | Standard college half-day/session accounting; canceled afternoon slot only excludes that slot. |
| **CR recovery & concurrency** | Returning Sign-In restores existing CR seat + re-enrolls Fingerprint/PIN; fresh fetch on open + last-write-wins per changed row | Teacher-only reset; Session locking | Supports 2 CRs seamlessly without blocking or wasting the 2nd CR seat. |
| **Student class resolution** | Adaptive: auto-selects when 1 class exists; shows Year & Dept dropdowns when >1 classes exist | Always show dropdowns; Hardcoded 1 class | Zero clutter for 1 class, automatic multi-class UX as soon as a Teacher adds a 2nd class. |
| **Monorepo layout** | `supabase/migrations/`, `web/` (Next.js App Router + TS + Tailwind), `android/` (Flutter + Riverpod) | Separate repositories | Keeps schema, web, and Android specs/code coordinated in one repo. |
| **Roster import** | Manual entry + CSV (`roll_number`, `full_name`) with validation preview | Paste-text import; Manual-only | Supports bulk onboarding cleanly while catching duplicates/malformed rows before insert. |
| **OD & academic period** | Fixed: `od` counts as attended; period is `[academic_start_date, today]` | Per-class OD toggle; `academic_end_date` setting | Simplifies MVP UX and percentage logic while meeting class policy. |
| **Lookup abuse control** | Cloudflare Turnstile + Upstash IP rate limiting | IP rate limit only; Roll number + DOB/phone | Low-friction bot/enumeration protection without collecting extra student PII. |

---

## 5. Final Design

### 5.1 Supabase Data, RLS & RPC Layer

**Schema & Normalization**
- `profiles`: `(user_id PK, full_name, email, global_role ['cr' | 'admin'], created_at)` — stores the CR's or Teacher/Admin's display name so all attendance sessions and audit entries resolve to a real person's name.
- `classes`: includes `id`, `name`, `year` (e.g., `2`), `department` (e.g., `CSE`), `academic_start_date`, `timezone`, `created_by` (Teacher/Admin user ID). `UNIQUE (year, department)`.
- `students` stores `roll_number` (display) and a generated `normalized_roll_number` (`lower(trim(roll_number))`), with `UNIQUE (class_id, normalized_roll_number)`.
- `attendance_sessions`: includes `session_slot` (`'morning' | 'afternoon'`), with `UNIQUE (class_id, session_date, session_slot)`.
- `classes`, `class_memberships`, `attendance_sessions`, `attendance_records`, and `attendance_audit_log` all carry `class_id` as a leading index/constraint key.

**RLS & Audit Invariants**
- Every table has RLS enabled.
- Helper `is_admin()` checks `profiles.global_role = 'admin'` for `auth.uid()`.
- Helper `is_class_cr(target_class_id uuid)` checks `EXISTS (SELECT 1 FROM class_memberships WHERE class_id = target_class_id AND user_id = auth.uid() AND role = 'cr')`.
- **Role separation:**
  - `classes` & initial `students` seeding: `INSERT/UPDATE` allowed for `is_admin()` (Teachers/Admins). `classes` `SELECT` allowed for authenticated users so CR onboarding can list/match Year & Department.
  - `attendance_sessions` & `attendance_records`: `SELECT`, `INSERT`, and `UPDATE` allowed for both `is_class_cr(class_id)` and `is_admin()` (so Teachers/Admins can also edit attendance, with every change attributed to `auth.uid()`).
  - `attendance_audit_log`: `SELECT` allowed for `is_class_cr(class_id)` and `is_admin()`, with **zero** client `INSERT/UPDATE/DELETE` policies.
- An `AFTER INSERT OR UPDATE` trigger on `attendance_records` writes to `attendance_audit_log` using `auth.uid()` (skipping no-op updates where `old.status = new.status`). Optional `reason` is passed via `set_config('app.audit_reason', ...)` inside the RPC.

**Atomic RPCs**
- `claim_cr_seat(p_year, p_department, p_full_name)`: runs as `SECURITY DEFINER` for an authenticated user. Locks the target `classes` row (`FOR UPDATE`), verifies `< 2` CRs currently exist in `class_memberships` for that `class_id`, upserts `profiles.full_name`, and inserts `(class_id, auth.uid(), 'cr')`. Rejects with a clear "Class is locked (2 CRs already registered)" error if count `>= 2`.
- `create_or_open_session(p_class_id, p_session_date, p_session_slot, p_held)`: verifies `is_class_cr(p_class_id) OR is_admin()`, upserts/opens `(p_class_id, p_session_date, p_session_slot)`, and if newly created as `held = true` (or toggled from `false` to `true`), bulk-initializes `absent` records for all active students whose `[enrolled_from, enrolled_until]` covers `p_session_date`.
- `save_attendance_batch(p_session_id, p_updates jsonb, p_reason text)`: verifies `is_class_cr(...) OR is_admin()`, updates changed `attendance_records` in one transaction, sets `marked_by = auth.uid()`, and triggers audit entries.

### 5.2 Flutter Android App (`android/`)

**Structure & Packages**
- Feature-first under `android/lib/` (`app/`, `core/`, `features/{auth,home,roster,attendance,history,settings,export}`).
- Uses `supabase_flutter`, `flutter_riverpod`, `local_auth`, `file_picker` / `csv`, and `pdf` + `printing` + `share_plus`.

**First-Time CR Onboarding & Local Unlock**
1. **Step 1 — Year & Department:** CR selects Year and Department (matched against Teacher-created `classes`).
2. **Step 2 — Supabase Account Creation:** CR enters **Full Name**, Email, and Password → signs up in Supabase Auth → calls `claim_cr_seat(year, department, fullName)`. If 2 CRs are already registered, signup is blocked with a clear "Class locked" message.
3. **Step 3 — Fingerprint or 4-Digit PIN Enrollment:**
   - App checks `local_auth.canCheckBiometrics` / `isDeviceSupported()`.
   - If fingerprint is available: CR enrolls/confirms fingerprint unlock.
   - If fingerprint is unavailable: CR creates and confirms a **4-digit app PIN**, stored as a salted SHA-256 hash in `flutter_secure_storage` (Android Keystore-backed).
4. **Subsequent Opens:** App detects stored Supabase session, prompts for **Fingerprint** (or **4-digit PIN** fallback), and on unlock opens Home directly for the CR's `activeClassId`.

**Core Workflows**
- **Roster & CSV Import:** Manual add/edit (`roll_number`, `full_name`, `enrolled_from`, `enrolled_until`, `is_active`). CSV import parses `roll_number,full_name`, checks for empty fields, in-file duplicates, and existing DB roll numbers, showing a preview of valid vs. invalid rows before inserting.
- **Take Attendance & History:** Selects date + slot (`Morning` | `After Lunch`) and calls `create_or_open_session(activeClassId, date, slot, held)`. Displays searchable list; tracks dirty/changed rows locally and saves via `save_attendance_batch`. Past-date edits allow an optional correction reason.
- **Settings:** Edits `academic_start_date` with a confirmation dialog warning that all student percentages will recalculate.
- **PDF Export:** Generates A4-formatted daily register on-device from the loaded session, clearly labeling canceled (`held = false`) sessions.

### 5.3 Next.js Web App (`web/`) — Student Lookup & Teacher/Admin Portal

**Student Dashboard (`/`)**
- `app/page.tsx`: Roll-number input (+ Year/Department selector when >1 class exists; auto-resolved when 1 class exists) + Cloudflare Turnstile widget. Submits `POST /api/attendance/lookup` with `{ rollNumber, classId?, turnstileToken }`.
- `app/api/attendance/lookup/route.ts`:
  1. Validates payload (`zod`), checks IP rate limit via **Upstash Redis** (`@upstash/ratelimit`), verifies Turnstile token (`TURNSTILE_SECRET_KEY`).
  2. Resolves `classId` (from payload when multi-class, or `process.env.DEFAULT_CLASS_ID`).
  3. Uses `service_role` Supabase client to query `classes`, active `students` by `(class_id, normalized_roll_number)`, and held `attendance_records` within `[academic_start_date, today]` and `[enrolled_from, enrolled_until]`.
  4. Returns **only** `rollNumber`, `fullName`, `academicStartDate`, `attendedCount`, `totalHeldSessions`, `percentage`, and `history: [{ date, status }]`. Unknown/inactive roll numbers return generic `404`. Sets `Cache-Control: no-store`.

**Teacher / Admin Overview Portal (`/admin`)**
- Authenticated via Supabase Auth (`profiles.global_role = 'admin'`).
- **Classes & Seeding:** Create classes (`year`, `department`, `academic_start_date`, `timezone`) and seed/import initial student rosters (CSV or manual).
- **App Usage & CR Overview:** View all classes, active CRs (Full Name, Email, claimed date, `X / 2 CRs` lock status), and a button to revoke a CR seat if a class needs to be unlocked.
- **Attendance Editing, Audit Overview & Tabular PDF Export:** Inspect and edit attendance records (via `save_attendance_batch` with optional reason, attributed to the Teacher's Full Name in `attendance_audit_log`), view `attendance_audit_log` entries, and export a **rows-and-columns PDF** (students as rows, session dates in a selected range as columns with `P` / `A` / `OD` cells, plus Attended/Total/% summary columns).

### 5.4 Testing Strategy

- **Supabase SQL / Integration:** RLS isolation between classes, non-CR denial, audit trigger immutability, `create_or_open_session` enrollment-date boundaries, and percentage math.
- **Next.js:** Unit tests for percentage calculation & input validation; API route tests mocking Turnstile/Upstash for `429`, `404` generic response, and strict field-stripping.
- **Flutter:** Unit tests for CSV parser/duplicate detection and percentage/date helpers; widget/unit verification for PDF generation.
