# Lab Report: Cross-Platform Web Shell Detection Using Wazuh

**Project:** Web Shell Attack Detection with Wazuh  
**Report type:** Cybersecurity / SOC Detection Engineering Lab Report  
**Environment:** Isolated virtual-machine lab  
**Report status:** Documentation of recorded implementation and validation  
**Date prepared:** 30 December 2026

---

## 1. Abstract

This lab investigated how Wazuh can be used to detect suspicious web-shell-related activity across Windows IIS and Linux Apache/PHP endpoints. The work combined file integrity monitoring (FIM), Sysmon telemetry, Linux Auditd process-execution events, and custom Wazuh rules. Benign test files and harmless process executions were used to validate detection logic. Nine custom rules were documented across the two endpoint platforms.

The lab demonstrated how file creation/modification, suspicious script content, IIS worker-process activity, and web-server-user process execution can generate security alerts. It also identified a false-positive condition in which legitimate ASP.NET compilation activity matched an IIS child-process rule. No functional web shell was deployed.

## 2. Introduction

A web shell is a malicious script placed on a web server that can provide an attacker with a way to execute commands or interact with the compromised server. Web-shell detection is therefore important for monitoring web-facing systems.

This project used Wazuh as the central security monitoring platform. Windows IIS and Linux Apache/PHP endpoints supplied telemetry to the Wazuh Manager. Custom rules were added to identify suspicious file-system and process activity associated with the web-server processes.

The project follows the general detection approach described in the Wazuh article, *Web Shell Attack Detection with Wazuh*, while documenting the specific lab implementation and validation performed.

## 3. Objectives

1. Build a small cross-platform web-server monitoring lab.
2. Monitor Windows IIS web-root changes using Wazuh FIM.
3. Collect Windows process and network telemetry using Sysmon.
4. Monitor Linux Apache/PHP web-root changes using Wazuh FIM.
5. Collect process-execution events for the Linux web-server account using Auditd.
6. Develop and validate custom Wazuh detection rules.
7. Record alert outcomes, false positives, limitations, and future improvements.

## 4. Lab Environment and Architecture

### 4.1 Virtual machines

| System | IP address | Role | Agent ID |
|---|---|---|---|
| Ubuntu | 10.0.2.6 | Wazuh Manager | — |
| Ubuntu | 10.0.2.7 | Apache/PHP endpoint with Auditd | 003 |
| Windows | 10.0.2.8 | IIS/ASP.NET endpoint with Sysmon | 004 |

The Ubuntu endpoint also hosted existing MISP and n8n services. To avoid interfering with those services, the lab website was isolated on loopback address `127.0.0.1`, port `8080`, with document root `/var/www/webshell-lab`. The Windows IIS web root was `C:\inetpub\wwwroot`.

A temporary internal health-check service on the Wazuh Manager at port `8088` was used in the recorded Windows network-telemetry test.

> **Environment note:** These addresses and agent IDs describe the recorded project environment. Confirm the current VM configuration before reproducing the lab.

### 4.2 Architecture overview

```text
                    +-----------------------------+
                    |       Wazuh Manager         |
                    |          10.0.2.6           |
                    | Custom Rules / Alerts       |
                    +--------------+--------------+
                                   |
                    +--------------+--------------+
                    |                             |
             Wazuh Agent                    Wazuh Agent
             Agent ID 003                   Agent ID 004
                    |                             |
        +-----------v-----------+     +-----------v-----------+
        | Ubuntu Endpoint       |     | Windows Endpoint      |
        | 10.0.2.7              |     | 10.0.2.8              |
        | Apache + PHP          |     | IIS + ASP.NET         |
        | FIM + Auditd          |     | FIM + Sysmon          |
        | /var/www/webshell-lab |     | C:\inetpub\wwwroot     |
        +-----------------------+     +-----------------------+
```

## 5. Tools and Technologies

| Tool / Technology | Purpose |
|---|---|
| Wazuh Manager | Centralized log analysis and alert generation |
| Wazuh Agent | Endpoint telemetry collection |
| Wazuh FIM (Syscheck) | Detect monitored file creation and modification |
| Microsoft IIS | Windows web-server environment |
| ASP.NET | Windows application test environment |
| Sysmon | Windows process and network event telemetry |
| Apache HTTP Server | Linux web-server environment |
| PHP | Linux application test environment |
| Auditd | Linux process-execution auditing |
| Custom Wazuh XML rules | Detection logic and alert severity |
| MITRE ATT&CK | Detection technique mapping |

## 6. Methodology and Implementation

### 6.1 Wazuh agent connectivity

The Wazuh Manager was hosted on Ubuntu 10.0.2.6. The Linux and Windows endpoints were connected as Wazuh agents. Agent status was checked before proceeding with detection tests.

### 6.2 Windows IIS and FIM configuration

IIS was enabled on the Windows endpoint. The web root `C:\inetpub\wwwroot` was added to the existing Wazuh FIM configuration with real-time monitoring and change reporting.

The Wazuh agent was restarted after configuration changes. The project-specific configuration is available in:

- [Windows FIM snippet](../configs/windows-fim-snippet.xml)
- [Windows implementation guide](../docs/WINDOWS.md)

### 6.3 Windows Sysmon configuration

Sysmon was installed on the Windows endpoint to collect process creation and network connection events. The Sysmon Operational event channel was configured as a Wazuh event-channel source.

The project configuration and agent snippet are available in:

- [Sysmon configuration](../configs/webshell-sysmon.xml)
- [Windows agent snippet](../implementation/windows-agent-snippet.xml)

### 6.4 Linux Apache/PHP lab configuration

A separate Apache virtual host was configured to listen on `127.0.0.1:8080`. The document root was `/var/www/webshell-lab`. This isolated the test site from the existing MISP and n8n services on the same Ubuntu endpoint.

A harmless PHP page was created to confirm that the local test site was working. The lab directory was then added to the existing Wazuh FIM configuration.

Configuration reference:

- [Linux FIM snippet](../configs/linux-fim-snippet.xml)
- [Linux implementation guide](../docs/LINUX.md)

### 6.5 Linux Auditd configuration

Auditd was configured to monitor `execve` system calls associated with UID 33 (`www-data`) on the recorded 64-bit Linux environment. Events were tagged with the key `webshell_command_exec`.

The persistent Auditd rule is:

```text
-a always,exit -F arch=b64 -S execve -F uid=33 -k webshell_command_exec
```

The Wazuh custom rule was configured to match the decoded Auditd key. The rule's parent SID and decoded field must be confirmed against the installed Wazuh version.

Configuration reference:

- [Auditd rule](../configs/auditd-webshell-command-exec.rules)
- [Wazuh Auditd rule](../configs/linux_webshell_audit_rules.xml)

### 6.6 Custom Wazuh detection rules

Nine custom rules were created for Windows and Linux telemetry.

| Rule ID | Platform | Detection description | Level |
|---|---|---|---:|
| 100600 | Windows | Script file creation under IIS web root | 10 |
| 100601 | Windows | Script file modification under IIS web root | 10 |
| 100602 | Windows | Suspicious web-shell-like content signature | 15 |
| 100603 | Windows | Child process spawned by IIS worker process | 12 |
| 100604 | Windows | Network connection initiated by IIS worker process | 12 |
| 100610 | Linux | PHP file creation under lab web root | 10 |
| 100611 | Linux | PHP file modification under lab web root | 10 |
| 100612 | Linux | Suspicious PHP content signature | 15 |
| 100613 | Linux | Auditd process execution by web-server UID | 12 |

The rules are mapped to MITRE ATT&CK technique **T1505.003 – Server Software Component: Web Shell** as a detection-use-case mapping. A rule match alone does not prove that a web shell exists.

Rule files:

- [Windows rules](../configs/webshell_rules.xml)
- [Linux FIM rules](../configs/linux_webshell_rules.xml)
- [Linux Auditd rule](../configs/linux_webshell_audit_rules.xml)

## 7. Testing and Validation

Testing used benign file operations, harmless content markers, normal application activity, and a harmless executable. No functional web shell or unauthorized command-execution payload was used.

### 7.1 Windows test cases

| Test | Test activity | Expected / observed outcome |
|---|---|---|
| WIN-01 | Create a harmless ASPX test file in IIS web root | Rule 100600 alert observed |
| WIN-02 | Modify the test ASPX file | Rule 100601 alert observed |
| WIN-03 | Add a plain-text suspicious marker for content matching | Rule 100602 alert observed |
| WIN-04 | Trigger normal ASP.NET first-request compilation | Rule 100603 matched `vbc.exe` spawned by `w3wp.exe` |
| WIN-05 | Generate an IIS worker network event to the internal health-check service | Rule 100604 alert observed |

**Important finding:** WIN-04 generated a legitimate ASP.NET compilation event. The IIS child-process rule matched `vbc.exe` spawned by `w3wp.exe`. This is a false-positive/tuning consideration and must not be treated as proof of malicious execution.

### 7.2 Linux test cases

| Test | Test activity | Expected / observed outcome |
|---|---|---|
| LIN-01 | Create a benign PHP file in the lab web root | Rule 100610 alert observed |
| LIN-02 | Modify the PHP test file | Rule 100611 alert observed |
| LIN-03 | Add a harmless plain-text command-execution marker | Rule 100612 alert observed |
| LIN-04 | Execute `/usr/bin/true` as UID 33 | Auditd event and rule 100613 alert observed |

### 7.3 Validation summary

| Platform | Detection area | Result in recorded lab |
|---|---|---|
| Windows | File creation | Passed |
| Windows | File modification | Passed |
| Windows | Content signature | Passed |
| Windows | IIS child process | Alert observed; false-positive case identified |
| Windows | IIS network connection | Alert observed |
| Linux | PHP file creation | Passed |
| Linux | PHP file modification | Passed |
| Linux | Content signature | Passed |
| Linux | Auditd process execution | Alert observed |

The recorded validation results are described in more detail in [VALIDATION.md](../docs/VALIDATION.md).

## 8. Results and Discussion

The lab demonstrated a multi-source detection approach rather than relying on a single indicator. FIM provided visibility into changes to monitored web directories. Sysmon added Windows process and network context. Auditd provided Linux process-execution telemetry for the web-server account. Custom Wazuh rules correlated these events with paths, process context, and event fields to generate alerts.

The tests also demonstrated why alert validation and tuning are necessary. A legitimate ASP.NET compilation process triggered the IIS child-process rule. In a production environment, detections should be refined using application baselines, process command lines, signer information, parent-child relationships, and expected administrative activity.

## 9. Limitations

1. Linux Auditd network-connection detection was not completed or validated.
2. No functional web shell was deployed; validation used safe simulations and benign markers.
3. Rule parent SIDs and decoded field names are Wazuh-version and decoder dependent and require validation in the target environment.
4. The IIS child-process rule generated a legitimate ASP.NET compiler false positive.
5. The lab was not a production-scale performance, coverage, or evasion-resistance assessment.
6. n8n SOAR automation, MISP enrichment, VirusTotal enrichment, incident reporting, quarantine, and Wazuh Active Response were not completed as part of this project.

## 10. Recommendations and Future Work

- Tune the IIS process rule to reduce legitimate ASP.NET compilation alerts.
- Validate every custom rule with representative raw events using `wazuh-logtest`.
- Add and validate Linux network-connection auditing as a separate enhancement.
- Develop a controlled response workflow with analyst approval before containment actions.
- Integrate SOAR and threat-intelligence enrichment only after the detection pipeline is stable.
- Add sanitized screenshots of the Wazuh alerts, agent status, Sysmon events, Auditd events, and test evidence.
- Re-test after Wazuh upgrades or decoder/rule changes.

## 11. Conclusion

This project implemented and documented a cross-platform Wazuh detection lab for web-shell-related activity on Windows IIS and Linux Apache/PHP endpoints. The combined use of FIM, Sysmon, Auditd, and custom Wazuh rules provided visibility into suspicious web-root changes and web-server process activity. Nine custom detection rules were exercised using benign validation activity, and a legitimate IIS compilation false positive was identified.

The work provides a foundation for further SOC detection engineering. Production use would require rule tuning, version-specific validation, additional telemetry coverage, and a carefully controlled incident-response workflow.

## 12. References

1. Wazuh, [Web Shell Attack Detection with Wazuh](https://wazuh.com/blog/web-shell-attack-detection-with-wazuh/).
2. Wazuh Documentation, https://documentation.wazuh.com/
3. Microsoft Sysinternals Sysmon, https://learn.microsoft.com/sysinternals/downloads/sysmon
4. MITRE ATT&CK, [T1505.003 – Web Shell](https://attack.mitre.org/techniques/T1505/003/)

---

**Evidence note:** Screenshots should be added only when the corresponding output has been captured from the actual lab. Do not use illustrative or recreated screenshots as if they were live validation evidence.
