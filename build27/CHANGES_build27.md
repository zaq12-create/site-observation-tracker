# Build 27: sites, languages, sunlight mode, help, read aloud, faster opening

**Needs `migration_build27.sql`** (run it before uploading the app). The permit system's setup must already be in the database, because the tracker now uses its sites list.

## What changes for people on site
- **Sites.** Every observation and incident belongs to a site. People see only the sites they work on, and inside a site only their locations (the location rule is unchanged). Admins see every site. Someone on more than one site gets a site button at the top. Nothing existing changes: all records go on the main site, and everyone approved today is put on it.
- **Languages:** English, Hindi, Urdu and Arabic (🌐 at the top, or Settings). Urdu and Arabic read right to left. Translated: sign-in, menu, Home, New, the Log, an observation, close-out. Settings, the Dashboard, reports and anything people type stay in English. A native speaker should check the wording.
- **Sunlight mode** (☀ at the top): black on white, bigger and bolder. Remembered on the phone.
- **"?" help** beside Waiting on me, New observation, hazard categories, hazard class, contractor, Assigned to, the Log and close-out. Each can be read aloud.
- **Read aloud** on an observation: reference, status, description, location, contractor, class, due date and the fix needed.
- **A missing contractor can be typed.** The last choice in the list is "+ Type a new one". The name is saved on the observation; admins see it in Settings with "+ Add to list".
- **Report numbers come from the database** (SOR-0101 onwards), so two phones never print the same number. With no signal a phone uses its own count marked SOR-P….
- **Bigger buttons** for gloves, clearer class colours (B and C now pass the contrast check), visible focus rings.

## For admins
- Settings, **Sites**: the sites (shared with the permit app) and **Add a site** (copies the permit rules of the site shown).
- Settings, People: **site ticks** per person. The permit app shows the same entries as "Observations".
- Locations, contractors and hazard categories are now **per site**. A new site starts with the shared lists until you change them.
- Still shared across sites for now: headcount and man-hours, message of the week, priorities, quick phrases. Imports from Excel go on the main site.

## Faster opening
- The sign-in library is served from our own site (like the permit app). The Excel, PDF and chart tools no longer hold up the first screen; they load in the background and every export waits for its tool.
- At start-up, settings, contacts, observations and the Home page are fetched side by side, not one after another.

## Files
`index.html` (build 27), `sw.js` (cache v15, serves `supabase.js` from the site), new `supabase.js` (supabase-js 2.119.2, same file and checksum as before, now served locally).

## Checks
- `node tests/test.js build27/index.html` (18), `node tests/test_sync.js build27/index.html` (19), `node tests/test_report_table.js build27/index.html` (45)
- `node tests/ui_tests.js build27/index.html` (30): the real app in Chromium against `tests/fake_supabase.js`
- `PERMIT=../ahcd_permit-system bash tests/run_build27_sql.sh` (12): the SQL run twice on a copy of the live structure with the permit setup, then the site and location rules
