#!/usr/bin/env bash
# Installs the latest stable Hermes Agent once; `hermes update` owns upgrades.
set -euo pipefail

if [[ ! -x $HOME/.local/bin/hermes ]]; then
  curl -fsSL https://hermes-agent.nousresearch.com/install.sh |
    bash -s -- --skip-setup --non-interactive
fi

# Build the Webapp with the same local patches that the weekly updater keeps.
agent_dir=$HOME/.hermes/hermes-agent
build_args=(--build-only)
shopt -s nullglob
for patch in "$HOME"/.local/share/agentbox/patches/hermes-agent/*.patch; do
  if git -C "$agent_dir" apply --reverse --check "$patch" 2>/dev/null; then
    continue
  fi
  if ! git -C "$agent_dir" am --3way "$patch"; then
    git -C "$agent_dir" am --abort
    exit 1
  fi
  build_args=(--build-only --force-build)
done
"$HOME/.local/bin/hermes" webapp "${build_args[@]}"

# The gateway unit embeds Hermes' managed runtime paths, so Hermes generates
# it. It is enabled but not started so a new container does not connect to messaging
# platforms before its configuration is migrated.
"$HOME/.local/bin/hermes" gateway install --no-start-now --start-on-login --if-missing
