# homelab

Podman quadlets for all my machines. Each service is defined once and each host lists the ones it runs.

```
services/<name>/   quadlet files (.container, .volume, .network, ...) + *.example env templates
system/<name>/     rootful quadlets + optional setup.sh for host prerequisites
hosts/<hostname>   one service name per line, `system:<name>` for rootful (# comments allowed)
install.sh         symlinks this host's services into ~/.config/containers/systemd + daemon-reload,
                   copies system services into /etc/containers/systemd with sudo
```

## Usage

```sh
./install.sh -n          # dry run for $(hostname)
./install.sh             # apply
./install.sh <host>      # use a specific host file
systemctl --user restart <service>   # install.sh never starts/restarts anything
```

Removing a service from a host file and re-running `install.sh` removes its links (or, for
`system:` services, the copies it made).
Check what quadlet generates with `/usr/libexec/podman/quadlet -dryrun -user`.

## Secrets

Env files live outside the repo (e.g. `~/.config/omnivoice.env`) and `*.env` is gitignored.
Copy the matching `services/<name>/*.env.example` on a new machine.

## LLM stack

`llm-net` defines the `llm` podman network. `llama-server`, `searxng` and `open-webui` join it and
reach each other by container name. Open WebUI (`:3000`) talks to llama-server and uses SearXNG
(`127.0.0.1:8888`) for its `search_web` tool. In Open WebUI, set a model's Function Calling to
*Native* so the model calls the search tool itself. `searxng` and `open-webui` need their env files.

## Per-host differences

Prefer specifiers (`%h`) so one file works everywhere. Failing that, use a quadlet
drop-in (`<unit>.container.d/override.conf`) rather than forking the service.

## Rootful services

Some services need root (devices, udev, the system podman socket). They live in `system/<name>/`
and are listed as `system:<name>`. `install.sh` copies their quadlet files (not symlinks, so root
never runs a unit from a user-writable file) into `/etc/containers/systemd`, tracks them in
`/etc/containers/systemd/.homelab-managed`, and runs `system/<name>/setup.sh` as root. setup.sh
must be idempotent; its host changes (udev rules, firewall ports) are not undone on removal.
Manage these with `sudo systemctl ...`, not `--user`.

## Wolf

Moonlight game-streaming server ([Games On Whales](https://games-on-whales.github.io/wolf/stable/user/quickstart.html)).
`setup.sh` installs the `85-wolf.rules` udev rule, creates `/etc/wolf`, enables `podman.socket` and
opens the Moonlight ports in firewalld's default zone. `WOLF_RENDER_NODE` points at the RX 6700 on
msi-delta-15; check `ls -l /sys/class/drm/renderD*/device` on other hosts.
Pair: add the host by IP in Moonlight, then open the PIN link from `sudo journalctl -u wolf -f`
(replace `localhost` with the host IP).

## MSI Cooler Boost

msi-delta-15 only. The in-tree `msi_ec` rejects its EC firmware (`15CKEMS1.108`), so `setup.sh`
adds the [msi-ec](https://github.com/MControlSuite/msi-ec) COPR and layers `akmod-msi-ec`
(rpm-ostree builds it into the deployment; needs `kernel-devel` for that kernel, **reboot** after
the first run). It then installs `msi-coolerboost.service` (a plain systemd unit, not a quadlet),
its script into `/usr/local/bin` and `/etc/msi-coolerboost.conf`, and enables the service.
The service turns Cooler Boost on when the hotter of the EC's CPU/GPU temps hits `ON_TEMP` (85 °C)
and off at `OFF_TEMP` (70 °C). Edit the conf here, not in `/etc`, then re-run `install.sh`.
Removal is manual: disable the service, delete those files, `rpm-ostree uninstall akmod-msi-ec`.
