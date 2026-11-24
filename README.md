# Site Observation Tracker

Build 25. A single-page app (Supabase backend) for site safety observations and incidents.

| Path | What it is |
| --- | --- |
| `build25/` | The app, current build |
| `site_observation_tracker_25.zip` | The same app, zipped |
| `build23/`, `build24/` and their zips | Earlier builds |
| `migration_build22.sql` | Build 22 database changes (needed first) |
| `migration_build23.sql` | Build 23 database changes |
| `migration_build23_private_photos.sql` | Makes photos private. Run last |
| `migration_build25.sql`, then `migration_build25b.sql` | Build 25 database changes |
| `tests/test.js`, `tests/test_sync.js` | Code checks: `node tests/test.js build25/index.html` |

The SQL from builds 20 and 21 and earlier is also needed for a new database and is not in this repository.

## Status

Build 25 is live. Its two SQL files were run and reported ok. The code checks pass.
Build 23 was checked signed in as admin only; other roles have not been confirmed.

## Build 23 release order

1. Back up the database.
2. Run `migration_build23.sql`, on a test copy first if there is one. Every row should say `ok`.
3. Test build 23 signed in as each role.
4. Run the same SQL on the live database, then deploy `build23/`.
5. Have everyone reopen the app with signal, and check that photos open.
6. Run `migration_build23_private_photos.sql`.

After step 6, photos stop showing on phones still using build 22, and old photo links stop working.
