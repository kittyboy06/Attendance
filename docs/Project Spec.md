# Attendance Management App — Project Specification

**Status:** Product and architecture specification (Validated / Locked — Rev 2)  
**Product scope:** Multi-class-capable (Teacher/Admin creates classes; up to 2 CRs per class)  
**Clients:** Flutter Android app for Class Representatives (CRs); Next.js web app for Student lookup & Teacher/Admin overview  
**Backend:** Supabase  
**Web deployment:** Vercel  
**Development environment:** Antigravity

## 1. Product summary

Build an attendance management system for one class. The CR uses an Android app to manage the class roster, record attendance, correct records for past dates, set the academic start date, and export or share a daily register as a PDF.

Students use a web dashboard. They do not create accounts or sign in: they enter their roll number to view the attendance record associated with it.

Both clients use the same Supabase project and data model. Supabase is the source of truth for attendance, class settings, and roster information.

## 2. Goals

- Let the CR mark every active student as Present, Absent, or OD for a class session.
- Let the CR correct attendance for any date, with a record of changes.
- Let the CR set the academic start date used in percentage calculations.
- Let students look up their own attendance history and percentage by roll number, without signup.
- Let the CR export and share a selected date’s register as a PDF.
- Keep attendance data consistent between the Android app and web dashboard.

## 3. MVP scope

### Included

- Multi-class foundation: Teacher/Admin creates classes (`year`, `department`, `academic_start_date`, `timezone`) and seeds initial student rosters.
- Teacher/Admin web overview (`/admin`): view active CRs per class, see which CR or Teacher name marked/edited attendance, edit attendance records if needed (with audit trail), and export attendance as a rows-and-columns PDF (students as rows, dates as columns).
- CR self-service onboarding in Flutter: select Year & Department → create Supabase account (Full Name, Email, Password) → claim CR seat (**max 2 CRs per class, then class locks**) → enroll Fingerprint (or create a 4-digit app PIN if fingerprint is unavailable).
- Subsequent CR app opens: unlock stored Supabase session via Fingerprint or 4-digit PIN.
- A roster that the Teacher/Admin seeds and the CR can add to manually or import via CSV (`roll_number`, `full_name`) with validation preview.
- Two attendance sessions per class date: **Morning** (`morning`) and **After Lunch** (`afternoon`).
- Attendance statuses: `present`, `absent`, and `od` (fixed rule: `od` always counts as attended).
- Editing attendance for past sessions.
- A class setting for the academic start date (academic period is `[academic_start_date, today]`).
- Student lookup by roll number, with no student account.
- Student attendance history and percentage.
- Daily PDF export/share from Android.
- Cloudflare Turnstile + IP rate limiting on the student lookup endpoint.
- Row Level Security scoping Teacher/Admin and CR capabilities per class.
- An audit trail for attendance changes attributed to the editor's name (CR or Teacher/Admin).

### Out of scope for the MVP

- Student accounts or signup.
- A native iOS app.
- Offline attendance entry and background synchronization.
- Per-hour / per-subject periods beyond the two daily slots (`morning`, `afternoon`).
- Parent accounts, notifications, timetables, leave requests, or analytics beyond attendance.
- Self-service roster editing by students.

## 4. Users and permissions

### Class Representative

The CR is an authenticated user. The CR can:

- View and manage the class roster.
- Create and edit attendance sessions for any date.
- Mark or correct student statuses.
- Mark a session as held or not held.
- Change the academic start date.
- Export and share a daily attendance register.
- View change history for attendance records.

Only an authorized CR membership grants these capabilities. The app must not treat a client-side role label as proof of authorization.

### Student

A student does not authenticate. The student enters a roll number on the Next.js dashboard and can view the attendance data returned for that roll number.

The roll number is an identifier, not a secret. **Anyone who knows or guesses a roll number may be able to view the attendance associated with it.** This is an intentional product requirement and a privacy risk. The student lookup endpoint must return only the requested student’s attendance information and must not expose the roster, student email addresses, CR information, or other students’ records.

## 5. Attendance and percentage rules

### Status meanings

| Status | Meaning | Counts as attended |
|---|---|---:|
| `present` | Student attended the session | Yes |
| `absent` | Student did not attend | No |
| `od` | Student was on official duty | Yes (fixed rule for MVP) |

### Academic period

The CR sets `academic_start_date` in class settings. The value is a calendar date in the class’s configured timezone. It is used to define which sessions are included in the student percentage (`[academic_start_date, today]`, with no separate `academic_end_date` setting needed for MVP).

Changing the academic start date changes percentages for all students. The CR interface should explain this before saving the change.

### Percentage formula

For a student, calculate:

```text
attendance percentage =
  (held sessions marked present or OD)
  / (held sessions in the academic period for which the student was enrolled)
  × 100
```

Rules:

- Include sessions on or after the class academic start date.
- Exclude future dates.
- Exclude sessions marked not held.
- Exclude sessions outside the student’s enrollment dates.
- A held session should have one attendance record per active student. Initialize each record as `absent`; the CR changes it to `present` or `od` as needed. This ensures the denominator does not silently omit students whose status was left untouched.
- If the denominator is zero, show “No sessions yet” rather than `0%`.
- Calculate percentages from session and record data; do not store a manually maintained percentage that can drift out of sync.

### Session rules

- The MVP supports **two sessions per class per calendar date**: `morning` (Morning) and `afternoon` (After Lunch).
- Each session has a `held` flag. A canceled slot (e.g., Afternoon not held) is marked `held = false` and excluded from all percentages.
- The CR can create or edit a session for a past date and slot.
- The CR can update a session’s date/slot only if it does not conflict with an existing `(class_id, session_date, session_slot)` session for the class.

## 6. System architecture

```text
Flutter Android app (CR)
  ├── CR signs in with Supabase Auth
  ├── Reads and changes data through Supabase
  └── Creates and shares a daily PDF on the device

Next.js web dashboard (students)
  ├── Student enters roll number
  ├── Next.js server endpoint validates and rate-limits lookup
  └── Server reads a minimal result from Supabase and returns it

Supabase
  ├── Auth: CR accounts
  ├── Postgres: class, roster, sessions, attendance, audit log
  ├── RLS: protects authenticated CR operations and private tables
  └── Storage: not required for the MVP
```

### Why use a server endpoint for student lookup?

The student lookup is intentionally unauthenticated. The Next.js server endpoint should be the only public path for this lookup. Do not grant the anonymous browser client unrestricted read access to student or attendance tables.

The endpoint should:

- Accept a roll number and return only the matching student’s permitted attendance summary and history, scoped to `class_id` (resolved from `DEFAULT_CLASS_ID` server env var in MVP; extensible to an explicit class identifier/slug later without schema or query rewrites).
- Use strict input validation and a database query scoped to `(class_id, normalized_roll_number)`.
- Verify a Cloudflare Turnstile token and apply IP rate limiting.
- Return the same generic response for unknown or inactive roll numbers to reduce roster enumeration.
- Avoid logging roll numbers or attendance details unnecessarily.
- Keep any Supabase service-role key on the server only; never expose it to the browser or Flutter app.

Rate limiting and CAPTCHA reduce automated guessing but do not make a roll number secret. The product owner should understand that a public roll-number-only lookup cannot guarantee that only the student sees their record.

## 7. Data model

Use UUID primary keys and timestamps in UTC. Store calendar dates as SQL `date` values and interpret them in the class timezone.

### `classes`

One row for the single class.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | Primary key |
| `name` | Text | Class display name |
| `academic_start_date` | Date | Set by the CR; required for percentage calculations |
| `timezone` | Text | IANA timezone used to interpret class dates |
| `created_at` | Timestamp | Creation time |
| `updated_at` | Timestamp | Last settings update |

### `students`

One row per student in the class.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | Primary key |
| `class_id` | UUID | References `classes.id` |
| `roll_number` | Text | Required, unique within the class; preserve leading zeroes |
| `full_name` | Text | Student name shown in CR roster and student dashboard |
| `enrolled_from` | Date | First date included in that student’s denominator |
| `enrolled_until` | Date, nullable | Last date included; null means currently enrolled |
| `is_active` | Boolean | Whether the student appears in current CR attendance lists |
| `created_at` | Timestamp | Creation time |
| `updated_at` | Timestamp | Last roster update |

Use a unique constraint on `(class_id, normalized_roll_number)`. Normalize only for lookup and uniqueness; preserve the entered display value.

### `class_memberships`

Associates authenticated users with a class and role. For the MVP, this is primarily used for the CR.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | Primary key |
| `class_id` | UUID | References `classes.id` |
| `user_id` | UUID | References Supabase Auth user |
| `role` | Enum or constrained text | MVP value: `cr` |
| `created_at` | Timestamp | Membership creation time |

Use a unique constraint on `(class_id, user_id)`.

### `attendance_sessions`

One class meeting on one date and slot (`morning` or `afternoon`).

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | Primary key |
| `class_id` | UUID | References `classes.id` |
| `session_date` | Date | Date in the class timezone |
| `session_slot` | Enum or constrained text | `morning` or `afternoon` (After Lunch) |
| `held` | Boolean | False means excluded from percentages |
| `created_by` | UUID | CR or Teacher user who created the session |
| `updated_by` | UUID | CR or Teacher user who last edited the session |
| `created_at` | Timestamp | Creation time |
| `updated_at` | Timestamp | Last update time |

Use a unique constraint on `(class_id, session_date, session_slot)`.

### `attendance_records`

One status for each student in each session.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | Primary key |
| `session_id` | UUID | References `attendance_sessions.id` |
| `student_id` | UUID | References `students.id` |
| `status` | Enum or constrained text | `present`, `absent`, or `od` |
| `marked_by` | UUID | CR user who last set the status |
| `updated_at` | Timestamp | Last status update |

Use a unique constraint on `(session_id, student_id)`.

When a held session is created, initialize records for the active roster as `absent`. If a student joins later, do not silently create historical absences before `enrolled_from`.

### `attendance_audit_log`

Append-only history of attendance changes.

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | Primary key |
| `class_id` | UUID | Class affected |
| `session_id` | UUID | Session affected |
| `student_id` | UUID | Student affected |
| `old_status` | Text, nullable | Previous value |
| `new_status` | Text | New value |
| `changed_by` | UUID | Authenticated CR user |
| `changed_at` | Timestamp | Change time |
| `reason` | Text, nullable | Optional correction note |

The audit log should be written by a trusted database operation or trigger and should not be editable by the client.

## 8. Security and Row Level Security

### General requirements

- Enable RLS on all tables.
- The Flutter app uses the Supabase publishable/anon key, never a service-role key.
- CR access requires Supabase Auth and a matching `class_memberships` row with role `cr`.
- Do not trust a role, class ID, or user ID supplied only by the client.
- Use database-side checks for all writes.
- Keep the student public lookup separate from the authenticated CR table access path.

### CR policy intent

An authenticated CR can:

- Read the class settings, roster, sessions, and records for the class they manage.
- Insert and update sessions for that class.
- Insert and update attendance records for students in that class.
- Update the academic start date and other allowed class settings.
- Read the audit log for that class.

The CR cannot:

- Change their own role through the client.
- Access data for another class.
- Delete or rewrite audit history.
- Set arbitrary user IDs as `marked_by`.

### Student lookup intent

Anonymous access must not receive broad `SELECT` privileges on `students`, `attendance_sessions`, `attendance_records`, or `attendance_audit_log`.

The Next.js server route may perform a narrowly scoped lookup and return:

- Roll number.
- Student name.
- Academic start date.
- Attendance percentage and counts.
- The student’s own session dates and statuses.

It must not return:

- Other students’ records.
- Email addresses or internal IDs.
- CR account details.
- Audit log entries.
- Full roster data.

## 9. Flutter Android app structure

Suggested feature organization:

```text
android/
  lib/
    app/                 # App entry, navigation, theme
    core/                # Supabase client, shared errors, date utilities
    features/
      auth/              # CR sign-in and session handling
      home/              # CR overview
      roster/            # Student list, add/import, enrollment dates
      attendance/        # Select date, mark, edit, save
      history/           # Past sessions and audit view
      settings/           # Academic start date and class settings
      export/            # Daily register PDF and Android share flow
```

### Main CR screens

1. **Sign-in & App Lock**
   - CR signs in once using Supabase email + password; the session is persisted in secure storage.
   - Subsequent app launches/resumes require Android device biometrics, PIN, or pattern (`local_auth`) to unlock the stored Supabase session.
   - On sign-in, the app resolves the CR's managed `class_id` from `class_memberships` (opening directly when 1 class is assigned, without hardcoding a singleton class or showing multi-class UI).
   - Non-CR users are denied access to CR routes.

2. **Home**
   - Current date, session status, roster summary, and shortcuts to attendance, history, and settings.
   - Show unsaved or incomplete attendance clearly.

3. **Roster**
   - Searchable student list with manual add/edit, enrollment dates (`enrolled_from`, `enrolled_until`), and `is_active` toggle.
   - CSV file import (`roll_number`, `full_name`) with a validation preview flagging duplicates or malformed rows before saving.

4. **Take attendance**
   - Date selector, session held toggle, searchable roster, and status control for each student.
   - Provide bulk actions such as “mark all present” only with a clear review step.
   - Save status changes and show success or per-record errors.

4. **Past sessions**
   - Browse dates and open an existing session.
   - Allow CR corrections with audit logging.

5. **Settings**
   - Set the academic start date.
   - Show that changing it recalculates every student’s percentage.
   - Confirm before saving a change that affects displayed percentages.

6. **Export**
   - Generate a PDF for the selected session date.
   - Include class name, date, held/canceled state, roll number, student name, status, and totals by status.
   - Use the Android share sheet to send or save the PDF.
   - Export only the selected day; do not include unrelated history.

## 10. Next.js student dashboard structure

Suggested feature organization:

```text
web/
  app/
    page.tsx                 # Roll-number entry
    attendance/[lookup]/     # Result view, if using a result route
    api/attendance/lookup/   # Server-side lookup endpoint
  components/
    RollNumberForm/
    AttendanceSummary/
    AttendanceHistory/
  lib/
    supabase-server/
    validation/
    rate-limit/
```

### Student lookup flow

1. Student opens the dashboard.
2. Student enters a roll number and completes the Cloudflare Turnstile check.
3. The client submits the roll number and Turnstile token to the server endpoint.
4. The endpoint validates input, verifies Turnstile, applies IP rate limiting, and queries `(class_id, normalized_roll_number)` using the server-configured `DEFAULT_CLASS_ID`.
5. The dashboard displays only that student’s result.

### Student result view

Show:

- Student name and roll number.
- Attendance percentage.
- Attended sessions and total held sessions in the academic period.
- A dated list of sessions and statuses.
- A clear empty state if no sessions have been recorded.
- A generic “record not found” response for invalid, inactive, or unknown roll numbers.

Do not place personal attendance data in a publicly crawlable URL, browser title, analytics event, or client-side log. Avoid retaining the result in shared browser caches.

## 11. PDF register requirements

The daily PDF should be readable on a phone and printable on A4 paper.

Include:

- Class name.
- Session date.
- Session held/canceled state.
- Academic year or academic start date, if useful for context.
- Student roll number and name.
- Attendance status.
- Present, Absent, and OD totals.
- Total roster count.
- Export timestamp.

The PDF is generated on the CR’s device after loading the selected session. If the session is not held, the export should visibly state that it was not held and should not imply absences.

## 12. Error handling and edge cases

- **No network:** show a retryable error. Offline writes are out of scope; do not report changes as saved until Supabase confirms.
- **Duplicate date:** open the existing session rather than creating a second one.
- **Incomplete save:** show which records failed and let the CR retry.
- **Changing academic start date:** require confirmation and explain that percentages will recalculate.
- **New student:** set `enrolled_from`; do not include earlier sessions in their denominator.
- **Leaving student:** set `enrolled_until` and deactivate rather than deleting historical records.
- **Unknown roll number:** show a generic message without exposing roster size or nearby roll numbers.
- **Duplicate or malformed roll numbers:** reject during roster entry/import and report the offending row.
- **Canceled session:** preserve the session for history but set `held = false`; exclude it from percentages.
- **Past correction:** update the record, create an audit entry, and recalculate the displayed percentage from source records.
- **CR session expires:** require sign-in again and prevent writes until authorization is restored.

## 13. Non-functional requirements

These are MVP targets and assumptions to revisit if usage grows.

- **Scale:** one class, expected to be dozens to a few hundred students.
- **Performance:** normal roster and dashboard requests should feel responsive on a standard mobile connection; paginate only if roster size warrants it.
- **Availability:** Supabase and Vercel hosted services are the MVP availability baseline.
- **Privacy:** student attendance is personal data. Restrict returned fields and avoid unnecessary retention in logs or analytics.
- **Consistency:** both clients read and write the same Supabase records; percentage calculations use one documented rule.
- **Maintainability:** keep client-specific code separate and document schema changes as Supabase migrations.
- **Backup:** configure and periodically verify Supabase database backups appropriate to the selected plan.
- **Time handling:** use the class timezone for session dates and the CR-facing date picker; store timestamps consistently in UTC.

## 14. Deployment and environment setup

### Supabase

1. Create a Supabase project.
2. Configure the class timezone and the first class record.
3. Apply schema and RLS policies through versioned migrations.
4. Create the CR Auth user and assign the CR membership using a trusted admin process.
5. Add roster data and enrollment dates.
6. Configure the student lookup server path and abuse controls.
7. Confirm no service-role secret is included in a client bundle.

### Flutter Android

1. Configure the Supabase project URL and publishable/anon key in the Flutter app’s environment configuration.
2. Build a signed Android release APK or app bundle.
3. Distribute privately to the CR for the MVP; Play Store distribution can be considered later.
4. Test Android PDF creation and share behavior on the target devices.

### Next.js and Vercel

1. Deploy the `web/` application to Vercel.
2. Set the Supabase URL, publishable/anon key, and Cloudflare Turnstile site key as public app environment variables.
3. Set server-only credentials (`SUPABASE_SERVICE_ROLE_KEY`, `TURNSTILE_SECRET_KEY`, `DEFAULT_CLASS_ID`, and rate-limit store credentials) as server environment variables.
4. Configure production and preview environment values separately.
5. Add the production web origin to Supabase Auth settings if needed for CR login or callback flows.
6. Verify the public student lookup endpoint is rate-limited and does not expose database credentials.

## 15. Suggested delivery phases

### Phase 1: Foundation

- Create Supabase project and migrations.
- Define tables, constraints, RLS, and initial CR provisioning.
- Seed one class and a small test roster.

### Phase 2: CR Android MVP

- Implement CR sign-in and role checks.
- Implement roster management.
- Implement session creation and attendance marking.
- Implement past-date editing and audit history.
- Implement academic start date setting.
- Implement daily PDF export/share.

### Phase 3: Student dashboard

- Implement roll-number entry.
- Implement server-side lookup, validation, and abuse controls.
- Implement summary percentage and session history.
- Verify the response only contains the requested student’s data.

### Phase 4: Release readiness

- Test percentage edge cases, date boundaries, edits, and canceled sessions.
- Test RLS and server lookup boundaries.
- Test PDF layout and Android sharing.
- Configure production secrets and deploy web app to Vercel.
- Distribute signed Android build to the CR.

## 16. Acceptance criteria

The MVP is ready for class use when:

- The CR can sign in and only authorized CR users can access management screens.
- The CR can add or import a roster without duplicate roll numbers.
- The CR can create a session for today or a past date.
- Every active student has exactly one status per held session.
- The CR can change any student’s status and the change appears in the audit log.
- The CR can set the academic start date and the dashboard uses it in the percentage calculation.
- A student can enter a roll number without creating an account and see only the matching student’s attendance.
- The dashboard calculates percentages using held sessions and the documented enrollment/date rules.
- Unknown roll numbers do not reveal roster details.
- The CR can export and share a daily PDF with accurate names, roll numbers, statuses, and totals.
- No client app contains a Supabase service-role key.

## 17. Decision log

| Decision | Choice | Reason |
|---|---|---|
| Android client | Flutter | The CR specifically needs an Android app. |
| Student client | Next.js | Students need a web dashboard that can be deployed on Vercel. |
| Shared backend | Supabase | Both clients use one source of truth for auth and attendance data. |
| Student access | Roll-number-only lookup; no signup | This is the requested student experience. It carries a record-disclosure risk because roll numbers may be guessed or shared. |
| Lookup implementation | Narrow Next.js server endpoint | Prevents anonymous browser access to whole database tables and keeps server credentials off clients. |
| Percentage denominator | Held sessions since CR-set academic start date, within enrollment period | Gives the CR control over the academic period and excludes canceled days. |
| OD treatment | Fixed: counts as attended | Confirmed rule for MVP; avoids per-class policy toggles. |
| Academic period bounds | `[academic_start_date, today]` | No `academic_end_date` setting needed for MVP; future dates are excluded. |
| Multi-class scalability | Hidden multi-tenancy (`class_id` everywhere, single-class MVP UI) | Enables scaling to multiple classes later by adding UI/provisioning without schema, RLS, or query refactors. |
| CR authentication | Supabase email/password + Android `local_auth` (biometric/PIN/pattern) | Supabase RLS requires a server-verified JWT; device lock provides fast daily unlock over the stored session. |
| Roster import | Manual entry + CSV (`roll_number`, `full_name`) with validation preview | Supports bulk onboarding cleanly while catching duplicates/malformed rows before insert. |
| Lookup abuse control | Cloudflare Turnstile + IP rate limiting | Low-friction bot/enumeration protection for unauthenticated student lookups. |
| Missing attendance status | Initialize as absent for each active student in a held session | Prevents incomplete marking from accidentally reducing the denominator. |
| Historical roster changes | Keep records; use enrollment dates and active flag | Preserves history without counting sessions before a student joined. |
| PDF generation | Generate and share from Flutter | Keeps the daily CR workflow within the Android app. |