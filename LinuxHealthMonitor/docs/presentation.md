# Linux System Health Monitor v2.0 — University Presentation

*10 slides — separated by `---`. Each block = one slide.*

---

## SLIDE 1 — TITLE

# Linux System Health Monitor
### Version 2.0

- **Platform:** Ubuntu Linux
- **Language:** Bash Shell Scripting
- **Type:** System Administration / System Monitoring Tool
- **Interface:** Professional Terminal Dashboard (CLI)
- **Key property:** 100% read-only · No root required · No third-party dependencies

*Computer Science Project — Department Presentation*

---

## SLIDE 2 — PROBLEM & OBJECTIVE

### The Problem

- Linux servers and desktops need regular health checks
- Checking CPU, RAM, disk and processes manually means running 6–7 different commands every time
- Beginners don't know which number is "bad" — is 80% RAM usage normal?

### Our Objective

- One tool → one screen → complete system health
- Automatic classification: **NORMAL / WARNING / CRITICAL**
- Automatic **timestamped reports** for records
- Built from scratch in **Bash** using only standard Linux commands

---

## SLIDE 3 — PROJECT ARCHITECTURE

### Modular Function Design

```
main() → menu loop
   ├── COLLECT   : get_cpu_usage, get_ram_usage, get_disk_usage,
   │               get_uptime, get_load_average, get_top_*_processes
   ├── CLASSIFY  : check_cpu_status, check_ram_status, check_disk_status,
   │               calculate_overall_health
   ├── DISPLAY   : show_dashboard, show_menu, show_*_info
   └── REPORT    : generate_report, view_previous_reports
```

### Folder Structure

```
LinuxHealthMonitor/
├── health_monitor.sh     (main script)
├── config/monitor.conf   (user-editable thresholds)
├── reports/              (timestamped reports)
└── docs/                 (documentation)
```

- Data collected **once** → reused by dashboard, menu and reports
- Config paths built from the script's own location → runs from any folder

---

## SLIDE 4 — HOW MONITORING WORKS

| Resource | Linux Command | Technique |
|---|---|---|
| CPU % | `/proc/stat` read twice, 1 second apart | busy delta ÷ total delta × 100 |
| RAM | `free -m` | total / used / available → usage % |
| Disk | `df -h -x tmpfs -x devtmpfs -x squashfs -x overlay` | real `/dev/` filesystems only |
| Uptime | `uptime -p` + `who -b` | friendly uptime + last boot time |
| Load | `uptime` | 1 / 5 / 15 minute averages + explanation |
| Processes | `ps -eo pid,comm,%cpu,%mem --sort=-%cpu` | top 5 by CPU and by RAM |
| System info | `hostname`, `hostnamectl`, `lsb_release`, `uname` | with 3-level fallback |

**No third-party tools. Everything ships with Ubuntu.**

---

## SLIDE 5 — HEALTH ALERT SYSTEM

### Configurable Thresholds (`config/monitor.conf`)

| Resource | NORMAL | WARNING | CRITICAL |
|---|---|---|---|
| CPU | < 70% | 70–89% | ≥ 90% |
| RAM | < 70% | 70–89% | ≥ 90% |
| Disk | < 70% | 70–89% | ≥ 90% |

### Logic

```
usage ≥ critical  →  CRITICAL  (red)
usage ≥ warning   →  WARNING   (yellow)
otherwise         →  NORMAL    (green)
```

- **Overall health = the WORST status** among CPU, RAM and Disk
- Each non-normal resource produces a **warning message + recommendation**
- Users can change thresholds with any text editor — no recompiling, no restart
- Config file is **validated** (numbers only, 0–100, warning ≤ critical) with safe fallback to defaults

---

## SLIDE 6 — PROFESSIONAL DASHBOARD

### Design Features

- Cyan headings, green/yellow/red statuses, white information
- Aligned columns via `printf %-15s`
- Clean borders `====` and separators `----`
- Sections: header → RESOURCE MONITOR → SYSTEM LOAD → OVERALL HEALTH → warnings
- **Colors auto-disable** when the terminal doesn't support them (and in saved reports)

### Sample

```
========================================================
             LINUX SYSTEM HEALTH MONITOR
                   VERSION 2.0
========================================================
HOSTNAME       : ubuntu
OS             : Ubuntu 22.04.3 LTS
...
CPU USAGE      : 12%       STATUS: NORMAL
RAM USAGE      : 74%       STATUS: WARNING
DISK USAGE     : 46%       STATUS: NORMAL
...
STATUS         : WARNING
  [1] RAM usage is 74% - WARNING (warning at 70%, critical at 90%)
========================================================
```

### Interactive Menu (10 options)

Full Health · CPU · RAM · Disk · Uptime & Load · Top Processes · Generate Report · Run All Checks · View Reports · Exit — with invalid-input handling and safe return to menu after every operation.

---

## SLIDE 7 — AUTOMATIC REPORT GENERATION

- **Filename:** `HealthReport_YYYY-MM-DD_HH-MM-SS.txt`
  (e.g. `HealthReport_2026-12-02_11-30-00.txt`)
- **Never overwritten** — timestamp + existence check with `_2` counter
- Auto-creates `reports/` if missing
- **12 sections:** system info · CPU · RAM · disk · uptime · last boot · load averages (explained) · top 5 CPU processes · top 5 RAM processes · overall health · warnings · recommendations
- Written with a **heredoc** — variables expand live, plain text (no color codes)
- View any old report from **menu option 9** (numbered picker)

---

## SLIDE 8 — SAFETY & ERROR HANDLING

### Read-Only by Design

- ❌ Never modifies system settings
- ❌ Never kills/stops processes
- ❌ Never deletes system files
- ✅ No root/sudo needed for monitoring
- ✅ Writes only its own reports (and user's own config edits)

### Robustness Features

| Risk | Handling |
|---|---|
| Missing command | Detected with `command -v`, warning + install hint, tool continues |
| Missing/broken config | Falls back to built-in 70/90 defaults with a message |
| Missing system info | Shows `Unknown` / `N/A` instead of crashing |
| Invalid menu input | Red error, stays in menu |
| Ctrl+C / Ctrl+D | Trap + EOF checks → clean exit |
| Paths with spaces | All variables quoted |
| Windows line endings | Documented fix: `sed -i 's/\r$//'` |

---

## SLIDE 9 — TESTING RESULTS

### 12 Tests Executed

| # | Test | Result |
|---|---|---|
| 1 | CPU monitoring | ✅ Real % from `/proc/stat` |
| 2 | RAM monitoring | ✅ Matches `free -m` |
| 3 | Disk monitoring | ✅ Temp filesystems excluded |
| 4 | Uptime monitoring | ✅ Uptime + last boot correct |
| 5 | Process monitoring | ✅ 5 rows per table, correctly sorted |
| 6 | Normal classification | ✅ Green NORMAL on idle machine |
| 7 | Warning classification | ✅ Forced via config threshold (safe) |
| 8 | Critical classification | ✅ Forced via config threshold (safe) |
| 9 | Report generation | ✅ Timestamped file, all 12 sections |
| 10 | Previous reports | ✅ List + view + cancel + bad input |
| 11 | Invalid menu input | ✅ 6 bad inputs handled, no crash |
| 12 | Missing command handling | ✅ Warning shown, tool continues |

### Extra Verification

- `bash -n` syntax check → **passed**
- Full automated menu walkthrough (all 10 options) → **passed**
- Report never-overwrite logic (2 rapid reports) → **passed**
- **No artificial machine load used** — WARNING/CRITICAL tested through threshold configuration

---

## SLIDE 10 — CONCLUSION & FUTURE SCOPE

### What We Built

- A complete, professional, beginner-friendly **Linux System Health Monitoring Tool** in pure Bash
- 8 monitoring functions · 3-level health classification · colored dashboard · 10-option menu · automatic reports
- Runs on Ubuntu with **zero dependencies and zero root rights**

### Lessons Learned

- Modular functions beat copy-paste code
- Reading Linux "virtual files" (`/proc/stat`) is powerful and safe
- Validate input and config — expect everything to fail
- Read-only tools can still be genuinely useful

### Future Scope

- Email / cron-based automatic scheduled reports
- History graphs (save daily JSON, plot with gnuplot)
- Network interface and temperature monitoring
- Web dashboard (HTML output mode)
- Threshold profiles (laptop vs. server)

### Thank you — Questions?

