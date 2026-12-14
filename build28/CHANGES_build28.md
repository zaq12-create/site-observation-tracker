# Build 28

Ships on the same day as permit Build 11. Database order: permit `Permit-Module.sql` (Build 11), then `Shared-Locations.sql`, then `migration_build28.sql`.

## 8. The Log works like a register
- Five tiles above the observation list: **Open**, **Overdue**, **Class A open**, **Mine** (raised by me or assigned to me) and **All**, each with its count for the site at the top.
- One tap gives that list and clears the other filters. Open, Overdue and Class A open sort most urgent first. The tile in use is dark.
- Every other filter is still behind **Filters**. Tiles are at least 48 px high, with a thicker border in sunlight mode.

## 9. Home numbers open their exact list
- **Raised** this shift opens exactly the observations it counts.
- The **days without a lost-time injury** line opens the lost-time injuries in the incident log, with a "Showing" chip to clear it. It can only be tapped when there is one to show.
- **Headcount** has a **Past days** button: the last 31 days for this site, who entered them and any corrections. Tap a day to open it in the card.

## 10. Home data per site
- Headcount and its corrections, message of the week, priorities, opening balance (man-hours and last LTI date), opening figures and monthly site activities now belong to a site. Existing data stays on the main site, so its numbers do not change.
- Days without a lost-time injury, LTIFR and TRIR are worked out per site.
- `save_headcount`, `correct_headcount` and `days_since_last_lti` take the site. A phone still on build 27 works without it and lands on its usual site.

## 11. One location list per person per site (with permit Build 11)
- Settings > People edits the same list as the permit app, for the site at the top, with an **All locations** tick.
- The place names in Settings are that site's shared list, and adding one adds it in the permit app too.
- The app's own filtering (Log and Dashboard choices for Managers, Engineers and Supervisors) uses the person's list for the open site.
- The database rules are switched by `Shared-Locations.sql`. `migration_build28.sql` switches the opening-figure rules to the same list.
- Not changed: the contacts list (people you can assign to) keeps its own locations, because contacts are not always app users.

## The 🌐 and 📍 boxes drop down under their button
- As in the permit app (Abdul, 14 Dec): the language/sunlight box and the site box open right under the button you tapped instead of at the bottom of the phone.
- They close when you tap the button again, pick something (a language, sunlight mode or a site), or tap anywhere else. Opening one closes the other.

## Without the new database files
The app works as build 27 until the files are run.

## Checks
- Code: 18 + 19 + 45. Screens: 30 (build 27 checks) + 46 (new: `tests/ui_tests_b28.js`).
- Database, full rehearsal in the live order (`tests/run_build28_full.sh`): 30 of 30, and every self-check row ok on both runs.
