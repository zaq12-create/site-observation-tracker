#!/usr/bin/env bash
# Build 30 checks on real Postgres (job roles, permissions grid, employee ID sign-ins).
#   1. Builds the live-like database of build 28 (run_build28_full.sh).
#   2. Parity: records what every person (one of each old role) can see and do, runs
#      migration_build30.sql twice, records again, and fails on any difference.
#   3. On a fresh copy: build 30 first, then the build 27 and 28 checks (they still pass),
#      then the build 30 checks.
# Needs a local Postgres, the permit repo beside this one, and the shared item 11 files:
#   PERMIT=../ahcd_permit-system SHARED=/mnt/project-files/shared/item11 bash tests/run_build30.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; permit="${PERMIT:-$here/../../ahcd_permit-system}"; shared="${SHARED:-/mnt/project-files/shared/item11}"
TEST_DB=tracker_b28_full PERMIT="$permit" SHARED="$shared" bash "$here/run_build28_full.sh" > /tmp/b30_b28.log || { cat /tmp/b30_b28.log; echo "FAILED: build 28 rehearsal"; exit 1; }
echo "build 28 rehearsal: $(tail -1 /tmp/b30_b28.log)"
run(){ PGOPTIONS="-c client_min_messages=warning" psql -X -q -v ON_ERROR_STOP=1 -d "$1" -f "$2" > /tmp/b30.log 2>&1 || { cat /tmp/b30.log; echo "FAILED: $2"; exit 1; }; }
migrate(){
  run "$1" "$here/auth_columns.sql"
  for i in 1 2; do run "$1" "$here/../migration_build30.sql"; grep -q MISSING /tmp/b30.log && { cat /tmp/b30.log; echo "FAIL a build 30 self-check row says MISSING"; exit 1; }; done
  echo "build 30 self-check: $(grep -c '^ *ok |' /tmp/b30.log) ok"
}
# 2. parity
psql -X -q -d postgres -c "drop database if exists tracker_b30_parity" -c "create database tracker_b30_parity template tracker_b28_full" >/dev/null
run tracker_b30_parity "$here/build30_parity_setup.sql"
psql -X -q -v ON_ERROR_STOP=1 -d tracker_b30_parity -v phase=before -f "$here/build30_parity_snapshot.sql" >/dev/null
migrate tracker_b30_parity
psql -X -q -v ON_ERROR_STOP=1 -d tracker_b30_parity -v phase=after -f "$here/build30_parity_snapshot.sql" >/dev/null
diff="$(psql -X -tA -d tracker_b30_parity -c "select 'only before: ' || p.role || ' ' || d.what || ' ' || d.item from (select who, what, item from zz_parity where phase = 'before' except select who, what, item from zz_parity where phase = 'after') d join profiles p on p.id = d.who union all select 'only after: ' || p.role || ' ' || d.what || ' ' || d.item from (select who, what, item from zz_parity where phase = 'after' except select who, what, item from zz_parity where phase = 'before') d join profiles p on p.id = d.who")"
n="$(psql -X -tA -d tracker_b30_parity -c "select count(*) from zz_parity where phase = 'after'")"
roles="$(psql -X -tA -d tracker_b30_parity -c "select string_agg(distinct role, ', ') from profiles")"
if [ -n "$diff" ]; then echo "$diff"; echo "FAIL build 30 changed what someone can see or do"; exit 1; fi
echo "ok   parity: $n checks of what each person sees and can do are the same before and after ($roles)"
# 3. fresh database: build 30 first, then the older checks, then the build 30 checks
db=tracker_b30_fresh
psql -X -q -d postgres -c "drop database if exists $db" -c "create database $db" >/dev/null
for f in "$shared/supabase_shim.sql" "$permit/tests/tracker/tracker_structure.sql" "$shared/Permit-Setup.sql" "$shared/tests-shared/Permit-Module-Build10.sql" \
         "$shared/Permit-Forms.sql" "$here/../migration_build27.sql" "$shared/tests-shared/before.sql" "$shared/Permit-Module.sql" "$shared/Shared-Locations.sql" "$here/../migration_build28.sql"; do run $db "$f"; done
migrate $db
ids(){ sed -e 's/00000000f00/00000000e00/g' -e 's/0000000000a\([0-9]\)/0000000000d\1/g' "$1"; }
ids "$here/build27_sites.sql" > /tmp/b30_t1.sql; ids "$here/build28_site_home.sql" > /tmp/b30_t2.sql; ids "$here/build28_shared.sql" > /tmp/b30_t3.sql
out="$(psql -X -q -v ON_ERROR_STOP=1 -d $db -t -A -f /tmp/b30_t1.sql -f /tmp/b30_t2.sql -f /tmp/b30_t3.sql -f "$here/build30_roles.sql" 2>&1)" || { echo "$out"; exit 1; }
echo "$out" | grep 'RESULT|' | sed -E 's/^RESULT\|ok\|/ok   /; s/^RESULT\|FAIL\|/FAIL /'
n=$(echo "$out" | grep -c 'RESULT|'); bad=$(echo "$out" | grep -c 'RESULT|FAIL' || true)
echo "$((n - bad + 1)) passed, $bad failed"; [ "$bad" = 0 ]
