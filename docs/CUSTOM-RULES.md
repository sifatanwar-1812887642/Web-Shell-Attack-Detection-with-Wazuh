# Custom Wazuh Rules Reference

All rules in this lab are local custom rules. Keep them in separate files and avoid editing Wazuh built-in rules.

| Rule ID | File | Parent / condition | Purpose | Level | Status |
|---|---|---|---|---:|---|
| 100600 | webshell_rules.xml | SID 554 + IIS web-root script path | File created | 10 | Validated |
| 100601 | webshell_rules.xml | SID 550 + IIS web-root script path | File modified | 10 | Validated |
| 100602 | webshell_rules.xml | SID 100601 + changed-content regex | Content signature | 15 | Validated |
| 100603 | webshell_rules.xml | SID 61603 + parent w3wp.exe + DefaultAppPool | IIS child process | 12 | Validated |
| 100604 | webshell_rules.xml | SID 61605 + image w3wp.exe + DefaultAppPool user | IIS network connection | 12 | Validated |
| 100610 | linux_webshell_rules.xml | SID 554 + PHP lab path | PHP file created | 10 | Validated |
| 100611 | linux_webshell_rules.xml | SID 550 + PHP lab path | PHP file modified | 10 | Validated |
| 100612 | linux_webshell_rules.xml | SID 100611 + changed-content regex | Content signature | 15 | Validated |
| 100613 | linux_webshell_audit_rules.xml | SID 80700 + audit.key=webshell_command_exec | Web-server UID process execution | 12 | Alert observed |

All rules map to MITRE ATT&CK T1505.003. Parent SID availability and decoded field names depend on Wazuh version/configuration; validate with wazuh-logtest.

## Alert interpretation
- File alerts indicate changes to monitored script-like files.
- Content alerts indicate a matched string in captured changed content.
- IIS process/network alerts indicate activity in the IIS worker process context.
- Auditd alerts indicate execve activity by the web-server UID.
- None of these signals alone proves a web shell or successful compromise.
