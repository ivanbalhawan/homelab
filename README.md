# homelab

Podman quadlets for all my machines. Each service is defined once and each host lists the ones it runs.

```
services/<name>/   quadlet files (.container, .volume, .network, ...) + *.example env templates
hosts/<hostname>   one service name per line (# comments allowed)
install.sh         symlinks this host's services into ~/.config/containers/systemd + daemon-reload
```

## Usage

```sh
./install.sh -n          # dry run for $(hostname)
./install.sh             # apply
./install.sh <host>      # use a specific host file
systemctl --user restart <service>   # install.sh never starts/restarts anything
```

Removing a service from a host file and re-running `install.sh` removes its links.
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
