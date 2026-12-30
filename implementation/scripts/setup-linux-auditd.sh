#!/usr/bin/env bash
set -Eeuo pipefail

RULE_FILE="/etc/audit/rules.d/webshell-command-exec.rules"
RULE='-a always,exit -F arch=b64 -S execve -F uid=33 -F key=webshell_command_exec'

if [[ $EUID -ne 0 ]]; then
  echo "Run with sudo: sudo ./implementation/scripts/setup-linux-auditd.sh" >&2
  exit 1
fi
if ! command -v auditctl >/dev/null 2>&1 || ! command -v augenrules >/dev/null 2>&1; then
  echo "Auditd tools not found. Install the auditd package first." >&2
  exit 1
fi

mkdir -p /etc/audit/rules.d
if [[ -e "$RULE_FILE" ]]; then
  cp -a "$RULE_FILE" "${RULE_FILE}.backup.$(date +%Y%m%d-%H%M%S)"
fi
printf '%s\n' "$RULE" > "$RULE_FILE"
chmod 640 "$RULE_FILE"

systemctl enable --now auditd
augenrules --load

echo "Auditd rule file installed: $RULE_FILE"
echo "Loaded rules containing the project key:"
auditctl -l | grep -F 'webshell_command_exec' || {
  echo "The rule was not shown by auditctl. Check auditd status and architecture support." >&2
  exit 1
}
