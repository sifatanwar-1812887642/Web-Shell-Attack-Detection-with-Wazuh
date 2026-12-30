#!/usr/bin/env bash
set -Eeuo pipefail

# Run from the repository root on the Wazuh Manager.
RULE_DIR="/var/ossec/etc/rules"
FILES=(
  "configs/webshell_rules.xml"
  "configs/linux_webshell_rules.xml"
  "configs/linux_webshell_audit_rules.xml"
)
BACKUP_DIR="${RULE_DIR}/backup-webshell-$(date +%Y%m%d-%H%M%S)"
declare -a INSTALLED=()
declare -a BACKED_UP=()

rollback() {
  echo "Validation/deployment failed; restoring files changed by this run..." >&2
  for name in "${INSTALLED[@]}"; do
    rm -f "${RULE_DIR}/$name"
  done
  for name in "${BACKED_UP[@]}"; do
    if [[ -f "${BACKUP_DIR}/$name" ]]; then
      cp -a "${BACKUP_DIR}/$name" "${RULE_DIR}/$name"
    fi
  done
}

if [[ $EUID -ne 0 ]]; then
  echo "Run with sudo: sudo ./implementation/scripts/install-manager-rules.sh" >&2
  exit 1
fi
if [[ ! -x /var/ossec/bin/wazuh-analysisd || ! -d "$RULE_DIR" ]]; then
  echo "This does not look like a Wazuh Manager installation (/var/ossec)." >&2
  exit 1
fi
for file in "${FILES[@]}"; do
  if [[ ! -f "$file" ]]; then
    echo "Missing repository file: $file (run this script from the repository root)." >&2
    exit 1
  fi
done

mkdir -p "$BACKUP_DIR"
for source in "${FILES[@]}"; do
  name="$(basename "$source")"
  if [[ -e "${RULE_DIR}/$name" ]]; then
    cp -a "${RULE_DIR}/$name" "${BACKUP_DIR}/$name"
    BACKED_UP+=("$name")
  fi
  cp "$source" "${RULE_DIR}/$name"
  chown wazuh:wazuh "${RULE_DIR}/$name" 2>/dev/null || true
  chmod 640 "${RULE_DIR}/$name"
  INSTALLED+=("$name")
done

if ! /var/ossec/bin/wazuh-analysisd -t; then
  rollback
  echo "Rule validation failed. Backups (if any): $BACKUP_DIR" >&2
  exit 1
fi

if ! systemctl restart wazuh-manager; then
  rollback
  systemctl restart wazuh-manager || true
  echo "Manager restart failed; attempted to restore previous rule files." >&2
  exit 1
fi

if ! systemctl is-active --quiet wazuh-manager; then
  rollback
  systemctl restart wazuh-manager || true
  echo "Manager is not active after restart; attempted rollback." >&2
  exit 1
fi

echo "Custom rules deployed and Wazuh Manager is active."
echo "Backup directory: $BACKUP_DIR"
echo "Next: run implementation/scripts/validate-manager.sh"
