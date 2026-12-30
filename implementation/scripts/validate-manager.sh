#!/usr/bin/env bash
set -u

echo "== Wazuh Manager service =="
if systemctl is-active --quiet wazuh-manager; then
  echo "PASS: wazuh-manager is active"
else
  echo "FAIL: wazuh-manager is not active"
fi

echo
echo "== Rule configuration syntax =="
if /var/ossec/bin/wazuh-analysisd -t; then
  echo "PASS: analysis configuration test"
else
  echo "FAIL: analysis configuration test"
fi

echo
echo "== Project rule files =="
for file in webshell_rules.xml linux_webshell_rules.xml linux_webshell_audit_rules.xml; do
  if [[ -s "/var/ossec/etc/rules/$file" ]]; then
    echo "FOUND: $file"
  else
    echo "MISSING: $file"
  fi
done

echo
echo "== Recent project alerts (if any) =="
if [[ -f /var/ossec/logs/alerts/alerts.json ]]; then
  grep -E '"id":"10060[0-4]"|"id":"10061[0-3]"' /var/ossec/logs/alerts/alerts.json | tail -n 20 || true
else
  echo "alerts.json not found"
fi

echo
echo "Note: no matching alert may simply mean no test event has been generated."
