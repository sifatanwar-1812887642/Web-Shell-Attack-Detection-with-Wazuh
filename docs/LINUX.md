# Linux Apache + PHP + FIM + Auditd Detection

Recorded target: Ubuntu 10.0.2.7, Wazuh Agent 003; Manager 10.0.2.6.

## Existing services and isolation
The Ubuntu host already ran MISP and n8n. The lab used a separate Apache site at 127.0.0.1:8080 with document root /var/www/webshell-lab, leaving existing MISP ports 80/443 and n8n port 5678 undisturbed.

## Apache lab site
```bash
sudo mkdir -p /var/www/webshell-lab
```

Create /etc/apache2/sites-available/webshell-lab.conf:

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

Enable and test:

```bash
sudo a2ensite webshell-lab.conf
sudo apache2ctl configtest
sudo systemctl reload apache2
echo '<?php echo "PHP lab is working"; ?>' | sudo tee /var/www/webshell-lab/index.php
curl -s http://127.0.0.1:8080/index.php
```

## Wazuh FIM
Back up /var/ossec/etc/ossec.conf, then add this line inside the existing syscheck block:

```xml
<directories realtime="yes" check_all="yes" report_changes="yes">/var/www/webshell-lab</directories>
```

Restart the Wazuh agent and verify its log. Do not duplicate the syscheck element.

## Linux custom FIM rules
Copy configs/linux_webshell_rules.xml into the Manager's /var/ossec/etc/rules/ directory. It defines 100610 (PHP file creation), 100611 (PHP file modification), and 100612 (PHP content signature). Validate with wazuh-analysisd -t and restart the Manager.

## Auditd process execution
Add configs/auditd-webshell-command-exec.rules to Auditd. It records execve events for UID 33 (www-data) with key webshell_command_exec. The persistent rule uses -k; the observed equivalent command used -F key=.

Copy configs/linux_webshell_audit_rules.xml to the Manager's local rules directory. It matches decoded field audit.key and parent SID 80700. Confirm the decoder and parent SID for the installed Wazuh version using wazuh-logtest.

## Recorded validation
- 100610: benign PHP file creation; Level 10.
- 100611: benign PHP file modification; Level 10.
- 100612: benign shell_exec marker in changed content; Level 15.
- 100613: Auditd event for harmless /usr/bin/true execution by UID 33; Level 12 alert observed.

Linux Auditd network-connection detection was not completed in the recorded transcript. Do not report it as validated.