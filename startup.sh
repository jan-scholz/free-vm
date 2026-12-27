#!/bin/bash
# Runs as root on every boot of the VM; each step is safe to repeat.
set -eu

# setup.sh also runs this over SSH; don't overlap with the boot-time run.
exec 9>/run/free-vm-startup.lock
flock 9

if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile.tmp
  chmod 600 /swapfile.tmp
  mkswap /swapfile.tmp
  mv /swapfile.tmp /swapfile
fi
swapon --show=NAME --noheadings | grep -qx /swapfile || swapon /swapfile
grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab

# Cap container logs in case Docker is installed later.
if [ ! -f /etc/docker/daemon.json ]; then
  mkdir -p /etc/docker
  echo '{"log-driver":"json-file","log-opts":{"max-size":"10m","max-file":"3"}}' > /etc/docker/daemon.json
fi

# Let the non-root app container listen on 443 (it uses the host network).
echo 'net.ipv4.ip_unprivileged_port_start=443' > /etc/sysctl.d/90-web.conf
sysctl -q -p /etc/sysctl.d/90-web.conf

if ! command -v docker >/dev/null; then
  apt-get -o DPkg::Lock::Timeout=300 update
  DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 install -y docker.io docker-cli
fi
