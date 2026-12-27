#!/bin/bash
# Usage: vm.sh stop|start|destroy
set -euo pipefail
PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
[ -n "$PROJECT_ID" ] || { echo "No default project. Run: gcloud init" >&2; exit 1; }
echo "Project: $PROJECT_ID" >&2

REGION=${REGION:-us-central1}
ZONE=${ZONE:-$REGION-a}
VM=${VM:-free-vm}
gc() { gcloud --project="$PROJECT_ID" "$@"; }

# Delete a resource if it exists. A failed lookup (e.g. expired login) aborts.
remove() { # kind name [location flag]
  local kind=$1 name=$2
  shift 2
  local found
  found=$(gc compute $kind list --filter="name=$name" --format='value(name)')
  [ -z "$found" ] || gc compute $kind delete "$name" "$@" --quiet
}

case ${1:-} in
  stop)    gc compute instances stop "$VM" --zone="$ZONE" ;;
  start)   gc compute instances start "$VM" --zone="$ZONE" ;;
  destroy)
    echo "This permanently deletes $VM, its disk (including all scores), its address and network."
    read -r -p "Type the project ID to confirm: " answer || true
    [ "${answer:-}" = "$PROJECT_ID" ] || { echo "Aborted." >&2; exit 1; }
    remove instances "$VM" --zone="$ZONE"
    remove addresses "$VM-ipv6" --region="$REGION"
    remove firewall-rules "$VM-web-cloudflare"
    remove firewall-rules "$VM-ssh"
    remove "networks subnets" "$VM-subnet" --region="$REGION"
    remove networks "$VM-net"
    echo "Done. Now remove the DNS record and rules in Cloudflare."
    ;;
  *) echo "usage: $0 stop|start|destroy" >&2; exit 2 ;;
esac
