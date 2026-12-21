#!/usr/bin/env bash
# Host prerequisites for Wolf. Run as root by install.sh; safe to re-run.
set -euo pipefail
DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

# Virtual gamepad permissions; parks Wolf's virtual pads on seat9 so they don't drive the desktop.
if ! cmp -s "$DIR/85-wolf.rules" /etc/udev/rules.d/85-wolf.rules; then
  echo "wolf: install udev rules"
  install -m 0644 "$DIR/85-wolf.rules" /etc/udev/rules.d/85-wolf.rules
  udevadm control --reload-rules
  udevadm trigger
fi

mkdir -p /etc/wolf

# Wolf launches app containers through the system podman socket.
systemctl is-enabled -q podman.socket || systemctl enable --now podman.socket

# Moonlight ports in the default zone (LAN). Tailscale is already in the trusted zone.
if systemctl is-active -q firewalld; then
  changed=0
  for p in 47984/tcp 47989/tcp 48010/tcp 47999/udp 48100/udp 48200/udp; do
    if ! firewall-cmd -q --permanent --query-port="$p"; then
      firewall-cmd -q --permanent --add-port="$p"
      changed=1
    fi
  done
  if ((changed)); then echo "wolf: open firewall ports"; firewall-cmd -q --reload; fi
fi
