# Site Observation Tracker

Build 31. A single-page app (Supabase backend) for site safety observations and incidents.

| Path | What it is |
| --- | --- |
| `build31/` | The app, current build: one contractor list fed by the permit system's induction register. No tracker database file (the permit app's Build 26 `1-Permit-Module.sql` adds the shared list). See `build31/CHANGES_build31.md` |
| `build30/` | Previous build: employee ID sign-ins, job roles and the permissions grid. See `build30/CHANGES_build30.md` |
| `migration_build30.sql` | Build 30 database changes (shared with the permit app): job roles, permissions grid, employee ID sign-ins. Run after `migration_build28.sql` and the permit app's Build 14 files |
| `build29/` | Previous build (no database change). See `build29/CHANGES_build29.md` |
| `build28/` | Previous build. See `build28/CHANGES_build28.md` |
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
| `tests/test.js`, `tests/test_sync.js`, `tests/test_report_table.js` | Code checks: `node tests/test.js build29/index.html`. The report test needs `npm install jspdf@2.5.1` and uses the photos in `tests/img_fixture/` |
| `tests/ui_tests.js`, `tests/fake_supabase.js` | Screen checks in Chromium: `node tests/ui_tests.js build29/index.html` (needs `playwright`) |
| `tests/ui_tests_b28.js`, `tests/ui_tests_b29.js`, `tests/ui_tests_b30.js`, `tests/ui_tests_b31.js` | Build 28 to 31 screen checks: `node tests/ui_tests_b31.js build31/index.html` |
| `tests/run_build27_sql.sh`, `tests/build27_sites.sql` | Build 27 database checks on real Postgres, with the permit repo beside this one |
| `tests/run_build28_full.sh`, `tests/build28_*.sql` | Build 28 full rehearsal in the live order (needs the permit repo and the shared item 11 files) |
| `tests/run_build30.sh`, `tests/build30_*.sql`, `tests/auth_columns.sql` | Build 30: before/after comparison of what every role sees and does, then the roles, grid and employee ID checks |

The SQL from builds 20 and 21 and earlier is also needed for a new database and is not in this repository.

## Status

Build 31 is ready: upload `build31/` together with permit Build 26 (run its `1-Permit-Module.sql`). No tracker database step. Its checks pass: 10 new screen checks, and the 30 + 46 + 32 + 42 screen and 18 code checks on build31.


Build 30 is ready: run `migration_build30.sql` (after `migration_build28.sql` and the permit app's Build 14 files), then upload `build30/`. Do not run `migration_build27.sql` or `migration_build28.sql` again after it: they would put old role names back into some security rules.

Build 28 is live (with permit Build 11). Build 29 is ready: upload `build29/`, no database step. Its checks pass: 18 + 19 + 45 code, 30 + 46 + 32 screen.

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
