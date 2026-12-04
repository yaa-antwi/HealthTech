#!/usr/bin/env bash
# Run one transactional refresh.
# Usage: bash scripts/run_refresh.sh healthtech [READ COMMITTED|REPEATABLE READ]
set -u

database_name="${1:?Usage: $0 DBNAME [READ COMMITTED|REPEATABLE READ]}"
isolation_level="${2:-READ COMMITTED}"

case "$isolation_level" in
 "READ COMMITTED"|"REPEATABLE READ") ;;
 *) echo "Unsupported isolation level: $isolation_level" >&2; exit 2 ;;
esac

psql_cmd=(sudo docker compose exec -T db psql -X -P pager=off -U healthtech)
started_at_text="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

if refresh_output="$("${psql_cmd[@]}" -v ON_ERROR_STOP=1 -d "$database_name" <<SQL
BEGIN ISOLATION LEVEL $isolation_level;
SET LOCAL ROLE reporting_refresh;
SELECT reporting.refresh_reporting() AS encounters_loaded;
COMMIT;
SQL
2>&1)"; then
   printf '%s\n' "$refresh_output"
   echo "Refresh completed successfully."
   exit 0
else
   refresh_exit=$?
   printf '%s\n' "$refresh_output" >&2
   # The refresh transaction rolled back. Record the failure in a separate transaction
   # using the database owner, so the failure record survives the rollback.
   if ! printf "INSERT INTO reporting.refresh_run (started_at, finished_at, status, error_message) VALUES (:'started', now(), 'failed', left(:'message', 2000));\nUPDATE reporting.refresh_control SET last_status = 'failed', last_finished_at = now() WHERE control_id = 1;\n" \
     | "${psql_cmd[@]}" -v ON_ERROR_STOP=1 -d "$database_name" -v started="$started_at_text" -v message="$refresh_output"; then
       echo "WARNING: refresh failed and the failure log could not be written." >&2
   else
       echo "Refresh failed, rolled back, and was recorded in reporting.refresh_run." >&2
   fi
   exit "$refresh_exit"
fi
