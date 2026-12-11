# Design System: Class Attendance Management System

## 1. Visual Theme & Atmosphere
A crisp, calm, editorial-utility interface designed for daily academic use. The atmosphere is clinical yet warm — like a well-lit university studio — balancing high-clarity scannability for a Class Representative marking 60–300 students on Android with a focused, zero-clutter lookup experience for students on the web.
- **Density:** Daily App Balanced (6/10) — compact enough for rapid roll-call scanning, generous enough to prevent tap errors.
- **Variance:** Controlled Asymmetric (5/10) — clean left-aligned headers, split summary bands, no generic centered templates.
- **Motion:** Fluid & Tactile (5/10) — crisp spring-like transitions and subtle active feedback, zero decorative bloat.

## 2. Color Palette & Roles
- **Canvas Off-White** (`#F9FAFB`) — Primary app and page background surface
- **Pure Surface** (`#FFFFFF`) — Elevated cards, list containers, modal sheets
- **Subtle Tint** (`#F4F4F5`) — Secondary surfaces, search inputs, table/row hover states
- **Charcoal Ink** (`#18181B`) — Primary headings, student names, high-contrast labels (never `#000000`)
- **Muted Steel** (`#71717A`) — Secondary text, helper copy, timestamps, metadata
- **Whisper Border** (`#E4E4E7`) — 1px structural dividers, card outlines, input borders
- **Academic Cobalt** (`#2563EB`) — Single primary accent for primary CTAs, active tabs, and focus rings (no purple, no neon glows)
- **Semantic Status Tones (Low-Glare):**
  - **Present:** Sage Emerald text (`#047857`) on Soft Mint (`#ECFDF5`)
  - **Absent:** Crimson Rose text (`#B91C1C`) on Soft Blush (`#FEF2F2`)
  - **OD (Official Duty):** Amber Ochre text (`#B45309`) on Warm Sand (`#FFFBEB`)

## 3. Typography Rules
- **Display & Headings:** `Geist` (or `Outfit`) — tight tracking (`-0.02em`), weight-driven hierarchy (`600`/`700`), never oversized.
- **Body & Labels:** `Geist` — relaxed leading (`1.5`), minimum `14px` (`1rem` on web), max `65ch` measure.
- **Monospace (Data & Identifiers):** `Geist Mono` — strictly used for roll numbers, attendance percentages, session counts, and calendar dates (`tabular-nums`).
- **Banned:** `Inter` font, generic serif fonts (`Times New Roman`, `Georgia`, `Garamond`), and decorative serif headings in dashboards.

## 4. Component Stylings
- **Buttons:** Flat, tactile `1px` press feedback, no outer neon glows. Primary actions use Academic Cobalt (`#2563EB`) with Pure Surface (`#FFFFFF`) text; secondary actions use Subtle Tint (`#F4F4F5`) or `1px` Whisper Border (`#E4E4E7`) outline. Minimum `44px`–`48px` tap target on mobile.
- **Cards & Lists:** Crisp `12px`–`16px` rounded corners with `1px` Whisper Border (`#E4E4E7`) and ultra-subtle diffused shadow (`0 1px 2px rgba(24,24,27,0.04)`). For dense student rosters, use clean horizontal `1px` top dividers rather than heavy nested cards.
- **Segmented Status Controls:** 3-state pill/segmented selector (`P` Present, `A` Absent, `OD`) with clear active tinting and zero ambiguity.
- **Inputs & Forms:** Label positioned above the input, helper text optional, inline validation error below in Crimson Rose (`#B91C1C`). Clear `2px` Academic Cobalt focus ring. No floating labels.
- **Loaders & Empty States:** Skeletal shimmer blocks matching exact content dimensions (no generic circular spinners). Empty states use clean typography and a single clear next-step action.

## 5. Layout Principles
- **Mobile (Android CR App):** Single-column layout with sticky top context bar (date + held toggle + search), scrollable roster rows with `48px+` touch targets, and a sticky bottom summary/save bar showing unsaved changes count.
- **Web (Student Dashboard):** Left-aligned or asymmetric split layout within a `960px` max-width container. Collapses cleanly to single-column below `768px` with zero horizontal scroll.
- **Strict Separation:** No overlapping text/elements, no 3-column equal promotional card grids, no `h-screen` lockouts.

## 6. Motion & Interaction
- Crisp spring-like transitions (`stiffness: 100, damping: 20` equivalent) on drawers, status toggles, and result reveals.
- Animate exclusively via `transform` and `opacity`.
- Staggered subtle reveal for student attendance history rows.

## 7. Anti-Patterns (Banned)
- No emojis anywhere in UI copy or status badges.
- No `Inter` font and no pure black (`#000000`).
- No AI purple/blue neon gradients or glowing button shadows.
- No generic placeholder names ("John Doe", "Acme") — use realistic student names and roll numbers (e.g., `24CS014`, `Ananya Krishnan`).
- No fabricated system metrics cards ("99.98% UPTIME", "SYSTEM // 2026").
- No AI marketing clichés ("Elevate", "Seamless", "Unleash", "Next-Gen").
