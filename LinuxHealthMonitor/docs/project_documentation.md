# Linux System Health Monitor v2.0 — Project Documentation

This document explains the complete project: architecture, every function, the techniques used, sample terminal output and a sample report.

---

## 1. Architecture

The project follows a **modular function-based design**. Nothing is written twice — each job has exactly one function, and `main()` calls them in order.

```
                    ┌─────────────────────┐
                    │       main()        │  entry point
                    │ init_colors         │
                    │ check_dependencies  │
                    │ load_config         │
                    │  while menu loop    │
                    └──────────┬──────────┘
                               │
        ┌──────────────────────┼──────────────────────┐
        │                      │                      │
┌───────▼────────┐   ┌─────────▼────────┐   ┌─────────▼────────┐
│  COLLECTION    │   │     STATUS       │   │    DISPLAY       │
│  (Phase 4)     │──▶│   (Phase 5)      │──▶│   (Phase 6)      │
│ get_system_info│   │ check_cpu_status │   │ show_dashboard   │
│ get_cpu_usage  │   │ check_ram_status │   │ show_cpu_info    │
│ get_ram_usage  │   │ check_disk_status│   │ show_ram_info    │
│ get_disk_usage │   │ calculate_overall│   │ show_disk_info   │
│ get_uptime     │   │ collect_warnings │   │ show_menu        │
│ get_load_avg   │   └────────┬─────────┘   └──────────────────┘
│ get_top_*_procs│            │
└────────────────┘            │
                       ┌──────▼──────────┐
                       │    REPORTS      │  (Phase 7)
                       │ generate_report │
                       │ view_previous   │
                       └─────────────────┘
```

**Data flow:** every `get_*` function stores its findings in **global variables** (`CPU_USAGE`, `MEM_TOTAL`, ...). The status functions read those variables and produce status strings. The dashboard, the menu options and the reports all read the **same variables** — so data is collected once and shown everywhere.

### Folder structure

```
LinuxHealthMonitor/
├── health_monitor.sh        # the whole program (~900 lines)
├── README.md                # installation + usage guide
├── config/monitor.conf      # thresholds the user may edit
├── reports/                 # timestamped reports land here
└── docs/                    # documentation, tests, slides, viva
```

Paths inside the script are built from the script's own location:

```bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/config/monitor.conf"
REPORTS_DIR="$SCRIPT_DIR/reports"
```

This means the tool works no matter which folder you launch it from, and paths containing **spaces** are handled safely because everything is quoted.

---

## 2. Every Major Function Explained

### UI helpers

| Function | Line-by-line purpose |
|---|---|
| `init_colors()` | Uses `tput` to detect terminal colors. Colors are enabled only if stdout is a terminal (`[ -t 1 ]`), `TERM` is not `dumb`, and at least 8 colors are supported. Otherwise every color variable stays empty — the same script prints plain text. |
| `show_header()` | Clears the screen (`clear 2>/dev/null || true` — errors ignored) and prints the 3-line cyan banner with project name and version. |
| `print_section()` | Prints a `-----` separator, a cyan section title, and another separator. Used everywhere so all sections look identical. |
| `color_status()` | Takes a status word and prints it in the right color: NORMAL=green, WARNING=yellow, CRITICAL=red. Uses `printf '%s%s%s'` so no extra newline is added. |
| `print_alert()` | Prints a yellow `! WARNING` or red `!! CRITICAL` line under a resource when its status is not NORMAL. |
| `pause_screen()` | `read -r -p "Press Enter..."` waits for the user. `\|\| true` keeps the loop alive even on EOF/Ctrl+D. |

### Configuration (Phase 5)

| Function | Purpose |
|---|---|
| `check_dependencies()` | Loops over every required command with `command -v "$cmd"`. Missing ones are collected and shown as a warning with an `apt install` hint. The tool continues — it never installs anything itself. |
| `load_config()` | **Safe** config loading. Instead of `source` (which would execute any line in the file), it reads line by line and accepts **only** lines matching `^[A-Za-z_][A-Za-z0-9_]*=[0-9]+$`. Comments (`#`), empty lines and Windows `\r` are handled. Values must be 0–100 and warning ≤ critical. If anything is wrong → built-in defaults 70/90 are used and `CONFIG_STATUS` explains why. |

### Collection (Phase 4)

| Function | Source | Notes |
|---|---|---|
| `get_system_info()` | `hostname`, `hostnamectl`, `lsb_release`, `/etc/os-release`, `uname`, `date`, `whoami` | Three-level fallback for OS name so it works on minimal installs too. |
| `get_cpu_usage()` | `/proc/stat` (read twice, `sleep 1` apart) | CPU% = (busy delta / total delta) × 100. Model name and core count come from `/proc/cpuinfo`. |
| `get_ram_usage()` | `free -m` | Grabs columns total/used/available with `awk`; falls back to column 4 on very old `free`. MB→GB conversion is done with `awk` (bash math is whole numbers only). |
| `get_disk_usage()` | `df -h -x tmpfs -x devtmpfs -x squashfs -x overlay` | Only rows starting with `/dev/` are kept, so loop devices, tmpfs, snaps and docker overlays never pollute the results. Highest `Use%` is extracted with `awk` into `DISK_MAX`. |
| `get_uptime()` | `uptime -p`, fallback `uptime`, last boot from `who -b` | Friendly string like "up 3 hours, 5 minutes". |
| `get_load_average()` | `uptime` | Extracts the part after `load average:` and splits it with `cut -d','`. |
| `get_top_cpu_processes()` | `ps -eo pid,comm,%cpu,%mem --sort=-%cpu \| head -6` | Header + 5 rows. `-` = descending (highest first). |
| `get_top_ram_processes()` | same with `--sort=-%mem` | |
| `collect_all()` | calls all of the above + all status functions | One call prepares everything for dashboard/report. |

### Status (Phase 5)

| Function | Logic |
|---|---|
| `classify_usage usage warn crit` | `>= crit` → CRITICAL, `>= warn` → WARNING, else NORMAL. Non-numeric input safely returns NORMAL. |
| `check_cpu_status()` / `check_ram_status()` / `check_disk_status()` | One-line wrappers that store the classified status into `CPU_STATUS`, `RAM_STATUS`, `DISK_STATUS`. |
| `calculate_overall_health()` | Overall = **worst** of the three. Two clear `if/elif` checks — no clever tricks, easy to explain in a viva. |
| `collect_warnings_and_recommendations()` | Builds two **arrays**: one warning per non-NORMAL resource (with the actual numbers), plus a matching recommendation. If everything is normal, a friendly "all good" recommendation is added. |

### Display (Phase 6)

| Function | Purpose |
|---|---|
| `show_dashboard()` | The full-screen dashboard from the project spec: banner, system info, RESOURCE MONITOR (CPU/RAM/DISK + colored status), SYSTEM LOAD, OVERALL SYSTEM HEALTH, warnings list. |
| `show_system_info_full()` | Six labeled rows (hostname, OS, kernel, arch, date, user). |
| `show_cpu_info()` / `show_ram_info()` / `show_disk_info()` | Detailed per-resource sections: values, colored status, thresholds in use, alert line, recommendation. |
| `show_uptime_info()` | Uptime + last boot + load averages **plus a plain-English explanation of load average**. |
| `show_top_processes()` | Both top-5 tables with headers. |
| `show_all_checks()` | "Run All Checks": everything above, then a compact `HEALTH CHECK RESULTS` table, then WARNINGS, RECOMMENDATIONS and OVERALL STATUS sections. |

### Reports (Phase 7)

| Function | Purpose |
|---|---|
| `generate_report()` | Creates `reports/HealthReport_YYYY-MM-DD_HH-MM-SS.txt`. A `while [ -e "$file" ]` loop adds `_2`, `_3`… if a name ever exists, so **no report is ever overwritten**. Content is written with a **heredoc** (`cat > file <<EOF ... EOF`) which expands `$variables` and `$(commands)` inside the text. Warnings/recommendations are pre-built into multi-line strings first. |
| `view_previous_reports()` | Uses a glob with `nullglob` to collect all reports into an array, prints a numbered list (alphabetical = chronological thanks to fixed-width timestamps), asks for a number, then `cat`s the chosen file. Handles: no reports, invalid input, out-of-range number, Ctrl+D. |

### Menu (Phase 6)

| Function | Purpose |
|---|---|
| `show_menu()` | Prints banner + the 10 options, then `read -r CHOICE`. If stdin closes (EOF) it exits gracefully instead of looping forever. |
| `main()` | `init_colors` → `check_dependencies` → `load_config` → `mkdir -p reports` → infinite `while true` loop: show menu, `case` on the choice, run the right function, `pause_screen`, repeat. Option 10 exits; `*)` shows a red invalid-option message. |
| `trap ... INT` | Ctrl+C prints "exiting safely" instead of leaving a broken screen. |

---

## 3. Key Bash Techniques Used (with why)

| Technique | Example from the project | Why it's used |
|---|---|---|
| Shebang | `#!/bin/bash` | Tells the OS which interpreter runs the file |
| Variables | `PROJECT_VERSION="2.0"` | Store values once, use everywhere via `$NAME` |
| Command substitution | `X=$(hostname)` | Run a command and capture its output |
| Arithmetic | `$((total * 100 / total_delta))` | All percentage math |
| printf formatting | `printf "  %-15s : %s\n" "HOSTNAME" "$x"` | Perfectly aligned columns |
| `case` menu | `case "$CHOICE" in 1) ... 10) ... *) ... esac` | Clean multi-way branching |
| `while` loops | config parser, report-unique-name loop, menu loop | Repeat safely with a stopping condition |
| `for` loops | dependency check, warnings list | Loop over a list of items |
| Arrays | `WARNINGS+=("text")`, `"${WARNINGS[@]}"` | Keep a growing list of warnings |
| Heredoc | `cat > file <<EOF ... EOF` | Write a long multi-line document with live variables |
| Pipes | `ps ... \| head -6 \| sed 's/^/ /'` | Chain small tools into one pipeline |
| `awk` / `sed` / `grep` | extract numbers, trim spaces, filter rows | Text processing workhorses |
| Redirection | `2>/dev/null`, `< /proc/stat` | Silence harmless errors, read from files |
| Functions | `get_cpu_usage() { ... }` | Write once, call many times (DRY) |
| Quoting | `"$CONFIG_FILE"` everywhere | Safe with spaces in paths (e.g. `OS lab`) |
| `local` | `local usage="$1"` | Variables that live only inside one function |
| Fallback chains | hostnamectl → lsb_release → os-release | Graceful degradation on minimal systems |

---

## 4. Command Reference

| Command | Used for | Key flags |
|---|---|---|
| `free` | RAM statistics | `-m` (megabytes) |
| `df` | Disk statistics | `-h` (human readable), `-x TYPE` (exclude) |
| `uptime` | Uptime + load average | `-p` (pretty format) |
| `ps` | Process list | `-eo`, `--sort=-%cpu`, `--sort=-%mem` |
| `top` | (available for live viewing) | |
| `hostname` | Hostname | |
| `hostnamectl` | OS name, kernel, architecture | |
| `uname` | Kernel + architecture | `-r` (release), `-m` (machine) |
| `lsb_release` | Ubuntu version | `-ds` (description, short) |
| `awk` | Extract/calculate columns | `gsub`, `printf`, field numbers |
| `sed` | Trim/replace text | `s/…/…/`, `s/^ *//` |
| `grep` | Search/filter lines | `-m1`, `-c`, `-E` |
| `date` | Timestamps for reports | `+%Y-%m-%d_%H-%M-%S` |
| `who` | Logged users, last boot | `-b` (boot time) |
| `chmod` | Give execute permission | `+x` |

---

## 5. Sample Terminal Output

### Main menu

```
========================================================
             LINUX SYSTEM HEALTH MONITOR
                   VERSION 2.0
========================================================

--------------------------------------------------------
 LINUX SYSTEM HEALTH MONITOR - MAIN MENU
--------------------------------------------------------
  1. View Full System Health
  2. CPU Information
  3. RAM Information
  4. Disk Information
  5. Uptime and Load Average
  6. Top Processes
  7. Generate Health Report
  8. Run All Checks
  9. View Previous Reports
  10. Exit
  11. Network Information
  12. Failed Services Check
--------------------------------------------------------
  Enter your choice [1-12]: 
```

### Option 1 — Full dashboard (healthy system)

```
========================================================
             LINUX SYSTEM HEALTH MONITOR
                   VERSION 2.0
========================================================
HOSTNAME       : ubuntu
OS             : Ubuntu 22.04.3 LTS
DATE & TIME    : Tue Dec  2 11:30:00 PKT 2026
UPTIME         : up 2 hours, 15 minutes
--------------------------------------------------------
                    RESOURCE MONITOR
--------------------------------------------------------
CPU USAGE      : 12%      STATUS: NORMAL      <- green
RAM USAGE      : 38%      STATUS: NORMAL      <- green
DISK USAGE     : 46%      STATUS: NORMAL      <- green
--------------------------------------------------------
                    SYSTEM LOAD
--------------------------------------------------------
1 MINUTE       : 0.45
5 MINUTES      : 0.62
15 MINUTES     : 0.55
--------------------------------------------------------
                 OVERALL SYSTEM HEALTH
--------------------------------------------------------
STATUS         : NORMAL                       <- green

  No critical warnings detected.
========================================================

Press Enter to return to the main menu...
```

### Option 1 — Dashboard with a critical disk (example)

```
--------------------------------------------------------
                    RESOURCE MONITOR
--------------------------------------------------------
CPU USAGE      : 23%      STATUS: NORMAL
RAM USAGE      : 74%      STATUS: WARNING       <- yellow
DISK USAGE     : 93%      STATUS: CRITICAL      <- red
--------------------------------------------------------
...
STATUS         : CRITICAL

  [1] RAM usage is 74% - WARNING (warning at 70%, critical at 90%)
  [2] Disk usage is 93% - CRITICAL (warning at 70%, critical at 90%)
========================================================
```

### Option 2 — CPU information

```
--------------------------------------------------------
  CPU INFORMATION
--------------------------------------------------------
  CPU MODEL       : Intel(R) Core(TM) i7-10750H CPU @ 2.60GHz
  CPU CORES       : 4
  CPU USAGE       : 12%
  STATUS          : NORMAL
  THRESHOLDS      : warning at 70%, critical at 90%
```

### Invalid input

```
  Enter your choice [1-12]: abc

  Invalid option: 'abc'. Please enter a number from 1 to 10.
```

---

## 6. Sample Generated Report

**Filename:** `reports/HealthReport_2026-12-02_11-30-00.txt`

```
================================================================================
                  LINUX SYSTEM HEALTH MONITOR - HEALTH REPORT
================================================================================
Report generated : 2026-12-02 11:30:00
Report file      : HealthReport_2026-12-02_11-30-00.txt
Tool version     : 1.0
Config status    : Loaded from config/monitor.conf (6 thresholds)

--------------------------------------------------------------------------------
1. SYSTEM INFORMATION
--------------------------------------------------------------------------------
Hostname         : ubuntu
OS               : Ubuntu 22.04.3 LTS
Kernel           : 5.15.0-91-generic
Architecture     : x86_64
Date & Time      : Tue Dec  2 11:30:00 PKT 2026
Logged-in user   : zesha

--------------------------------------------------------------------------------
2. CPU STATISTICS
--------------------------------------------------------------------------------
CPU model        : Intel(R) Core(TM) i7-10750H CPU @ 2.60GHz
CPU cores        : 4
CPU usage        : 12%
Status           : NORMAL
Thresholds       : warning at 70%, critical at 90%

--------------------------------------------------------------------------------
3. RAM STATISTICS
--------------------------------------------------------------------------------
Total RAM        : 7865 MB (7.7 GB)
Used RAM         : 3240 MB (3.2 GB)
Available RAM    : 4625 MB (4.5 GB)
RAM usage        : 41%
Status           : NORMAL
Thresholds       : warning at 70%, critical at 90%

--------------------------------------------------------------------------------
4. DISK STATISTICS
--------------------------------------------------------------------------------
  Filesystem            Size  Used Avail Use% Mounted on
  /dev/sda1              50G   22G   26G  46% /

Highest usage    : 46%
Status           : NORMAL
Thresholds       : warning at 70%, critical at 90%
Note             : temporary filesystems (tmpfs, devtmpfs, squashfs,
                   overlay) are excluded from this check.

--------------------------------------------------------------------------------
5. SYSTEM UPTIME
--------------------------------------------------------------------------------
Uptime           : up 2 hours, 15 minutes
Meaning          : how long the computer has been running since the
                   last boot.

--------------------------------------------------------------------------------
6. LAST BOOT INFORMATION
--------------------------------------------------------------------------------
Last boot        : 2026-12-02 09:10
Source           : who -b

--------------------------------------------------------------------------------
7. LOAD AVERAGES
--------------------------------------------------------------------------------
1 minute         : 0.45
5 minutes        : 0.62
15 minutes       : 0.55

What is load average?
  Load average shows the average number of processes waiting to run.
  - 1 minute  : short-term load (right now)
  - 5 minutes : medium-term load
  - 15 minutes: long-term trend
  Example: on a 4-core CPU, a load of 4.0 means all cores are fully
  busy. If load is higher than the number of cores, the system is
  overloaded and processes are waiting in line.

--------------------------------------------------------------------------------
8. TOP 5 CPU CONSUMING PROCESSES
--------------------------------------------------------------------------------
      PID COMMAND         %CPU %MEM
     1234 firefox           8.5  4.2
     2345 code              6.1  3.8
     3456 gnome-shell       3.4  2.1
     4567 Xorg              2.0  1.5
     5678 systemd           1.2  0.8

--------------------------------------------------------------------------------
9. TOP 5 RAM CONSUMING PROCESSES
--------------------------------------------------------------------------------
      PID COMMAND         %CPU %MEM
     1234 firefox           8.5  4.2
     2345 code              6.1  3.8
     6789 snap-store        1.1  3.0
     3456 gnome-shell       3.4  2.1
     7890 tracker-miner      0.4  1.9

--------------------------------------------------------------------------------
10. OVERALL SYSTEM HEALTH
--------------------------------------------------------------------------------
Overall status   : NORMAL
Rule             : overall status = the WORST status among CPU, RAM and Disk.

--------------------------------------------------------------------------------
11. WARNINGS
--------------------------------------------------------------------------------
  None. No warnings detected.

--------------------------------------------------------------------------------
12. RECOMMENDATIONS
--------------------------------------------------------------------------------
  [1] All monitored resources are within normal limits. Keep monitoring regularly.

================================================================================
                              END OF REPORT
================================================================================
```

---

## 7. Design Decisions & Their Reasons

| Decision | Reason |
|---|---|
| Two-snapshot CPU measurement instead of calling `top` | Works without root, no flickering screen, easy to explain, accurate over a 1-second window |
| `df -x tmpfs -x devtmpfs -x squashfs -x overlay` + `/dev/` filter | Spec requires ignoring irrelevant temporary filesystems; also removes snap loop devices and docker layers |
| Config parsed line-by-line instead of `source` | Safe file operations: a broken or edited config can never execute commands |
| Overall health = worst status | Simple, predictable, matches the spec's "worst resource status" rule |
| Timestamp with seconds + existence loop for report names | Guarantees reports are never overwritten |
| Functions collect, display functions print | Same data feeds dashboard, menu options and reports — no duplicated collection logic |
| Colors auto-disable when stdout is not a TTY | Reports redirected to files stay clean text; old terminals stay readable |
| No `set -e` / no root / read-only | Spec safety requirements: the tool must never break the system |

---

## 8. Development Phases (What Was Built When)

| Phase | What was added |
|---|---|
| 1 | Environment verification: Ubuntu version, Bash, all 14 required commands |
| 2 | Folder structure: `LinuxHealthMonitor/`, `config/`, `reports/`, `monitor.conf` |
| 3 | Script skeleton: shebang, variables, functions, welcome screen, first run |
| 4 | The 8 monitoring/collection functions with live system data |
| 5 | Thresholds, `classify_usage`, status checks, overall health, warnings |
| 6 | Colors, dashboard, 10-option menu, invalid input handling |
| 7 | Timestamped reports, never-overwrite logic, report viewer |
| 8 | Syntax check + full functional menu test, README, documentation, testing guide, presentation, viva Q&A |
