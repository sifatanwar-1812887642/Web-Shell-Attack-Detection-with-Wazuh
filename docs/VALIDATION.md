# Validation Results, False Positives, and Limitations

## Windows results

| Rule | Test | Recorded result |
|---|---|---|
| 100600 | Harmless .aspx file created in IIS web root | Level 10 alert; passed |
| 100601 | Harmless text appended to .aspx test file | Level 10 alert with hashes/content diff; passed |
| 100602 | WScript.Shell marker appended | Level 15 content-signature alert; passed |
| 100603 | ASP.NET first-request compilation | Sysmon Event ID 1; vbc.exe child of w3wp.exe; Level 12 alert |
| 100604 | IIS worker made internal HTTP request to 10.0.2.6:8088 | Sysmon Event ID 3 and Level 12 alert |

### False-positive finding
Rule 100603 matched vbc.exe because ASP.NET compiled the test page. This was legitimate application behavior. Production rules need tuning and context.

## Linux results

| Rule | Test | Recorded result |
|---|---|---|
| 100610 | Harmless PHP test file created | Level 10 FIM alert; passed |
| 100611 | Harmless text appended to PHP file | Level 10 alert; passed |
| 100612 | Harmless shell_exec marker appended | Level 15 content alert; passed |
| 100613 | execve by UID 33 tagged by Auditd | Level 12 alert for /usr/bin/true; observed |

The Auditd rule monitors execve calls by UID 33 on the recorded 64-bit architecture. Tune event volume before production use.

## Not validated / out of scope
- Linux Auditd network-connection detection was not demonstrated as completed.
- No functional web shell was deployed.
- n8n automation, MISP enrichment, VirusTotal, incident reporting, quarantine, and Wazuh Active Response were deferred.
- A successful benign rule-match test does not establish that an attack occurred.
