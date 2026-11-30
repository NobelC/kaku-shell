#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PASS=0
FAIL=0

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

MOCK_BIN="$TMP_ROOT/bin"
FAKE_HOME="$TMP_ROOT/home/tester"
mkdir -p "$MOCK_BIN" "$FAKE_HOME/.local/state/quickshell"

# Lightweight mocks to isolate network, firewall, systemd, and sudo
cat << 'MOCK' > "$MOCK_BIN/nmcli"
#!/usr/bin/env bash
exit 0
MOCK

cat << 'MOCK' > "$MOCK_BIN/busctl"
#!/usr/bin/env bash
if [[ "$*" == *"getZones"* ]]; then
  echo 'as 3 "trust-high" "trust-med" "trust-low"'
  exit 0
fi
exit 1
MOCK

cat << 'MOCK' > "$MOCK_BIN/firewall-cmd"
#!/usr/bin/env bash
case "${1:-}" in
  --get-zones) echo "trust-high trust-med trust-low" ;;
  --get-zone-of-interface=*) echo "trust-low" ;;
  *) exit 0 ;;
esac
MOCK

cat << 'MOCK' > "$MOCK_BIN/systemctl"
#!/usr/bin/env bash
case "${1:-}" in
  is-active) echo "inactive"; exit 3 ;;
  *) exit 0 ;;
esac
MOCK

cat << 'MOCK' > "$MOCK_BIN/getent"
#!/usr/bin/env bash
if [[ "${1:-}" == "passwd" && "${2:-}" == "tester" ]]; then
  echo "tester:x:1000:1000::${FAKE_HOME}:/bin/bash"
  exit 0
fi
/usr/bin/getent "$@"
MOCK

cat << 'MOCK' > "$MOCK_BIN/sudo"
#!/usr/bin/env bash
if [[ "${1:-}" == "-n" ]]; then
  shift
fi
if [[ "${1:-}" == "-u" ]]; then
  shift 2
fi
exec "$@"
MOCK

chmod +x "$MOCK_BIN"/*

assert_ok() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then
    echo "  ✓ [test] $name"
    PASS=$((PASS + 1))
  else
    echo "  ✗ [test] $name (unexpected failure)" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_fail() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then
    echo "  ✗ [test] $name (expected failure, exited 0)" >&2
    FAIL=$((FAIL + 1))
  else
    echo "  ✓ [test] $name"
    PASS=$((PASS + 1))
  fi
}

assert_fail_msg() {
  local name="$1" expected="$2"; shift 2
  local out rc=0
  out="$("$@" 2>&1)" || rc=$?
  if (( rc != 0 )) && [[ "$out" == *"$expected"* ]]; then
    echo "  ✓ [test] $name"
    PASS=$((PASS + 1))
  else
    echo "  ✗ [test] $name (rc=$rc, output: ${out:-empty})" >&2
    FAIL=$((FAIL + 1))
  fi
}

# 1. net-trust-apply status without an active network writes a valid fallback JSON state
assert_ok "net-trust-apply status with no network" \
  env PATH="$MOCK_BIN:$PATH" FAKE_HOME="$FAKE_HOME" NET_TRUST_USER=tester \
  bash "$REPO_DIR/system/net-trust/net-trust-apply" status

if jq -e '.zone == "trust-low" and .profile == "low" and .connection == ""' \
  "$FAKE_HOME/.local/state/quickshell/net-trust.json" >/dev/null 2>&1; then
  echo "  ✓ [test] net-trust.json written with safe state (trust-low)"
  PASS=$((PASS + 1))
else
  echo "  ✗ [test] net-trust.json invalid or missing" >&2
  FAIL=$((FAIL + 1))
fi

# 2. net-trust-apply rejects invalid profile and enforces user guard
assert_fail "net-trust-apply rejects invalid profile" \
  env PATH="$MOCK_BIN:$PATH" FAKE_HOME="$FAKE_HOME" NET_TRUST_USER=tester \
  bash "$REPO_DIR/system/net-trust/net-trust-apply" set invalid-profile

assert_fail_msg "net-trust-apply aborts without NET_TRUST_USER/SUDO_USER" "NET_TRUST_USER" \
  env -u SUDO_USER -u NET_TRUST_USER PATH="$MOCK_BIN:$PATH" \
  bash "$REPO_DIR/system/net-trust/net-trust-apply" status

# 3. night-light and privacy-mode status initialize clean state
assert_ok "night-light status initializes clean state" \
  env HOME="$FAKE_HOME" XDG_STATE_HOME="$FAKE_HOME/.local/state" \
  bash "$REPO_DIR/scripts/night-light" status

assert_ok "privacy-mode status initializes clean state" \
  env HOME="$FAKE_HOME" XDG_STATE_HOME="$FAKE_HOME/.local/state" \
  bash "$REPO_DIR/scripts/privacy-mode" status

echo "-> Smoke tests: $PASS passed, $FAIL failed."
(( FAIL == 0 ))
