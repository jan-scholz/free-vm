#!/bin/bash
# Lets your current IPv6 /64 reach port 22, then connects. Extra arguments go to gcloud.
# Re-run after changing networks or when your ISP rotates your prefix.
set -euo pipefail
cd "$(dirname "$0")"
PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
[ -n "$PROJECT_ID" ] || { echo "No default project. Run: gcloud init" >&2; exit 1; }
echo "Project: $PROJECT_ID" >&2
ZONE=${ZONE:-${REGION:-us-central1}-a}
VM=${VM:-free-vm}
gc() { gcloud --project="$PROJECT_ID" "$@"; }

# Read this Mac's address locally (no external lookup service)
IFACE=$(route -n get -inet6 default 2>/dev/null | awk '/interface:/ {print $2}')
MINE=$([ -n "$IFACE" ] && ifconfig "$IFACE" | awk '$1=="inet6" && $2 ~ /^[23]/ {print $2; exit}' || true)
[ -n "$MINE" ] || { echo "This machine has no public IPv6 address." >&2; exit 1; }
RANGE=$(uv run --no-project python -c 'import ipaddress,sys; print(ipaddress.ip_network(sys.argv[1]+"/64",strict=False))' "$MINE")

if gc compute firewall-rules describe "$VM-ssh" >/dev/null 2>&1; then
  [ "$(gc compute firewall-rules describe "$VM-ssh" --format='value(sourceRanges[0])')" = "$RANGE" ] ||
    gc compute firewall-rules update "$VM-ssh" --source-ranges="$RANGE"
else
  gc compute firewall-rules create "$VM-ssh" --network="$VM-net" --allow=tcp:22 --source-ranges="$RANGE"
fi
exec gcloud --project="$PROJECT_ID" compute ssh "$VM" --zone="$ZONE" "$@"
