# Web Shell Attack Detection with Wazuh

A defensive, cross-platform Wazuh lab documenting web-shell detection for Windows IIS and Linux Apache/PHP.

Based on the Wazuh guide: https://wazuh.com/blog/web-shell-attack-detection-with-wazuh/

## Lab architecture

| Component | Address / ID | Role |
|---|---|---|
| Wazuh Manager | `10.0.2.6` | Central analysis and alerting |
| Windows victim | `10.0.2.8`, Agent `004` | IIS, ASP.NET, Sysmon |
| Ubuntu target | `10.0.2.7`, Agent `003` | Apache, PHP, Auditd |

The Ubuntu VM already hosted MISP and n8n. The lab website was isolated on `127.0.0.1:8080` to avoid disturbing existing services. A temporary health-check server on the manager used port `8088`.

## Custom detection rules

| Rule ID | Platform | Detection | Level |
|---|---|---|---:|
| `100600` | Windows | IIS web-root script creation | 10 |
| `100601` | Windows | IIS web-root script modification | 10 |
| `100602` | Windows | Web-shell-like content signature | 15 |
| `100603` | Windows | Child process spawned by IIS worker `w3wp.exe` | 12 |
| `100604` | Windows | Network connection initiated by IIS worker | 12 |
| `100610` | Linux | PHP file creation in lab web root | 10 |
| `100611` | Linux | PHP file modification in lab web root | 10 |
| `100612` | Linux | PHP content signature in changed content | 15 |
| `100613` | Linux | Auditd process execution by `www-data` (UID 33) | 12 |

The recorded tests used benign files, a harmless ASP.NET page, an internal HTTP health check, and `/usr/bin/true`. No functional web shell was deployed. Rule `100603` also matched legitimate ASP.NET compiler activity, demonstrating the need for tuning and analyst validation.

All detections are mapped to MITRE ATT&CK `T1505.003` (Web Shell) as a detection hypothesis; an alert is not proof of compromise.

## Documentation

- [Formal Lab Report](reports/WEB-SHELL-DETECTION-LAB-REPORT.md) — objectives, architecture, methodology, implementation, test results, limitations, and conclusion.

- [Step-by-step implementation walkthrough](docs/STEP-BY-STEP-IMPLEMENTATION.md) — setup order, commands, rule deployment, safe tests, expected alerts, and troubleshooting.

- [Implementation guide and deployment scripts](implementation/README.md)

- [Windows IIS + Sysmon setup](docs/WINDOWS.md)
- [Linux Apache/PHP + Auditd setup](docs/LINUX.md)
- [Custom rule reference](docs/CUSTOM-RULES.md)
- [Validation results and limitations](docs/VALIDATION.md)
- [Configuration files](configs/)

## Scope limitations

Linux Auditd network-connection detection was not completed in the recorded work. n8n automation, MISP enrichment, VirusTotal, incident reporting, quarantine, and Wazuh Active Response were deferred and are not represented as completed.

## References

- https://wazuh.com/blog/web-shell-attack-detection-with-wazuh/
- https://documentation.wazuh.com/
- https://learn.microsoft.com/sysinternals/downloads/sysmon
