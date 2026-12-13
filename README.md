# Site Observation Tracker

Build 28. A single-page app (Supabase backend) for site safety observations and incidents.

| Path | What it is |
| --- | --- |
| `build28/` | The app, current build. See `build28/CHANGES_build28.md` |
| `migration_build28.sql` | Build 28 database changes: headcount, message, priorities, opening figures and site activities per site. Run after the permit app's Build 11 `Permit-Module.sql` and `Shared-Locations.sql` |
| `build27/` | Previous build |
| `migration_build27.sql` | Build 27 database changes: sites and report numbers. Needs the permit system's `Permit-Setup.sql` first |
| `build26/` | Previous build (no database changes) |
| `build25/` and `site_observation_tracker_25.zip` | Earlier build |
| `build23/`, `build24/` and their zips | Earlier builds |
| `migration_build22.sql` | Build 22 database changes (needed first) |
| `migration_build23.sql` | Build 23 database changes |
| `migration_build23_private_photos.sql` | Makes photos private. Run last |
| `migration_build25.sql`, then `migration_build25b.sql` | Build 25 database changes |
| `tests/test.js`, `tests/test_sync.js`, `tests/test_report_table.js` | Code checks: `node tests/test.js build28/index.html`. The report test needs `npm install jspdf@2.5.1` and uses the photos in `tests/img_fixture/` |
| `tests/ui_tests.js`, `tests/fake_supabase.js` | Screen checks in Chromium: `node tests/ui_tests.js build28/index.html` (needs `playwright`) |
| `tests/ui_tests_b28.js` | Build 28 screen checks: `node tests/ui_tests_b28.js build28/index.html` |
| `tests/run_build27_sql.sh`, `tests/build27_sites.sql` | Build 27 database checks on real Postgres, with the permit repo beside this one |
| `tests/run_build28_full.sh`, `tests/build28_*.sql` | Build 28 full rehearsal in the live order (needs the permit repo and the shared item 11 files) |

The SQL from builds 20 and 21 and earlier is also needed for a new database and is not in this repository.

## Status

Build 27 is deployed. Build 28 is ready and ships with permit Build 11 on the same day. Database order: permit `Permit-Module.sql`, `Shared-Locations.sql`, then `migration_build28.sql`; then upload both apps. Its checks pass: 18 + 19 + 45 code, 30 + 39 screen, 30 database.

After `migration_build27.sql` runs on the live database, refresh the permit repo's tracker stand-in (`tests/tracker/`) so its "tracker unchanged" test knows the new site columns and rules.
Build 25's two SQL files were run and reported ok.
Build 23 was checked signed in as admin only; other roles have not been confirmed.

## Build 23 release order

1. Back up the database.
2. Run `migration_build23.sql`, on a test copy first if there is one. Every row should say `ok`.
3. Test build 23 signed in as each role.
4. Run the same SQL on the live database, then deploy `build23/`.
5. Have everyone reopen the app with signal, and check that photos open.
6. Run `migration_build23_private_photos.sql`.

After step 6, photos stop showing on phones still using build 22, and old photo links stop working.
