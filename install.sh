#!/usr/bin/env bash
# Link this host's quadlets into ~/.config/containers/systemd and reload systemd.
#
#   ./install.sh            # uses hosts/$(hostname)
#   ./install.sh <host>     # explicit host file
#   ./install.sh -n [host]  # dry run: show what would change
#
# Every file in services/<name>/ is linked, except *.example and README*.
# Symlinks into this repo that are no longer listed for the host are removed.
#
# Host lines of the form `system:<name>` are rootful services from system/<name>/:
# their quadlet files are copied (not linked, so root never reads a user-editable file)
# into /etc/containers/systemd with sudo, and system/<name>/setup.sh, if present, is run
# as root for host prerequisites (udev, firewall, ...). Installed names are recorded in
# /etc/containers/systemd/.homelab-managed so dropped services get removed.
#
# Services are not started or restarted; do that yourself with systemctl [--user].
set -euo pipefail

DRY=0
if [[ ${1:-} == -n ]]; then DRY=1; shift; fi

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
HOST=${1:-$(hostname)}
HOSTFILE="$REPO/hosts/$HOST"
TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/containers/systemd"

[[ -f $HOSTFILE ]] || { echo "no host file: $HOSTFILE" >&2; exit 1; }

run() { if ((DRY)); then echo "+ $*"; else "$@"; fi; }

SYS_TARGET=/etc/containers/systemd
SYS_MANIFEST=$SYS_TARGET/.homelab-managed
QUADLET_RE='\.(container|volume|network|pod|kube|image|build)$'

declare -A want=() syswant=()
syssetup=()
while read -r svc; do
  svc=${svc%%#*}; svc=${svc//[[:space:]]/}
  [[ -z $svc ]] && continue
  if [[ $svc == system:* ]]; then
    svc=${svc#system:}
    dir="$REPO/system/$svc"
    [[ -d $dir ]] || { echo "unknown system service '$svc' in $HOSTFILE" >&2; exit 1; }
    for f in "$dir"/*; do
      name=$(basename "$f")
      [[ -f $f && $name =~ $QUADLET_RE ]] && syswant[$name]=$f
    done
    [[ -x $dir/setup.sh ]] && syssetup+=("$dir/setup.sh")
    continue
  fi
  dir="$REPO/services/$svc"
  [[ -d $dir ]] || { echo "unknown service '$svc' in $HOSTFILE" >&2; exit 1; }
  for f in "$dir"/*; do
    name=$(basename "$f")
    [[ $name == *.example || $name == README* ]] && continue
    want[$name]=$f
  done
done < "$HOSTFILE"

run mkdir -p "$TARGET"

# Remove stale links that point into this repo.
for link in "$TARGET"/*; do
  [[ -L $link ]] || continue
  dest=$(readlink "$link")
  [[ $dest == "$REPO"/* ]] || continue
  name=$(basename "$link")
  if [[ -z ${want[$name]:-} ]]; then
    echo "remove $name"
    run rm "$link"
  fi
done

# Create/refresh links. Refuse to clobber real files.
for name in "${!want[@]}"; do
  src=${want[$name]}
  dst="$TARGET/$name"
  if [[ -e $dst && ! -L $dst ]]; then
    echo "skip $name: $dst is a regular file (move it away first)" >&2
    continue
  fi
  if [[ $(readlink "$dst" 2>/dev/null) != "$src" ]]; then
    echo "link $name"
    run ln -sfn "$src" "$dst"
  fi
done

run systemctl --user daemon-reload

# Rootful tier. Only touches sudo if a system service is listed or was installed before.
if ((${#syswant[@]})) || sudo test -s "$SYS_MANIFEST" 2>/dev/null; then
  sys_changed=0
  while read -r name; do
    [[ -z $name || -n ${syswant[$name]:-} ]] && continue
    echo "remove system $name"
    run sudo rm -f "$SYS_TARGET/$name"
    sys_changed=1
  done < <(sudo cat "$SYS_MANIFEST" 2>/dev/null || true)

  run sudo mkdir -p "$SYS_TARGET"
  for name in "${!syswant[@]}"; do
    src=${syswant[$name]}
    if ! sudo cmp -s "$src" "$SYS_TARGET/$name"; then
      echo "copy system $name"
      run sudo install -m 0644 -o root -g root "$src" "$SYS_TARGET/$name"
      sys_changed=1
    fi
  done
  if ((DRY)); then
    echo "+ write $SYS_MANIFEST: ${!syswant[*]}"
  else
    for name in "${!syswant[@]}"; do echo "$name"; done | sort | sudo tee "$SYS_MANIFEST" >/dev/null
  fi

  for setup in "${syssetup[@]}"; do run sudo "$setup"; done
  ((sys_changed)) && run sudo systemctl daemon-reload
fi

# Remind about missing env files referenced by linked units.
for name in "${!want[@]}"; do
  { grep -ho '^EnvironmentFile=-\?%h/[^[:space:]]*' "${want[$name]}" 2>/dev/null || true; } |
    sed -E 's/^EnvironmentFile=-?%h/'"${HOME//\//\\/}"'/' |
    while read -r env; do
      [[ -f $env ]] || echo "warning: $name expects $env (see services/*/*.example)" >&2
    done
done
