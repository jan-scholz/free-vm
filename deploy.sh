#!/bin/bash
# Builds the image here, copies it to the VM over SSH and restarts the container.
set -euo pipefail
cd "$(dirname "$0")"

docker build --platform linux/amd64 -t highscore .
docker save highscore | gzip | ./ssh.sh --quiet --command='gunzip | sudo docker load'
./ssh.sh --quiet --command='sudo bash -s' <<'REMOTE'
set -eu
# Self-signed placeholder (Cloudflare SSL mode "Full"). Replace both files with a
# Cloudflare origin certificate to use "Full (strict)".
if [ ! -f /etc/certs/origin.pem ]; then
  mkdir -p /etc/certs
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj /CN=origin \
    -keyout /etc/certs/origin.key -out /etc/certs/origin.pem 2>/dev/null
fi
chown 10001 /etc/certs/origin.key /etc/certs/origin.pem
chmod 600 /etc/certs/origin.key

docker rm -f highscore >/dev/null 2>&1 || true
docker run -d --name highscore --restart unless-stopped --network=host \
  -v appdata:/data -v /etc/certs:/certs:ro highscore
docker image prune -f >/dev/null

for _ in $(seq 30); do
  if curl -gksf https://[::1]/api/scores >/dev/null; then echo "App is up"; exit 0; fi
  sleep 2
done
docker logs --tail 30 highscore >&2
exit 1
REMOTE
