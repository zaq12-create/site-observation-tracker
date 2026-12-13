# Build 26 — table-style observation report

Replaces the Log PDF layout with the site's paper "Site Safety Observation Report" sheet.

**What you get when you export from the Log**
- Choose **Clean** (observations only) or **Fillable** (adds a contractor-response box, closed-out date and signature lines).
- Choose **Internal** or **External** classification.
- Landscape A4, three observations per page, header row repeats, footer on every page:
  report number, date, author (whoever printed it), classification, one due date, page x of y.
- Columns: Sl No · Observation (photo) · Comments (ref, description, location in red) · Status · Responsible Party.
- Status shows Open / Closed (green) / Closed late; red **URGENT** on open class A items, **OVERDUE** on late ones.
- One due date for the whole report = the latest due date among observations still open.
- Hazard class, category, nature and the person-involved line are no longer printed.
- Observations already closed in the app pre-fill the fillable sheet (corrective action, close-out photos, date, closer).

**Files changed:** `index.html` (build number 26, new report code, two radio groups in the preview dialog), `sw.js` (cache v14 so phones pick up the update).
**Added:** `tests/test_report_table.js` (45 checks, run against the real code in index.html).

**Things a developer should know**
- Report numbers (`SOR-0001…`) are a per-device counter in `localStorage`; the number is only used up when the PDF is downloaded.
  Two phones can issue the same number. Replace `sorPeekReportNo` / `sorCommitReportNo` with a database counter to fix that.
- `buildLogPdfDocument` (the old portrait layout) and the single-observation PDF button are untouched and still use the old layout.
- Very long descriptions shrink to 6.5 pt and are then cut with "…".
- Photos: first four per observation (the photo picker still works); extras show as "+N more". PDF attachments are not listed in the new layout.

**Run the tests**
    node tests/test.js index.html
    node tests/test_sync.js index.html
    npm install jspdf@2.5.1   # once
    node tests/test_report_table.js index.html
