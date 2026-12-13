instance := env_var_or_default("AGENTBOX_INSTANCE", "jarvis:agentbox")
image := env_var_or_default("AGENTBOX_IMAGE", "images:ubuntu/26.04/cloud")
cpus := env_var_or_default("AGENTBOX_CPUS", "12")
memory := env_var_or_default("AGENTBOX_MEMORY", "16GiB")
pool := env_var_or_default("AGENTBOX_POOL", "sdb-pool")
disk_size := env_var_or_default("AGENTBOX_DISK_SIZE", "100GiB")
timeout := env_var_or_default("AGENTBOX_TIMEOUT", "3600")
incus := env_var_or_default("INCUS", "incus")

default:
    @just --list

# Create and boot the container; cloud-init provisions it in place.
create:
    #!/usr/bin/env bash
    set -euo pipefail
    if {{ incus }} info "{{ instance }}" >/dev/null 2>&1; then
      printf '%s already exists; choose a different AGENTBOX_INSTANCE.\n' "{{ instance }}" >&2
      exit 1
    fi
    {{ incus }} init "{{ image }}" "{{ instance }}" \
      -c limits.cpu="{{ cpus }}" \
      -c limits.memory="{{ memory }}" \
      -c security.privileged=false \
      -c security.nesting=true \
      -c boot.autostart=true \
      -c cloud-init.user-data="$(cat cloud-init/user-data.yaml)" \
      -s "{{ pool }}" \
      -d root,size="{{ disk_size }}"
    {{ incus }} config device add "{{ instance }}" tun unix-char path=/dev/net/tun
    {{ incus }} start "{{ instance }}"

# Wait for cloud-init and report provisioning errors.
wait:
    #!/usr/bin/env bash
    set -euo pipefail
    deadline=$((SECONDS + {{ timeout }}))
    # Wait for the datasource to be discovered before asking cloud-init for
    # its result; immediately after start it can still report "not run".
    until {{ incus }} exec "{{ instance }}" -- sh -c \
      'test -f /run/cloud-init/instance-data.json' >/dev/null 2>&1; do
      ((SECONDS < deadline)) || { echo 'cloud-init did not initialize' >&2; exit 1; }
      sleep 2
    done
    timeout "$((deadline - SECONDS + 1))" {{ incus }} exec "{{ instance }}" -- \
      cloud-init status --wait --long

# Join the tailnet; pass the key with TS_AUTHKEY.
tailscale-up:
    #!/usr/bin/env bash
    set -euo pipefail
    : "${TS_AUTHKEY:?set TS_AUTHKEY to a Tailscale auth key}"
    {{ incus }} exec "{{ instance }}" --env TS_AUTHKEY="$TS_AUTHKEY" -- \
      sh -c 'tailscale up --auth-key="$TS_AUTHKEY" --hostname=agentbox'
    {{ incus }} exec "{{ instance }}" -- tailscale ip -4

# Show provisioning and service state.
status:
    {{ incus }} exec "{{ instance }}" -- sh -c '\
      cloud-init status --long; \
      id agent; \
      systemctl is-active tailscaled ssh.socket; \
      systemctl --failed --no-pager; \
      runuser -u agent -- env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user --no-pager --failed; \
      runuser -u agent -- env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user --no-pager --no-legend list-units "hermes-*" traefik.service openchamber.service personal-graph.service'

# Open a shell as agent.
shell:
    {{ incus }} exec "{{ instance }}" --user 1000 --group 1000 --cwd /home/agent \
      --env HOME=/home/agent --env XDG_RUNTIME_DIR=/run/user/1000 -- bash -l

# Attach to the container console.
console:
    {{ incus }} console "{{ instance }}"

# Delete the container if it exists.
delete:
    #!/usr/bin/env bash
    set -euo pipefail
    if ! info=$({{ incus }} info "{{ instance }}" 2>/dev/null); then
      exit
    fi
    if ! grep -qx 'Type: container' <<<"$info"; then
      printf 'Refusing to delete %s: it is not a container.\n' "{{ instance }}" >&2
      exit 1
    fi
    {{ incus }} stop "{{ instance }}" --force >/dev/null 2>&1 || true
    {{ incus }} delete "{{ instance }}"
