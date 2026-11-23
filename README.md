# Site Observation Tracker

Build 23. A single-page app (Supabase backend) for site safety observations and incidents.

| Path | What it is |
| --- | --- |
| `build23/` | The app, ready to deploy |
| `site_observation_tracker_23.zip` | The same app, zipped |
| `migration_build22.sql` | Build 22 database changes (needed first) |
| `migration_build23.sql` | Build 23 database changes |
| `migration_build23_private_photos.sql` | Makes photos private. Run last |
| `tests/test.js` | Code checks: `node tests/test.js build23/index.html` |

The SQL from builds 20 and 21 and earlier is also needed for a new database and is not in this repository.

## Status

The code checks pass. The SQL and signed-in use have not been tested yet.

## Release order

1. Back up the database.
2. Run `migration_build23.sql`, on a test copy first if there is one. Every row should say `ok`.
3. Test build 23 signed in as each role.
4. Run the same SQL on the live database, then deploy `build23/`.
5. Have everyone reopen the app with signal, and check that photos open.
6. Run `migration_build23_private_photos.sql`.

After step 6, photos stop showing on phones still using build 22, and old photo links stop working.
