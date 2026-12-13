# agentbox contributor guidance

- This repository is public and is cloned anonymously by the container. Never commit
  secrets, tokens, passwords, or migrated Hermes state. Units that need a secret
  read it from a local file and use a systemd condition so they start only
  after it is provisioned.
- Agent Screen manages its own TigerVNC/Xfce sessions. Keep provisioning
  headless and let Hermes choose the display and browser for each profile.
- Traefik exposes the built-in Hermes Webapp at `hermes.<base_domain>` on the
  tailnet. Keep the Webapp backend on loopback.
- Install apt packages and third-party repositories with cloud-init's `apt` and
  `packages` modules, not shell scripts. keyserver.ubuntu.com serves a stale
  Google key without its current signing subkeys, so keep Google's key inline.
- User-level setup belongs in chezmoi under `dotfiles/` (`.chezmoiroot`).
  Install scripts must be idempotent and safe to rerun from `chezmoi update`.
  Hermes installs the latest stable release; its weekly updater handles upgrades.
- Hermes' SSH terminal backend syncs `<remote $HOME>/.hermes` and downloads
  all of it on session cleanup. Never point a profile at a remote user whose
  `~/.hermes` holds a Hermes installation; it caused an 18 GB sync loop that
  saturated the host's disks.
- Let Hermes generate `hermes-gateway.service` (`hermes gateway install`); it
  embeds the managed runtime paths that change between Hermes releases.
- Under `set -euo pipefail`, do not truncate an endless stream with `| head`;
  the writer gets SIGPIPE and the script fails with status 141.
- Verify provisioning in a fresh container. Set `AGENTBOX_INSTANCE` to an
  unused name and run `just create`, `just wait`, and `just status`.
