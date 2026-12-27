#!/bin/bash
# Health and cost factors of the VM. Set SITE_URL (e.g. in local.mk) to check the public site.
set -uo pipefail
cd "$(dirname "$0")"
PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
[ -n "$PROJECT_ID" ] || { echo "No default project. Run: gcloud init" >&2; exit 1; }
REGION=${REGION:-us-central1}
ZONE=${ZONE:-$REGION-a}
VM=${VM:-free-vm}
gc() { gcloud --project="$PROJECT_ID" "$@"; }

section() { printf '\n== %s\n' "$1"; }
row() { printf '%-22s %s\n' "$1" "$2"; }

echo "Project: $PROJECT_ID"
state=$(gc compute instances describe "$VM" --zone="$ZONE" --format='value(status)') || exit 1

section "Reachability"
row "VM state" "$state"
if [ -n "${SITE_URL:-}" ]; then
  row "$SITE_URL" "$(curl -s -o /dev/null -m 15 -w 'HTTP %{http_code} in %{time_total}s' "$SITE_URL")"
else
  row "public site" "not checked (SITE_URL is not set)"
fi

section "Billable resources (free: one e2-micro, 30 GB pd-standard, no IPv4)"
echo "instances (name, type, state):"
gc compute instances list --format='value(name,machineType.basename(),status)' | sed 's/^/  /'
echo "disks (name, type, GB):"
gc compute disks list --format='value(name,type.basename(),sizeGb)' | sed 's/^/  /'
echo "reserved addresses (name, IP version, state):"
gc compute addresses list --format='value(name,ipVersion,status)' | sed 's/^/  /'
ipv4=$(gc compute instances list --format='value(networkInterfaces[].accessConfigs[].natIP)' | grep -c . )
row "VMs with public IPv4" "$ipv4"
row "snapshots" "$(gc compute snapshots list --format='value(name)' | grep -c .)"
row "custom images" "$(gc compute images list --no-standard-images --format='value(name)' | grep -c .)"

section "Traffic sent this month (first 1 GiB to the internet is free; Cloudflare may not count)"
TOKEN=$(gcloud auth print-access-token) PROJECT_ID=$PROJECT_ID \
  uv run --no-project python - <<'PY' || echo "  unavailable"
import json, os, urllib.parse, urllib.request
from datetime import datetime, timezone

now = datetime.now(timezone.utc)
start = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
params = {
    "filter": 'metric.type="compute.googleapis.com/instance/network/sent_bytes_count"',
    "interval.startTime": start.isoformat(),
    "interval.endTime": now.isoformat(),
    "aggregation.alignmentPeriod": "3600s",
    "aggregation.perSeriesAligner": "ALIGN_SUM",
}
base = f"https://monitoring.googleapis.com/v3/projects/{os.environ['PROJECT_ID']}/timeSeries?"
total, page = 0, ""
while True:
    url = base + urllib.parse.urlencode(params | ({"pageToken": page} if page else {}))
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {os.environ['TOKEN']}"})
    with urllib.request.urlopen(request, timeout=30) as response:
        data = json.load(response)
    total += sum(int(p["value"]["int64Value"]) for s in data.get("timeSeries", []) for p in s["points"])
    page = data.get("nextPageToken", "")
    if not page:
        break
print(f"  {total / 2**20:.1f} MiB (UTC month, all VMs, lags a few minutes)")
PY

section "Inside the VM"
if [ "$state" != RUNNING ]; then
  echo "  VM is not running"
else
  ./ssh.sh --quiet --command='sudo bash -s' 2>/dev/null <<'REMOTE' || echo "  SSH failed (needs IPv6; try: make ssh)"
row() { printf '%-22s %s\n' "$1" "$2"; }
row "uptime" "$(uptime -p)"
row "load (1/5/15 min)" "$(cut -d' ' -f1-3 /proc/loadavg)"
row "RAM used / total" "$(free -h | awk '/^Mem:/ {print $3 " / " $2 " (" $7 " available)"}')"
row "swap used / total" "$(free -h | awk '/^Swap:/ {print $3 " / " $2}')"
row "disk used / total" "$(df -h / | awk 'NR==2 {print $3 " / " $2 " (" $5 ")"}')"
row "app container" "$(docker inspect -f '{{.State.Status}}, {{.RestartCount}} restarts' highscore 2>/dev/null || echo missing)"
row "app API" "$(curl -gks -o /dev/null -m 10 -w 'HTTP %{http_code}' 'https://[::1]/api/scores')"
row "app data volume" "$(du -sh /var/lib/docker/volumes/appdata/_data 2>/dev/null | cut -f1)"
row "docker images" "$(docker system df --format '{{.Type}} {{.Size}}' | awk '/^Images/ {print $2}')"
row "container logs" "$(du -ch /var/lib/docker/containers/*/*.log* 2>/dev/null | tail -1 | cut -f1)"
REMOTE
fi

printf '\nActual charges: make bill\n'
