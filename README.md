# Site Observation Tracker

Build 27. A single-page app (Supabase backend) for site safety observations and incidents.

| Path | What it is |
| --- | --- |
| `build27/` | The app, current build. See `build27/CHANGES_build27.md` |
| `migration_build27.sql` | Build 27 database changes: sites and report numbers. Needs the permit system's `Permit-Setup.sql` first |
| `build26/` | Previous build (no database changes) |
| `build25/` and `site_observation_tracker_25.zip` | Earlier build |
| `build23/`, `build24/` and their zips | Earlier builds |
| `migration_build22.sql` | Build 22 database changes (needed first) |
| `migration_build23.sql` | Build 23 database changes |
| `migration_build23_private_photos.sql` | Makes photos private. Run last |
| `migration_build25.sql`, then `migration_build25b.sql` | Build 25 database changes |
| `tests/test.js`, `tests/test_sync.js`, `tests/test_report_table.js` | Code checks: `node tests/test.js build27/index.html`. The report test needs `npm install jspdf@2.5.1` and uses the photos in `tests/img_fixture/` |
| `tests/ui_tests.js`, `tests/fake_supabase.js` | Screen checks in Chromium: `node tests/ui_tests.js build27/index.html` (needs `playwright`) |
| `tests/run_build27_sql.sh`, `tests/build27_sites.sql` | Database checks on real Postgres, with the permit repo beside this one |

The SQL from builds 20 and 21 and earlier is also needed for a new database and is not in this repository.

## Status

Build 26 is live. Build 27 is ready: run `migration_build27.sql` (every row should say ok), then upload `build27/`. Its checks pass: 18 + 19 + 45 code, 30 screen, 12 database.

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
