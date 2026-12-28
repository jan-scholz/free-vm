#!/bin/bash
# This month's charges for the project, per SKU, from the BigQuery billing export.
set -euo pipefail
PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
[ -n "$PROJECT_ID" ] || { echo "No default project. Run: gcloud init" >&2; exit 1; }
echo "Project: $PROJECT_ID" >&2

DATASET=${DATASET:-billing_export}
BILLING=$(gcloud billing projects describe "$PROJECT_ID" --format='value(billingAccountName.basename())')
[ -n "$BILLING" ] || { echo "No billing account is linked." >&2; exit 1; }
TABLE=gcp_billing_export_v1_${BILLING//-/_}
bqp() { bq --headless --project_id="$PROJECT_ID" "$@"; }

if ! bqp show "$DATASET.$TABLE" >/dev/null 2>&1; then
  bqp show "$DATASET" >/dev/null 2>&1 || bqp --location=US mk --dataset "$DATASET"
  cat <<MSG
No billing data yet. Turn the export on once (console only):
  https://console.cloud.google.com/billing/$BILLING/export
  BigQuery export > Standard usage cost > Enable
  project: $PROJECT_ID   dataset: $DATASET
If it is already on, wait: the first data takes a few hours.
MSG
  exit 1
fi

# The byte limit stops a query from ever becoming expensive.
result=$(bqp query --use_legacy_sql=false --maximum_bytes_billed=1000000000 --max_rows=100 "
WITH items AS (
  SELECT sku.description AS item, currency, cost,
         IFNULL((SELECT SUM(amount) FROM UNNEST(credits)), 0) AS credit
  FROM \`$PROJECT_ID.$DATASET.$TABLE\`
  WHERE project.id = '$PROJECT_ID'
    AND invoice.month = FORMAT_DATE('%Y%m', CURRENT_DATE('America/Los_Angeles'))
)
SELECT IFNULL(item, 'TOTAL') AS sku, ROUND(SUM(cost), 2) AS cost,
       ROUND(SUM(credit), 2) AS credits, ROUND(SUM(cost + credit), 2) AS net,
       ANY_VALUE(currency) AS currency
FROM items
GROUP BY ROLLUP(item)
ORDER BY item IS NULL, net DESC")
[ -z "$result" ] || echo "$result"
# Rows in the whole export table (all projects and months); reading this is free.
rows=$(bqp show --format=json "$DATASET.$TABLE" |
  uv run --no-project python -c 'import json,sys; print(json.load(sys.stdin)["numRows"])')
echo "$rows row(s) exported"
