# Build 31

One contractor list, fed by the permit system's induction register (Abdul, 20 Dec 2026). No tracker database file:
the shared list comes from the permit app's Build 26 `1-Permit-Module.sql` (`permit_shared_contractors()`, same database).
Before that file runs, this build shows the site's own contractor list exactly as Build 30 did.

- Every company with someone inducted and on site, on any site, is offered for selection here on every site
  (new observation, incidents, filters, dashboard, imports). It drops off when everyone from it is marked Left site
  in the induction register. Spellings that differ only in capitals, spaces or a full stop count as one.
- The site's own list (Settings > Contractors) is kept as it was and added after the induction companies. Names that
  are not inducted are marked "· not inducted" in the observation form and "Not inducted" in Settings.
  Adding a contractor here (or "+ Add to list" for a typed name) saves to the site's own list only. Nothing typed
  here goes into induction.
- Settings > Contractors shows "From induction (every site)" above the site's own list. To hide a misspelt name from
  the shared list, an admin uses the permit app (Settings > Site lists > Contractors > Hide).

Checks: `node tests/ui_tests_b31.js build31/index.html` (10), and builds 26 to 30 checks run on build31: 30 + 46 + 32 + 42 screen, 18 code.
