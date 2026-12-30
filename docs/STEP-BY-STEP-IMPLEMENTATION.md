# Step-by-Step Implementation: Web Shell Detection with Wazuh

This document explains the order of work performed in the lab, what each step was for, how it was configured, and how the detection was tested. It is a record of the lab workflow, not a claim that every command has been freshly rerun.

## 1. Understand the lab topology

The project used three virtual machines:

| Machine | IP | Role | Wazuh Agent ID |
|---|---|---|---|
| Ubuntu | 10.0.2.6 | Wazuh Manager | — |
| Ubuntu | 10.0.2.7 | Apache/PHP endpoint, Auditd | 003 |
| Windows | 10.0.2.8 | IIS/ASP.NET endpoint, Sysmon | 004 |

The Ubuntu endpoint already hosted MISP and n8n. To avoid disrupting those services, the web-shell lab website was isolated on `127.0.0.1:8080`, using `/var/www/webshell-lab` as its document root. The Manager also temporarily hosted an internal health-check service on port 8088 for the Windows network-telemetry test.

**Before repeating the lab:** confirm your VM IPs, agent IDs, hostnames, Wazuh version, and existing services. Do not assume these old addresses match your current environment.

## 2. Check Wazuh connectivity first

On the Manager:

```bash
sudo systemctl status wazuh-manager
sudo /var/ossec/bin/agent_control -l
```

Confirm that the Windows and Linux agents appear as active. On each endpoint, check the Wazuh agent service:

Windows PowerShell (Run as Administrator):

```powershell
Get-Service WazuhSvc
```

Linux:

```bash
sudo systemctl status wazuh-agent
```

Do not proceed with detection testing until both endpoints are communicating with the Manager.

## 3. Prepare the Windows IIS endpoint

### 3.1 Enable IIS

On Windows 10.0.2.8, enable Internet Information Services from **Turn Windows features on or off**. Enable the IIS web server and management console components needed for the lab.

Verify from elevated PowerShell:

```powershell
Get-Service W3SVC, WAS
Import-Module WebAdministration
Get-Website
Test-NetConnection 127.0.0.1 -Port 80
```

The IIS default web root used by the project was:

```text
C:\inetpub\wwwroot
```

### 3.2 Add file-integrity monitoring

Back up the Wazuh agent configuration first. Open the existing agent configuration file:

```text
C:\Program Files (x86)\ossec-agent\ossec.conf
```

Inside the existing `<syscheck>` section, add the directory entry from [windows-fim-snippet.xml](../configs/windows-fim-snippet.xml):

```xml
<directories realtime="yes" check_all="yes" report_changes="yes">C:\inetpub\wwwroot</directories>
```

Do not add a second `<syscheck>` block. Save the file and restart the agent:

```powershell
Restart-Service WazuhSvc
Get-Service WazuhSvc
```

### 3.3 Install and configure Sysmon

Install Sysmon from the official Microsoft Sysinternals distribution. The project configuration is [webshell-sysmon.xml](../configs/webshell-sysmon.xml). It enables process creation telemetry and network connection telemetry for the lab.

Apply the configuration from an elevated terminal, using the Sysmon executable name/path that matches the version installed on your VM:

```powershell
Sysmon64.exe -accepteula -i .\configs\webshell-sysmon.xml
```

If Sysmon is already installed, update its configuration with:

```powershell
Sysmon64.exe -c .\configs\webshell-sysmon.xml
```

Copy the event-channel entry from [windows-agent-snippet.xml](../implementation/windows-agent-snippet.xml) into the top level of the existing Wazuh agent configuration:

```xml
<localfile>
  <location>Microsoft-Windows-Sysmon/Operational</location>
  <log_format>eventchannel</log_format>
</localfile>
```

Restart Wazuh agent and confirm Sysmon events are arriving at the Manager. The exact Sysmon binary name can differ (for example, `Sysmon.exe` on 32-bit installations).

## 4. Prepare the Linux Apache/PHP endpoint

### 4.1 Keep the lab website separate

The Ubuntu endpoint 10.0.2.7 already hosted MISP and n8n. The project did not repurpose their ports. It created a separate lab document root:

```bash
sudo mkdir -p /var/www/webshell-lab
```

The Apache virtual host used loopback address 127.0.0.1 and port 8080:

```apache
Listen 127.0.0.1:8080
<VirtualHost 127.0.0.1:8080>
    ServerName localhost
    DocumentRoot /var/www/webshell-lab
    <Directory /var/www/webshell-lab>
        Options -Indexes
        AllowOverride None
        Require local
    </Directory>
    ErrorLog ${APACHE_LOG_DIR}/webshell-lab-error.log
    CustomLog ${APACHE_LOG_DIR}/webshell-lab-access.log combined
</VirtualHost>
```

Save it as `/etc/apache2/sites-available/webshell-lab.conf`, then enable and validate it:

```bash
sudo a2ensite webshell-lab.conf
sudo apache2ctl configtest
sudo systemctl reload apache2
```

Create a harmless PHP page and test locally:

```bash
echo '<?php echo "PHP lab is working"; ?>' | sudo tee /var/www/webshell-lab/index.php
curl http://127.0.0.1:8080/index.php
```

Expected response:

```text
PHP lab is working
```

### 4.2 Add Linux file-integrity monitoring

Back up `/var/ossec/etc/ossec.conf`. Inside the existing `<syscheck>` block, add the line from [linux-fim-snippet.xml](../configs/linux-fim-snippet.xml):

```xml
<directories realtime="yes" check_all="yes" report_changes="yes">/var/www/webshell-lab</directories>
```

Do not create a duplicate `<syscheck>` section. Restart the Wazuh agent:

```bash
sudo systemctl restart wazuh-agent
sudo systemctl status wazuh-agent
```

## 5. Configure Linux Auditd process-execution monitoring

The project monitored process execution by the Apache/PHP service account, UID 33 (`www-data`). The Auditd rule is stored in [auditd-webshell-command-exec.rules](../configs/auditd-webshell-command-exec.rules):

```text
-a always,exit -F arch=b64 -S execve -F uid=33 -k webshell_command_exec
```

Install Auditd if it is not already present, then place the rule in a persistent rules file:

```bash
sudo apt-get update
sudo apt-get install -y auditd audispd-plugins
sudo cp configs/auditd-webshell-command-exec.rules /etc/audit/rules.d/webshell-command-exec.rules
sudo augenrules --load
sudo auditctl -l | grep webshell_command_exec
```

The project-specific helper script can also be used from the repository root:

```bash
sudo bash implementation/scripts/setup-linux-auditd.sh
```

The rule is architecture-specific (64-bit) and captures execve events for UID 33. Check the actual web-server service UID on a different distribution before reusing it.

## 6. Install the custom Wazuh detection rules

The project has three rule files:

- [webshell_rules.xml](../configs/webshell_rules.xml): Windows FIM, content signature, IIS process and network detections.
- [linux_webshell_rules.xml](../configs/linux_webshell_rules.xml): Linux PHP file creation, modification and content detections.
- [linux_webshell_audit_rules.xml](../configs/linux_webshell_audit_rules.xml): Auditd execution event detection.

Copy them to the Manager's local rules directory:

```bash
sudo cp configs/webshell_rules.xml /var/ossec/etc/rules/
sudo cp configs/linux_webshell_rules.xml /var/ossec/etc/rules/
sudo cp configs/linux_webshell_audit_rules.xml /var/ossec/etc/rules/
sudo chown wazuh:wazuh /var/ossec/etc/rules/*webshell*.xml
sudo chmod 640 /var/ossec/etc/rules/*webshell*.xml
```

Or run the repository helper from the repository root:

```bash
sudo bash implementation/scripts/install-manager-rules.sh
```

Validate before restarting:

```bash
sudo /var/ossec/bin/wazuh-analysisd -t
```

If validation succeeds, restart and check the service:

```bash
sudo systemctl restart wazuh-manager
sudo systemctl is-active wazuh-manager
```

**Version-sensitive items:** the rules depend on parent SIDs 554, 550, 61603, 61605, and 80700, plus decoded fields such as `changed_content`, `win.eventdata.parentImage`, and `audit.key`. Verify these against actual decoded events on your Wazuh version using `wazuh-logtest`. A successful XML syntax test alone does not prove that a rule matches the intended event.

## 7. Understand the nine custom detections

| Rule ID | What it detects | Level |
|---|---|---:|
| 100600 | Script file created under IIS web root | 10 |
| 100601 | Script file modified under IIS web root | 10 |
| 100602 | Suspicious command-execution string in changed IIS file content | 15 |
| 100603 | Child process created by IIS worker process | 12 |
| 100604 | Network connection initiated by IIS worker process | 12 |
| 100610 | PHP file created under Linux lab web root | 10 |
| 100611 | PHP file modified under Linux lab web root | 10 |
| 100612 | Suspicious PHP command-execution string in changed content | 15 |
| 100613 | Auditd execve event tagged for web-server UID 33 | 12 |

All rules carry MITRE ATT&CK technique T1505.003 (Web Shell). The mapping describes the detection use case; it does not mean a web shell was confirmed.

## 8. Run safe validation tests

The tests below use harmless files and commands. They do not install or run a functional web shell.

### 8.1 Windows FIM and content tests

On Windows, from elevated PowerShell:

```powershell
Set-Content -Path C:\inetpub\wwwroot\wazuh-webshell-test.aspx -Value '<%@ Page Language="C#" %><html><body>Wazuh lab test</body></html>'
Add-Content -Path C:\inetpub\wwwroot\wazuh-webshell-test.aspx -Value '<!-- benign change for FIM validation -->'
Add-Content -Path C:\inetpub\wwwroot\wazuh-webshell-test.aspx -Value '<!-- WScript.Shell marker for signature matching only; not executable code -->'
```

Expected observations from the recorded lab:

- Rule 100600: file creation alert.
- Rule 100601: file modification alert.
- Rule 100602: content-signature alert when the changed-content decoder field is available.

Remove the test file after collecting evidence:

```powershell
Remove-Item C:\inetpub\wwwroot\wazuh-webshell-test.aspx
```

### 8.2 Windows IIS process and network telemetry

The recorded process test was generated by ASP.NET's first-request compilation. Sysmon Event ID 1 showed `vbc.exe` as a child process of `w3wp.exe`, matching rule 100603. This is legitimate compilation activity and was documented as a false-positive/tuning finding, not as a successful attack.

For rule 100604, the recorded lab generated a network connection from the IIS worker process to the internal Manager health-check listener at `10.0.2.6:8088`. This was a telemetry test, not malicious traffic. Recreate it only if you have deliberately configured and verified that temporary listener; do not assume port 8088 is currently running.

### 8.3 Linux FIM and content tests

On Ubuntu:

```bash
echo '<?php echo "FIM test"; ?>' | sudo tee /var/www/webshell-lab/wazuh-test.php
echo '<?php // harmless file modification test ?>' | sudo tee -a /var/www/webshell-lab/wazuh-test.php
echo '<?php // shell_exec marker used only as plain-text detection test ?>' | sudo tee -a /var/www/webshell-lab/wazuh-test.php
```

Expected observations from the recorded lab:

- Rule 100610: PHP file creation alert.
- Rule 100611: PHP file modification alert.
- Rule 100612: content-signature alert, provided the changed-content field is decoded.

Remove the test file:

```bash
sudo rm -f /var/www/webshell-lab/wazuh-test.php
```

### 8.4 Linux Auditd test

Generate a harmless process execution as UID 33:

```bash
sudo -u www-data /usr/bin/true
sudo ausearch -k webshell_command_exec -i
```

Expected observation: an Auditd event with key `webshell_command_exec` and executable `/usr/bin/true`. The custom Wazuh rule 100613 was observed matching this event in the recorded lab.

## 9. Verify alerts on the Manager

Watch alerts live:

```bash
sudo tail -f /var/ossec/logs/alerts/alerts.json
```

Filter the project rule IDs:

```bash
sudo grep -E '"id":"10060[0-4]"|"id":"10061[0-3]"' /var/ossec/logs/alerts/alerts.json | tail -n 30
```

The helper check is:

```bash
sudo bash implementation/scripts/validate-manager.sh
```

If no alert appears, check the endpoint agent status, FIM configuration, Sysmon Operational channel, Auditd event, manager rule syntax, parent SID, and decoded field names. Use `wazuh-logtest` with the raw event to debug rule matching.

## 10. What was completed and what was not

### Completed in the recorded lab

- Windows IIS endpoint configured for the test scenario.
- Windows Wazuh FIM and Sysmon telemetry collected.
- Linux Apache/PHP lab site isolated on loopback port 8080.
- Linux Wazuh FIM configured for the lab web root.
- Auditd execve monitoring for UID 33 configured.
- Nine custom Wazuh rules created and benign test events generated.
- Windows IIS compiler false positive identified and documented.

### Not completed / not validated

- Linux Auditd network-connection detection.
- A functional web shell deployment (intentionally not used).
- n8n SOAR automation, MISP enrichment, VirusTotal enrichment, incident reporting, quarantine, or Wazuh Active Response.
- Production tuning and broad coverage testing.

## 11. Troubleshooting checklist

| Symptom | What to inspect |
|---|---|
| Agent not active | Agent service, Manager address, network reachability, agent logs |
| FIM alert absent | Existing syscheck section, monitored path, agent restart, FIM logs |
| Sysmon rule absent | Sysmon service, Operational event channel, Wazuh eventchannel localfile |
| Auditd event absent | Auditd service, loaded rule, UID value, architecture and `ausearch` |
| Rule file fails validation | XML syntax, duplicate IDs, invalid fields or unsupported rule options |
| Raw event exists but custom rule does not match | Parent SID, decoder name, field names and regex; test with `wazuh-logtest` |
| IIS process alert on compiler | Treat as known benign ASP.NET compilation; tune rule with application context |

## References

- Wazuh: https://wazuh.com/blog/web-shell-attack-detection-with-wazuh/
- Wazuh documentation: https://documentation.wazuh.com/
- Microsoft Sysmon: https://learn.microsoft.com/sysinternals/downloads/sysmon
