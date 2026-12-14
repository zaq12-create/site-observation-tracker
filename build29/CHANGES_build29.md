# Build 29

App only, no database file. Comes from the review "Both apps: review for a lighter, cleaner app" (items 4, 10, 11, 14, 15) and Abdul's ask for a clean, register-style Log.

## Log: one clean register
- The filter tiles (Open, Overdue, Class A open, Mine, All) are unchanged.
- Under them, the observations are one table on every screen, like the permit register: No. and date, Status, Class, Location, What was seen, Photos, Contractor, Category, Assigned to.
- On a phone you swipe the table sideways. The No. column stays in place, and the header stays at the top while you scroll.
- Photos show as small pictures. Tap one to open it full size. Tap a row to open the observation. Rows are at least 48 px high.

## New observation: no silent location or contractor (item 4)
- Location starts as "Pick a location" and Contractor as "Pick a contractor". Saving without a location is stopped.
- Last time's choice is offered as one tap ("↺ Same as last time: Tower B · Gulf Scaffolding"). It is never filled in on its own.

## Hazard class as three big buttons (item 14)
- A (stop work, fix today), B (fix in 3 days) and C (fix in 6 days) are big coloured buttons instead of a drop-down. The due date still sets itself from the class.

## One word for an open observation (item 15)
- "Pending" is now "Open" on cards, filters, the Dashboard, Excel and PDF.
- The Dashboard "Open" number counts overdue ones too, the same as the Log tile.
- Saved filters made before this build still work.

## Dashboard (item 10)
- The number tiles, Status breakdown and Observations over time stay open.
- By contractor, By location, By hazard category and By raised by start folded. Each folded line shows its top item, for example "Top: Gulf Scaffolding LLC (12)".

## Home for HSE and admins (item 11)
- Once today's headcount is saved, the Headcount box folds to one line ("Today: 412 workers ✓", with Open).
- An empty message of the week or priority list is one "+ Add" line for admins, and is not shown to anyone else.
- After the first week on a phone, "How to use this app" leaves Home. It is still there under the Home "?" help.

## Checks
- Code: 18 + 19 + 45. Screens: 30 + 46 + 32 (new: `tests/ui_tests_b29.js`).
