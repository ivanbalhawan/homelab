#!/usr/bin/env bash
# Link this host's quadlets into ~/.config/containers/systemd and reload systemd.
#
#   ./install.sh            # uses hosts/$(hostname)
#   ./install.sh <host>     # explicit host file
#   ./install.sh -n [host]  # dry run: show what would change
#
# Every file in services/<name>/ is linked, except *.example and README*.
# Symlinks into this repo that are no longer listed for the host are removed.
# Services are not started or restarted; do that yourself with systemctl --user.
set -euo pipefail

DRY=0
if [[ ${1:-} == -n ]]; then DRY=1; shift; fi

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
HOST=${1:-$(hostname)}
HOSTFILE="$REPO/hosts/$HOST"
TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/containers/systemd"

[[ -f $HOSTFILE ]] || { echo "no host file: $HOSTFILE" >&2; exit 1; }

run() { if ((DRY)); then echo "+ $*"; else "$@"; fi; }

declare -A want=()
while read -r svc; do
  svc=${svc%%#*}; svc=${svc//[[:space:]]/}
  [[ -z $svc ]] && continue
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

# Remind about missing env files referenced by linked units.
for name in "${!want[@]}"; do
  grep -ho '^EnvironmentFile=-\?%h/[^[:space:]]*' "${want[$name]}" 2>/dev/null |
    sed -E 's/^EnvironmentFile=-?%h/'"${HOME//\//\\/}"'/' |
    while read -r env; do
      [[ -f $env ]] || echo "warning: $name expects $env (see services/*/*.example)" >&2
    done
done
