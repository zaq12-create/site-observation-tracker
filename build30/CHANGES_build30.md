# Build 30

Job roles, a permissions grid, and employee ID sign-ins. Shared with the permit app (one database).
Database file: `migration_build30.sql` (run it before uploading this build; this build also works before it runs, with the old rules).

## Sign in with an employee ID
- The sign-in box says "Employee ID or email". Type an employee ID and password, or an email and password as before.
- Settings, People, **Add a person with an employee ID**: the admin types the ID, full name, role, the sites they work on, and a starting password (or leaves it empty to have one made up). The person can sign in straight away: no email, no waiting for approval.
- The starting password is shown once, to give to the person. The first time they sign in, the app asks them to choose their own password.
- Forgotten passwords: the admin uses Reset password, as now. Nothing is emailed.
- Each person can have an employee ID on record (button "Add employee ID" / "Employee ID" in People). Someone who signs in with an email can be moved over to signing in with the ID; their password stays the same.
- Behind the scenes each employee ID account has a made-up address, `<id>@staff.invalid`, that can never receive mail. It is never shown in the app.

## Roles
- One list of roles for both apps: Admin, HSE Manager, HSE Officer, HSE Engineer, HSE Inspector, Project Manager, Manager, Engineer, Foreman, Executive Manager.
- Supervisor is renamed **Foreman** (Abdul, 18 Dec). Everyone who was a Supervisor becomes a Foreman with the same rights, and open invites move too.
- An admin can add a role (for example Rigger) and remove a role nobody has.
- Apart from Supervisor becoming Foreman, nobody's role changes. The old "standard" role still works for anyone who has it, and is not offered to new people.

## Permissions grid
- Settings, **Roles and permissions**: one row per thing a person can see or do, one column per role, a tick box in each square. Admins always have everything.
- Observation Tracker rows: see every location, edit any open observation, close out, reassign, reopen, what the Log and Home list, Dashboard, Dashboard export, man-hours and rates, see all incidents, see incidents at their locations, investigate incidents.
- Permit System rows: raise permits (and issue or approve them), HSE verification and close-out, area manager, see every permit, approve permit templates.
- The database checks the same ticks, so unticking a box takes it away at once. Each phone's screens follow the next time the app opens.
- The starting ticks give every existing role exactly what it can do today. A check on a copy of the database compared 1,157 things (what each role sees and can edit, close, reassign, reopen) before and after: all the same.
- Permit boxes give that permit role at the sites each person works on (or the main site if none is ticked). Permit roles an admin gave one person by hand in the permit app stay as they are. The existing roles start with no permit boxes ticked, so nobody gains permit access when this goes live; tick them when you are ready.

## Checks
- Database (real Postgres): `tests/run_build30.sh`, 83 checks plus the 1,157-item before/after comparison.
- Screens: `node tests/ui_tests_b30.js build30/index.html`, 42 checks. The build 28 and 29 screen checks and the code checks still pass on this build.
