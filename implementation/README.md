# Implementation Guide

This directory turns the documented lab into a repeatable deployment procedure. It is written for the recorded topology:

| Host | Address | Component |
|---|---|---|
| Wazuh Manager | 10.0.2.6 | Wazuh server and custom rules |
| Linux endpoint | 10.0.2.7 | Apache/PHP lab site, Wazuh agent, Auditd |
| Windows endpoint | 10.0.2.8 | IIS/ASP.NET, Wazuh agent, Sysmon |

> **Important:** These are lab-specific addresses and paths from the project transcript. Confirm your current VM addresses, agent IDs, Wazuh version, and existing services before running anything. Do not copy this topology into a different lab unchanged.

## 1. Clone the repository

On the Wazuh Manager:

```bash
git clone https://github.com/sifatanwar-1812887642/Web-Shell-Attack-Detection-with-Wazuh.git
cd Web-Shell-Attack-Detection-with-Wazuh
```

## 2. Deploy custom rules on the Manager

The script copies the three project rule files into `/var/ossec/etc/rules/`, creates timestamped backups of files it replaces, runs the Wazuh analysis configuration test, and restarts the manager only if validation passes.

```bash
sudo bash implementation/scripts/install-manager-rules.sh
```

If validation fails, the script restores any files it replaced and exits without restarting the manager. Review the error and verify parent rule IDs/decoded fields against your installed Wazuh version before retrying.

## 3. Configure Windows endpoint telemetry

On the Windows endpoint:

1. Install IIS and verify the `W3SVC` service is running.
2. Install the Wazuh agent and confirm the endpoint is Active in the Wazuh dashboard.
3. Install Sysmon from Microsoft Sysinternals.
4. Apply the Sysmon configuration in `configs/webshell-sysmon.xml` using the Sysmon command documented by Microsoft.
5. Add the event-channel and FIM snippets from `configs/windows-fim-snippet.xml` to the existing Wazuh agent configuration. Merge them into existing sections; do not create duplicate `<syscheck>` or `<localfile>` blocks.
6. Restart the Wazuh agent from elevated PowerShell:

```powershell
Restart-Service WazuhSvc
Get-Service WazuhSvc
```

Use `docs/WINDOWS.md` for the full Windows-specific procedure. The IIS worker-process rule can match legitimate ASP.NET compilation; tune and monitor false positives.

## 4. Configure Linux endpoint telemetry

On Ubuntu endpoint `10.0.2.7`:

1. Confirm Apache, PHP, and the Wazuh agent are already installed.
2. Keep the lab site isolated at `127.0.0.1:8080` and its document root at `/var/www/webshell-lab`, as in the original lab.
3. Merge the FIM directory entry from `configs/linux-fim-snippet.xml` into the existing `<syscheck>` block in `/var/ossec/etc/ossec.conf`.
4. Install the Auditd execution rule:

```bash
sudo bash implementation/scripts/setup-linux-auditd.sh
```

5. Restart the Wazuh agent and confirm it reconnects to the Manager.

The Auditd script adds a dedicated rule file for execve by UID 33 (`www-data`). It does not configure Auditd network-connection monitoring.

## 5. Validate the deployment

On the Manager:

```bash
sudo bash implementation/scripts/validate-manager.sh
sudo tail -f /var/ossec/logs/alerts/alerts.json
```

Use only benign test files and harmless test activity as described in `docs/VALIDATION.md`. Expected custom rule IDs:

- Windows: 100600–100604
- Linux: 100610–100613

No functional web shell is required or included. A matching alert is a detection signal, not proof of compromise.

## 6. Rollback

- Manager rules: restore the timestamped backups from `/var/ossec/etc/rules/` and run `sudo /var/ossec/bin/wazuh-analysisd -t` before restarting the manager.
- Linux Auditd: remove `/etc/audit/rules.d/webshell-command-exec.rules`, then run `sudo augenrules --load`.
- Windows: remove only the project-specific FIM/event-channel entries you added, then restart the Wazuh agent. Restore your saved configuration backup if needed.

## Known limitations

- Parent SIDs (554, 550, 61603, 61605, 80700) and decoded fields can vary by Wazuh version and enabled integrations. Confirm them with `wazuh-logtest` and actual event samples before production use.
- Rule 100603 previously matched legitimate `vbc.exe` compilation spawned by IIS. This is a known false-positive/tuning requirement.
- Linux Auditd network-connection detection, SOAR automation, MISP enrichment, VirusTotal enrichment, quarantine, and Active Response were not completed in this project.
- These scripts are deployment helpers for the recorded lab, not a production hardening baseline.
