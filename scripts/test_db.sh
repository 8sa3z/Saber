#!/usr/bin/env bash
# يشغّل اختبارات قاعدة البيانات (RLS والقواعد المالية) على Postgres محلي بمحاكاة Supabase.
# الاستخدام: PGURI="postgres://postgres@localhost:5432/postgres" scripts/test_db.sh
set -euo pipefail
cd "$(dirname "$0")/.."
PGURI=${PGURI:-postgres://postgres@localhost:5432/postgres}
DB=clinic_test_$$
psql "$PGURI" -q -c "create database $DB"
trap 'psql "$PGURI" -q -c "drop database if exists $DB"' EXIT
T="${PGURI%/*}/$DB"
psql "$T" -q -v ON_ERROR_STOP=1 -f supabase/tests/00_supabase_stub.sql
for m in supabase/migrations/*.sql; do psql "$T" -q -v ON_ERROR_STOP=1 -f "$m"; done
out=$(psql "$T" -q -o /dev/null -v ON_ERROR_STOP=1 -f supabase/tests/10_rls_phase1.sql 2>&1) || { echo "$out" | grep -E "FAIL|ERROR"; exit 1; }
echo "$out" | grep -oE "PASS.*"
echo "$(echo "$out" | grep -c 'PASS') tests passed"
