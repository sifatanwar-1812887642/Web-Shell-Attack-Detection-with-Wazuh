# Windows IIS + Sysmon Detection

Recorded target: Windows 10.0.2.8, Wazuh Agent 004; Manager 10.0.2.6.

## IIS setup
Enable Internet Information Services and IIS Management Console through Windows Features. Enable Common HTTP Features and HTTP Logging. Verify in elevated PowerShell:

```powershell
Get-Service W3SVC, WAS
Import-Module WebAdministration
Get-Website
Test-NetConnection 127.0.0.1 -Port 80
```

Web root: C:\inetpub\wwwroot

## Wazuh FIM
Edit the Wazuh agent ossec.conf and add inside the existing syscheck block:

```xml
<directories realtime="yes" check_all="yes" report_changes="yes">C:\inetpub\wwwroot</directories>
```

Do not create a duplicate syscheck block. Restart the Wazuh agent:

```powershell
Restart-Service WazuhSvc
Get-Service WazuhSvc
```

## Custom rules
Copy configs/webshell_rules.xml to the Manager's /var/ossec/etc/rules/ directory. Validate and restart:

```bash
sudo /var/ossec/bin/wazuh-analysisd -t
sudo systemctl restart wazuh-manager
sudo systemctl is-active wazuh-manager
```

## Sysmon telemetry
Install Sysmon from Microsoft Sysinternals and enable its Operational event channel. Add this top-level block to the Wazuh agent configuration:

```xml
<localfile>
  <location>Microsoft-Windows-Sysmon/Operational</location>
  <log_format>eventchannel</log_format>
</localfile>
```

Apply configs/webshell-sysmon.xml and restart the agent.

## Recorded validation
- 100600: harmless .aspx file creation; Level 10.
- 100601: harmless file modification; Level 10.
- 100602: harmless WScript.Shell marker in changed content; Level 15.
- 100603: ASP.NET compilation spawned vbc.exe from w3wp.exe; Level 12. Legitimate compiler activity also matched, so this is a false-positive tuning consideration.
- 100604: IIS worker network event to the internal manager health-check service; Level 12.

Check alerts on Manager:

```bash
sudo grep -E '"id":"10060[0-4]"' /var/ossec/logs/alerts/alerts.json | tail
```