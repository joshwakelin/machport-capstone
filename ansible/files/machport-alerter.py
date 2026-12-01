#!/usr/bin/env python3
import glob
import json
import os
import re
import smtplib
import sys
import time
from collections import Counter
from email.message import EmailMessage

CONF_FILE = "/etc/machport/alerts.json"
LOG_GLOB = "/var/log/remote/*/*.log"
DATA_DIR = "/var/lib/machport"
EVENTS = os.path.join(DATA_DIR, "events.jsonl")
OFFSETS = os.path.join(DATA_DIR, "offsets.json")
EMAIL_GAP = 300

RULES = [
    ("spoof-blocked", "warning", r"asterisk", r"CALLPOLICY action=BLOCK"),
    ("spoof-warned", "warning", r"asterisk", r"CALLPOLICY action=WARN"),
    ("call-tagged", "info", r"asterisk", r"CALLPOLICY action=(TAG|ALLOW)"),
    ("sip-ban", "warning", r"fail2ban", r"\bBan\b"),
    ("vpn-auth-failed", "warning", r"charon|strongswan", r"AUTHENTICATION_FAILED"),
    ("backup-failed", "critical", r"restic-backup", r"backup failed"),
    ("backup-ok", "info", r"restic-backup", r"backup ok"),
    ("ssh-failed-login", "info", r"sshd", r"Failed password|Invalid user"),
]
RULES = [(n, s, re.compile(p, re.I), re.compile(m, re.I)) for n, s, p, m in RULES]

def load_conf():
    with open(CONF_FILE) as f:
        return json.load(f)

def send(conf, subject, body):
    msg = EmailMessage()
    msg["From"] = conf["from"]
    msg["To"] = conf["to"]
    msg["Subject"] = subject
    msg.set_content(body)
    with smtplib.SMTP(conf["smtp_host"], 587, timeout=20) as s:
        s.starttls()
        s.login(conf["smtp_user"], conf["smtp_pass"])
        s.send_message(msg)

def match(host, program, line, exec_numbers):
    if "#033" in line:
        return None
    for name, severity, prog_re, msg_re in RULES:
        if prog_re.search(program) and msg_re.search(line):
            cid = re.search(r"cid=\+?(\d+)", line)
            if name in ("spoof-blocked", "spoof-warned") and cid and any(n.endswith(cid.group(1)[-10:]) for n in exec_numbers):
                severity = "critical"
            return name, severity
    return None

def watch():
    conf = load_conf()
    exec_numbers = [re.sub(r"\D", "", n) for n in conf.get("exec_numbers", [])]
    os.makedirs(DATA_DIR, exist_ok=True)
    try:
        offsets = json.load(open(OFFSETS))
    except (OSError, ValueError):
        offsets = {p: os.path.getsize(p) for p in glob.glob(LOG_GLOB)}
    last_email = {}
    while True:
        for path in glob.glob(LOG_GLOB):
            size = os.path.getsize(path)
            start = offsets.get(path, 0)
            if size < start:
                start = 0
            if size == start:
                continue
            host = path.split("/")[-2]
            program = os.path.basename(path)[:-4]
            with open(path, errors="replace") as f:
                f.seek(start)
                lines = f.readlines()
                offsets[path] = f.tell()
            for line in lines:
                hit = match(host, program, line, exec_numbers)
                if not hit:
                    continue
                rule, severity = hit
                event = {"time": int(time.time()), "host": host, "rule": rule,
                         "severity": severity, "line": line.strip()[:500]}
                with open(EVENTS, "a") as ev:
                    ev.write(json.dumps(event) + "\n")
                key = (rule, host, severity)
                if severity in ("warning", "critical") and time.time() - last_email.get(key, 0) > EMAIL_GAP:
                    last_email[key] = time.time()
                    try:
                        send(conf, "[{}] {} on {}".format(severity.upper(), rule, host),
                             "{}\n\nServer: {}\nRule: {}\n\nLog line:\n{}\n".format(
                                 time.strftime("%Y-%m-%d %H:%M:%S"), host, rule, line.strip()))
                    except Exception as e:
                        print("email failed:", e, file=sys.stderr, flush=True)
        with open(OFFSETS, "w") as f:
            json.dump(offsets, f)
        time.sleep(5)

def report():
    conf = load_conf()
    since = time.time() - 86400
    events = []
    try:
        with open(EVENTS) as f:
            for line in f:
                e = json.loads(line)
                if e["time"] >= since:
                    events.append(e)
    except OSError:
        pass
    by_rule = Counter(e["rule"] for e in events)
    by_severity = Counter(e["severity"] for e in events)
    backups = {}
    for e in events:
        if e["rule"].startswith("backup-"):
            backups[e["host"]] = ("ok" if e["rule"] == "backup-ok" else "FAILED",
                                  time.strftime("%H:%M", time.localtime(e["time"])))
    lines = ["Machport daily security report, last 24 hours",
             time.strftime("%A %B %d, %Y"), "",
             "Alerts: {} critical, {} warning, {} info".format(
                 by_severity["critical"], by_severity["warning"], by_severity["info"]), "",
             "By rule:"]
    lines += ["  {:<18} {}".format(r, c) for r, c in by_rule.most_common()] or ["  nothing matched"]
    lines += ["", "Backups:"]
    lines += ["  {:<15} {} at {}".format(h, s, t) for h, (s, t) in sorted(backups.items())] or ["  no backup results received"]
    critical = [e for e in events if e["severity"] == "critical"]
    if critical:
        lines += ["", "Critical events:"]
        lines += ["  {} {} {}".format(time.strftime("%H:%M", time.localtime(e["time"])), e["host"], e["line"][:150]) for e in critical[-20:]]
    body = "\n".join(lines) + "\n"
    send(conf, "Machport daily report: {} critical, {} warning".format(by_severity["critical"], by_severity["warning"]), body)
    print(body)

if __name__ == "__main__":
    if "--report" in sys.argv:
        report()
    elif "--test" in sys.argv:
        send(load_conf(), "Machport test alert", "If you can read this, siem01 can send email through SES.\n")
        print("sent")
    else:
        watch()
