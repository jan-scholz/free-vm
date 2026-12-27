#!/bin/bash
# Creates an IPv6-only free-tier VM. Safe to re-run: existing resources are left alone.
# Expects a billing account to be linked to the project already.
set -euo pipefail
cd "$(dirname "$0")"
PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
[ -n "$PROJECT_ID" ] || { echo "No default project. Run: gcloud init" >&2; exit 1; }
echo "Project: $PROJECT_ID" >&2

REGION=${REGION:-us-central1}        # free only in us-west1, us-central1, us-east1
ZONE=${ZONE:-$REGION-a}
VM=${VM:-free-vm}
NET=$VM-net
SUBNET=$VM-subnet
ADDR=$VM-ipv6
BUDGET=${BUDGET:-1CAD}
# https://www.cloudflare.com/ips-v6
CLOUDFLARE=2400:cb00::/32,2606:4700::/32,2803:f800::/32,2405:b500::/32,2405:8100::/32,2a06:98c0::/29,2c0f:f248::/32
gc() { gcloud --project="$PROJECT_ID" "$@"; }
have() { gc "$@" >/dev/null 2>&1; }

case $REGION in
  us-west1|us-central1|us-east1) ;;
  *) echo "$REGION is not a free-tier region" >&2; exit 1 ;;
esac

gc services enable compute.googleapis.com \
  billingbudgets.googleapis.com cloudbilling.googleapis.com

# Budget alert (emails only; it does not stop spending)
BILLING=$(gc billing projects describe "$PROJECT_ID" --format='value(billingAccountName.basename())')
if [ -z "$(gc billing budgets list --billing-account="$BILLING" --billing-project="$PROJECT_ID" \
      --filter="displayName=$PROJECT_ID-budget" --format='value(name)')" ]; then
  gc billing budgets create --billing-account="$BILLING" --billing-project="$PROJECT_ID" \
    --display-name="$PROJECT_ID-budget" --budget-amount="$BUDGET" \
    --filter-projects="projects/$PROJECT_ID" \
    --threshold-rule=percent=0.5 --threshold-rule=percent=1.0
fi

# Network with external IPv6 only
have compute networks describe "$NET" ||
  gc compute networks create "$NET" --subnet-mode=custom
have compute networks subnets describe "$SUBNET" --region="$REGION" ||
  gc compute networks subnets create "$SUBNET" --network="$NET" --region="$REGION" \
    --stack-type=IPV6_ONLY --ipv6-access-type=EXTERNAL

# Firewall: web from Cloudflare only (ssh.sh handles the SSH rule)
have compute firewall-rules describe "$VM-web-cloudflare" ||
  gc compute firewall-rules create "$VM-web-cloudflare" --network="$NET" \
    --allow=tcp:80,tcp:443 --source-ranges="$CLOUDFLARE"

# Reserved IPv6 address, so the DNS record survives stop/start and re-creation
have compute addresses describe "$ADDR" --region="$REGION" ||
  gc compute addresses create "$ADDR" --region="$REGION" --subnet="$SUBNET" \
    --ip-version=IPV6 --endpoint-type=VM
IP=$(gc compute addresses describe "$ADDR" --region="$REGION" --format='value(address)')

have compute instances describe "$VM" --zone="$ZONE" ||
  gc compute instances create "$VM" --zone="$ZONE" \
    --machine-type=e2-micro \
    --image-family=debian-13 --image-project=debian-cloud \
    --boot-disk-type=pd-standard --boot-disk-size=30GB \
    --network-interface="subnet=$SUBNET,stack-type=IPV6_ONLY,external-ipv6-address=$IP,external-ipv6-prefix-length=96" \
    --no-service-account --no-scopes \
    --metadata-from-file=startup-script=startup.sh

# Provision over SSH too, so changes to startup.sh reach an existing VM
gc compute instances add-metadata "$VM" --zone="$ZONE" --metadata-from-file=startup-script=startup.sh
for attempt in 1 2 3 4 5 6; do
  ./ssh.sh --quiet --command=true && break
  [ "$attempt" = 6 ] && { echo "Cannot SSH to $VM" >&2; exit 1; }
  sleep 10
done
./ssh.sh --quiet --command='sudo bash -s' < startup.sh

echo "Done. Cloudflare DNS: AAAA record -> $IP (proxied)"
echo "SSH: make ssh"
