#!/usr/bin/env bash
# Build 28 full rehearsal, in the order Abdul runs the files on the live database:
#   tracker structure + permit Build 10 + tracker Build 27 + live-like data,
#   then permit Build 11 (Permit-Module.sql), Shared-Locations.sql, then
#   migration_build28.sql twice, then the site and Home checks.
# Needs a local Postgres, the permit repo (for the tracker structure stand-in)
# and the shared item 11 files:
#   PERMIT=../ahcd_permit-system SHARED=/mnt/project-files/shared/item11 bash tests/run_build28_full.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; permit="${PERMIT:-$here/../../ahcd_permit-system}"; shared="${SHARED:-/mnt/project-files/shared/item11}"
db="${TEST_DB:-tracker_b28_full}"
psql -X -q -d postgres -c "drop database if exists $db" -c "create database $db" >/dev/null
P="psql -X -q -v ON_ERROR_STOP=1 -d $db"
run(){ PGOPTIONS="-c client_min_messages=warning" $P -f "$1" > /tmp/b28_full.log 2>&1 || { cat /tmp/b28_full.log; echo "FAILED: $1"; exit 1; }; }
for f in "$shared/supabase_shim.sql" "$permit/tests/tracker/tracker_structure.sql" "$shared/Permit-Setup.sql" "$shared/tests-shared/Permit-Module-Build10.sql" \
         "$shared/Permit-Forms.sql" "$here/../migration_build27.sql" "$shared/tests-shared/before.sql" "$shared/Permit-Module.sql" "$shared/Shared-Locations.sql"; do run "$f"; done
run "$here/../migration_build28.sql"; grep -q MISSING /tmp/b28_full.log && { cat /tmp/b28_full.log; echo "FAIL a build 28 self-check row says MISSING"; exit 1; }
run "$here/../migration_build28.sql"; grep -q MISSING /tmp/b28_full.log && { cat /tmp/b28_full.log; echo "FAIL a build 28 self-check row says MISSING (second run)"; exit 1; }
echo "build 28 self-check: $(grep -c '| ok' /tmp/b28_full.log) ok"
# before.sql uses some of the same people and record ids as our checks: give ours other ids.
ids(){ sed -e 's/00000000f00/00000000e00/g' -e 's/0000000000a\([0-9]\)/0000000000d\1/g' "$1"; }
ids "$here/build27_sites.sql" > /tmp/b28_t1.sql; ids "$here/build28_site_home.sql" > /tmp/b28_t2.sql; ids "$here/build28_shared.sql" > /tmp/b28_t3.sql
out="$($P -t -A -f /tmp/b28_t1.sql -f /tmp/b28_t2.sql -f /tmp/b28_t3.sql 2>&1)" || { echo "$out"; exit 1; }
echo "$out" | grep 'RESULT|' | sed -E 's/^RESULT\|ok\|/ok   /; s/^RESULT\|FAIL\|/FAIL /'
n=$(echo "$out" | grep -c 'RESULT|'); bad=$(echo "$out" | grep -c 'RESULT|FAIL' || true)
echo "$((n - bad)) passed, $bad failed"; [ "$bad" = 0 ]
