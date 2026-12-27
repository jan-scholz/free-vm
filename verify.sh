#!/bin/bash
# Checks that the live VM still has the free-tier settings.
set -euo pipefail
cd "$(dirname "$0")"
PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
[ -n "$PROJECT_ID" ] || { echo "No default project. Run: gcloud init" >&2; exit 1; }
echo "Project: $PROJECT_ID" >&2
REGION=${REGION:-us-central1}
ZONE=${ZONE:-$REGION-a}
VM=${VM:-free-vm}
gc() { gcloud --project="$PROJECT_ID" "$@"; }
vm() { gc compute instances describe "$VM" --zone="$ZONE" --format="value($1)"; }
fail=0
check() { echo "$1: $2"; [ "$2" = "$3" ] || { echo "  expected '$3'" >&2; fail=1; }; }

check machine "$(vm 'machineType.basename()')" e2-micro
check disk-type "$(gc compute disks describe "$VM" --zone="$ZONE" --format='value(type.basename())')" pd-standard
check disk-gb "$(gc compute disks describe "$VM" --zone="$ZONE" --format='value(sizeGb)')" 30
check stack-type "$(vm 'networkInterfaces[0].stackType')" IPV6_ONLY
check external-ipv4 "$(vm 'networkInterfaces[0].accessConfigs[0].natIP')" ""
exit $fail
