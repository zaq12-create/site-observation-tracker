-- =====================================================================
-- Build 23, LAST STEP: makes the photo bucket private.
-- Run only when migration_build23.sql shows all ok, the build 23 app is
-- live, photos open in it, and everyone has reopened the app with signal.
-- Phones still on build 22 will not show photos after this.
-- Photo links already shared, or inside old reports and Excel exports,
-- stop working.
-- To undo: update storage.buckets set public = true where id = 'observation-photos';
-- =====================================================================
update storage.buckets set public = false where id = 'observation-photos';

-- Should show: observation-photos | false
select id, public from storage.buckets where id = 'observation-photos';
