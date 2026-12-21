#!/usr/bin/env bash
# msi-ec kernel module (akmod from COPR) + temperature-based Cooler Boost service.
# Run as root by install.sh; safe to re-run. Only for MSI laptops msi-ec supports.
set -euo pipefail
DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# put <src> <dst> <mode>: install if different; echo and return 0 when it changed.
put() {
  cmp -s "$1" "$2" && return 1
  echo "msi-coolerboost: install $2"
  install -D -m "$3" -o root -g root "$1" "$2"
}

# COPR with akmod-msi-ec; the in-tree msi_ec lacks newer EC firmware (e.g. 15CKEMS1.108).
put "$DIR/_copr_xabi08-MSI-EC.repo" /etc/yum.repos.d/_copr_xabi08-MSI-EC.repo 0644 || true

# rpm-ostree builds the akmod into the deployment (needs kernel-devel for that kernel). Takes effect on reboot.
if ! rpm-ostree status | grep -q 'LayeredPackages:.*\bakmod-msi-ec\b'; then
  echo "msi-coolerboost: layer akmod-msi-ec (reboot required)"
  rpm-ostree install -y akmod-msi-ec
fi

tmp=$(mktemp); echo msi_ec > "$tmp"
put "$tmp" /etc/modules-load.d/msi-ec.conf 0644 || true
rm -f "$tmp"

changed=0
put "$DIR/msi-coolerboost-auto" /usr/local/bin/msi-coolerboost-auto 0755 && changed=1
put "$DIR/msi-coolerboost.conf" /etc/msi-coolerboost.conf 0644 && changed=1
put "$DIR/msi-coolerboost.service" /etc/systemd/system/msi-coolerboost.service 0644 && changed=1

if ((changed)); then
  systemctl daemon-reload
  if systemctl is-active -q msi-coolerboost; then systemctl restart msi-coolerboost; fi
fi
systemctl is-enabled -q msi-coolerboost || systemctl enable msi-coolerboost
