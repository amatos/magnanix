#!/usr/bin/env bats
# Tests for pkgs/unifi-he-tunnel.sh, with ssh and sops stubbed.

# `run !` (a command that must fail mid-test) needs bats 1.5
bats_require_minimum_version 1.5.0

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/unifi-he-tunnel.sh"
  stubs="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$stubs"
  export CALLS="$BATS_TEST_TMPDIR/calls"
  export SOPS_OUTPUT='HE_USER="user"
HE_KEY="key"
HE_TUNNEL_ID="123"'

  # ssh: record the remote command and what came in on stdin
  cat >"$stubs/ssh" <<EOF
#!$BASH
stdin=1
if [ "\$1" = -n ]; then stdin=; shift; fi
printf 'ssh %s :: %s\n' "\$1" "\$2" >>"\$CALLS"
if [ -n "\$stdin" ]; then sed 's/^/  stdin: /' >>"\$CALLS"; fi
EOF
  cat >"$stubs/sops" <<EOF
#!$BASH
printf 'sops %s SOPS_AGE_KEY_CMD=%s\n' "\$*" "\$SOPS_AGE_KEY_CMD" >>"\$CALLS"
[ -n "\${SOPS_FAIL:-}" ] && exit 1
printf '%s\n' "\$SOPS_OUTPUT"
EOF
  chmod +x "$stubs"/*
  export PATH="$stubs:$PATH"

  export HE_TUNNEL_FILES="$BATS_TEST_DIRNAME/unifi-he-tunnel"
  export HE_TUNNEL_SECRET="$BATS_TEST_TMPDIR/unifi.yaml"
  echo encrypted >"$HE_TUNNEL_SECRET"
  unset UNIFI_HOST SOPS_AGE_KEY_CMD
}

run_script() {
  run bash -euo pipefail "$SCRIPT" "$@"
}

@test "deploy copies the env, script and units, then starts the timer" {
  run_script deploy
  [ "$status" -eq 0 ]
  grep -qF "sops decrypt --extract [\"he_tunnel_env\"] $HE_TUNNEL_SECRET SOPS_AGE_KEY_CMD=yubikey-identities" "$CALLS"
  grep -qF "ssh root@unifi :: umask 077 && cat >/data/scripts/he-ipv6.env" "$CALLS"
  grep -qF '  stdin: HE_KEY="key"' "$CALLS"
  grep -qF "cat >/data/scripts/he-ipv6.sh && chmod 700" "$CALLS"
  grep -qF "cat >/etc/systemd/system/he-ipv6.service" "$CALLS"
  grep -qF "  stdin: EnvironmentFile=/data/scripts/he-ipv6.env" "$CALLS"
  grep -qF "cat >/etc/systemd/system/he-ipv6.timer" "$CALLS"
  grep -qF "systemctl enable he-ipv6.timer" "$CALLS"
}

@test "deploy is the default command and UNIFI_HOST picks the router" {
  UNIFI_HOST=admin@router run_script
  [ "$status" -eq 0 ]
  grep -qF "ssh admin@router :: mkdir -p /data/scripts" "$CALLS"
  run ! grep -q "root@unifi" "$CALLS"
}

@test "the deployed script holds no credentials" {
  run ! grep -Eq '^(HE_USER|HE_KEY|HE_TUNNEL_ID)=' "$HE_TUNNEL_FILES/he-ipv6.sh"
}

@test "deploy stops before ssh when the secret is missing" {
  rm "$HE_TUNNEL_SECRET"
  run_script deploy
  [ "$status" -ne 0 ]
  [[ $output == *"no secret at"* ]]
  run ! grep -q '^ssh' "$CALLS" 2>/dev/null
}

@test "deploy stops before ssh when decryption fails" {
  SOPS_FAIL=1 run_script deploy
  [ "$status" -ne 0 ]
  [[ $output == *"could not decrypt"* ]]
  run ! grep -q '^ssh' "$CALLS"
}

@test "deploy stops before ssh when a variable is missing from the secret" {
  SOPS_OUTPUT='HE_USER="user"
HE_KEY="key"' run_script deploy
  [ "$status" -ne 0 ]
  [[ $output == *"no HE_TUNNEL_ID"* ]]
  run ! grep -q '^ssh' "$CALLS"
}

@test "status runs on the router" {
  run_script status
  [ "$status" -eq 0 ]
  grep -qF "list-timers he-ipv6.timer" "$CALLS"
}

@test "an unknown command fails" {
  run_script frobnicate
  [ "$status" -ne 0 ]
  [[ $output == *"unknown command"* ]]
}
