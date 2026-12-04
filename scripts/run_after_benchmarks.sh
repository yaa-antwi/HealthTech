#!/usr/bin/env bash
set -Eeuo pipefail

# Run from the HealthTech project root.
RESULTS="logs/after_performance_measurements.csv"
DETAILS="logs/after_performance_runs"
mkdir -p "$DETAILS"

for required in \
  sql/benchmarks/after/q1_specialty_workload.sql \
  sql/benchmarks/after/q2_diagnosis_procedure_pairs.sql \
  sql/benchmarks/after/q3_readmission_by_specialty.sql \
  sql/benchmarks/after/q4_revenue_by_specialty_month.sql
do
  [[ -e "$required" ]] || {
    echo "Missing required project file: $required"
    exit 1
  }
done

db_exists() {
  sudo docker compose exec -T db psql -X -At \
    -U healthtech -d postgres \
    -c "SELECT 1 FROM pg_database WHERE datname = '$1'" |
    grep -q '^1$'
}

echo "Checking existing isolated test databases..."
for db in healthtech_default healthtech_3x; do
  if ! db_exists "$db"; then
    echo "STOP: expected test database $db does not exist."
    exit 1
  fi
done
echo "Both test databases exist. Reusing them."

prepare_database() {
  local db="$1"

  echo
  echo "Checking reporting data in $db..."

  local row_count
  row_count=$(sudo docker compose exec -T db psql -X -At \
    -U healthtech -d "$db" \
    -c "SELECT count(*) FROM reporting.fact_encounter;")

  if [[ "$row_count" =~ ^[0-9]+$ ]] && (( row_count > 0)); then
    echo "Reporting fact contains $row_count encounters in $db."
  else
    echo "STOP: reporting.fact_encounter is empty or unavailable in $db."
    echo "Prepare and refresh $db first, then rerun this benchmark script."
    exit 1
  fi
}

prepare_database healthtech_default
prepare_database healthtech_3x

echo
echo "Preparing measurement results..."
printf 'sql_file,scale,cold_ms,warm_runs_ms,median_warm_ms,p95_warm_ms,worst_warm_ms\n' > "$RESULTS"

wait_for_database() {
  local db="$1"
  for attempt in $(seq 1 60); do
    if sudo docker compose exec -T db \
      pg_isready -U healthtech -d "$db" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  echo "Database did not become ready: $db"
  return 1
}

run_query() {
  local db="$1"
  local sql_file="$2"
  local log_file="$3"
  local output
  local elapsed

  output=$(
    { printf '\\timing on\n'; cat "$sql_file"; } |
      sudo docker compose exec -T db psql -X -q \
        -v ON_ERROR_STOP=1 -U healthtech -d "$db" 2>&1
  ) || {
    printf '%s\n' "$output" > "$log_file"
    echo "Query failed. See $log_file"
    return 1
  }

  printf '%s\n' "$output" > "$log_file"

  elapsed=$(printf '%s\n' "$output" |
    sed -nE 's/^Time: ([0-9.]+) ms.*/\1/p' |
    tail -n 1)

  if [[ -z "$elapsed" ]]; then
    echo "Could not extract query timing. See $log_file"
    return 1
  fi

  printf '%s' "$elapsed"
}

measure_query() {
  local db="$1"
  local scale="$2"
  local sql_file="$3"
  local label
  local cold
  local elapsed
  local warm=()
  local sorted=()
  local warm_csv
  local median
  local worst

  label="$(basename "$sql_file" .sql)"
  echo
  echo "Measuring $label at $scale ($db)..."

  cold=$(run_query "$db" "$sql_file" \
    "$DETAILS/${scale}_${label}_cold.txt")

  echo "Cold run: ${cold} ms"

  for run in 1 2 3; do
    elapsed=$(run_query "$db" "$sql_file" \
      "$DETAILS/${scale}_${label}_warm_${run}.txt")
    warm+=("$elapsed")
    echo "Warm run $run: ${elapsed} ms"
  done

  mapfile -t sorted < <(printf '%s\n' "${warm[@]}" | sort -n)

  median="${sorted[1]}"
  worst="${sorted[2]}"
  warm_csv=$(IFS=,; echo "${warm[*]}")

  printf '"%s","%s",%s,"%s",%s,%s,%s\n' \
    "$sql_file" "$scale" "$cold" "$warm_csv" \
    "$median" "$worst" "$worst" >> "$RESULTS"

  echo "Median warm: ${median} ms"
}

queries=(
  sql/benchmarks/after/q1_specialty_workload.sql
  sql/benchmarks/after/q2_diagnosis_procedure_pairs.sql
  sql/benchmarks/after/q3_readmission_by_specialty.sql
  sql/benchmarks/after/q4_revenue_by_specialty_month.sql
)

echo "Restarting PostgreSQL for the default-scale cold cache measurement..."
sudo docker compose restart db >/dev/null
wait_for_database healthtech_default

for query in "${queries[@]}"; do
  measure_query healthtech_default default "$query"
done

echo "Restarting PostgreSQL for the 3x-scale cold cache measurement..."
sudo docker compose restart db >/dev/null
wait_for_database healthtech_3x

for query in "${queries[@]}"; do
  measure_query healthtech_3x 3x "$query"
done

echo
echo "ALL EIGHT PERFORMANCE MEASUREMENTS COMPLETED."
echo "Results: $RESULTS"
echo "Individual run outputs: $DETAILS/"
echo
cat "$RESULTS"
