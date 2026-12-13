#!/usr/bin/env bash
# Builds a throwaway database like the live one (tracker structure + permit setup),
# runs migration_build27.sql twice, then the site rule tests.
# Needs a local Postgres (PGHOST/PGUSER as usual) and a checkout of the permit repo:
#   PERMIT=../ahcd_permit-system bash tests/run_build27_sql.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; permit="${PERMIT:-$here/../../ahcd_permit-system}"
db="${TEST_DB:-tracker_b27}"
psql -X -q -d postgres -c "drop database if exists $db" -c "create database $db" >/dev/null
P="psql -X -q -v ON_ERROR_STOP=1 -d $db"
for f in "$permit/tests/supabase_shim.sql" "$permit/tests/tracker/tracker_structure.sql" "$permit/Permit-Setup.sql" "$permit/Permit-Module.sql" "$permit/Permit-Forms.sql" "$here/../migration_build27.sql" "$here/../migration_build27.sql"; do
  PGOPTIONS="-c client_min_messages=warning" $P -f "$f" > /tmp/b27_sql.log 2>&1 || { cat /tmp/b27_sql.log; echo "FAILED: $f"; exit 1; }
done
grep -q MISSING /tmp/b27_sql.log && { echo "FAIL a self-check row says MISSING"; exit 1; }
out="$($P -t -A -f "$here/build27_sites.sql" 2>&1)" || { echo "$out"; exit 1; }
echo "$out" | grep 'RESULT|' | sed -E 's/^RESULT\|ok\|/ok   /; s/^RESULT\|FAIL\|/FAIL /'
n=$(echo "$out" | grep -c 'RESULT|'); bad=$(echo "$out" | grep -c 'RESULT|FAIL' || true)
echo "$((n - bad)) passed, $bad failed"; [ "$bad" = 0 ]
