# Linux System Health Monitor — Version 2.0

A professional terminal-based system health monitoring tool for **Ubuntu Linux**, built entirely with **Bash Shell Scripting**.

It monitors CPU, RAM, Disk, Uptime, Load Average, Processes, Network interfaces and failed systemd services, classifies resource health as **NORMAL / WARNING / CRITICAL**, shows a color dashboard, and generates timestamped text reports — all without root privileges and without changing any system settings.

---

## 1. Overview

| Item | Value |
|---|---|
| Project Name | Linux System Health Monitor |
| Version | 2.0 |
| Platform | Ubuntu Linux (any modern Linux) |
| Language | Bash Shell Scripting |
| Interface | Interactive Terminal Dashboard (CLI) |
| Database | Not required |
| External dependencies | None (uses standard Linux commands only) |
| Root privileges | **Not required** |
| System changes | **None — the tool is 100% read-only** |

---

## 2. Features

- **CPU Monitoring** — live CPU usage % measured from `/proc/stat`, CPU model, core count
- **RAM Monitoring** — total / used / available RAM from `free`, usage percentage
- **Disk Monitoring** — all real mounted filesystems from `df`, temporary filesystems excluded
- **System Uptime** — how long the system has been running + last boot time (`uptime`, `who -b`)
- **System Information** — hostname, Ubuntu version, kernel, architecture, date/time, logged user
- **Load Average** — 1, 5 and 15 minute load with a plain-English explanation
- **Process Monitoring** — top 5 processes by CPU and top 5 by RAM (PID, name, CPU%, RAM%)
- **Network Overview** — active interfaces, default route and DNS servers
- **Failed Services Check** — read-only summary of failed systemd services
- **Health Alert System** — configurable thresholds, NORMAL / WARNING / CRITICAL classification
- **Overall Health** — worst status among CPU, RAM and Disk becomes the system status
- **Professional Dashboard** — color-coded, aligned, bordered terminal layout
- **Report Generation** — timestamped `.txt` reports in `reports/`, never overwritten
- **Interactive Menu** — 10 options, safe exit, invalid input handling
- **Automatic color disabling** — colors turn off when the terminal doesn't support them

---

## 2.1 Version 2.0 Improvements

- Fixed CPU sampling: `/proc/stat` counters are now parsed without Bash `read` placing extra fields into the last arithmetic variable.
- CPU usage now validates both samples and clamps results to 0–100%.
- CPU core count uses `getconf` with a `/proc/cpuinfo` fallback.
- RAM parsing validates numeric values before arithmetic.
- Disk collection uses POSIX `df -P` output for more consistent parsing.
- Added menu option 11: network interfaces, default route and DNS overview.
- Added menu option 12: failed systemd services overview (read-only).
- All monitoring remains read-only; no service is started/stopped and no process is killed.

## 3. Project Structure

```
LinuxHealthMonitor/
│
├── health_monitor.sh        # Main program (the complete Bash script)
├── README.md                # This file
│
├── config/
│   └── monitor.conf         # Threshold settings (user-editable)
│
├── reports/                 # Generated reports are saved here
│   └── HealthReport_2026-12-02_11-30-00.txt   (example)
│
└── docs/                    # Project documentation
    ├── project_documentation.md    # Function-by-function explanation
    ├── testing_guide.md            # 12 practical tests
    ├── presentation.md             # University presentation (10 slides)
    └── viva_questions_answers.md   # 25 viva Q&A
```

The script **automatically creates** `reports/` if it does not exist.

---

## 4. Requirements

- Ubuntu 18.04 or newer (or any Linux distribution with Bash)
- Standard commands that are already installed on every Ubuntu:
  `bash`, `free`, `df`, `uptime`, `top`, `ps`, `hostname`, `hostnamectl`, `uname`, `awk`, `sed`, `grep`, `date`, `who`, `lsb_release`
- **No third-party software, no database, no root access**

---

## 5. Installation and Execution

Open the Ubuntu terminal (`Ctrl + Alt + T`) and follow these steps.

### Step 1 — Go to your home folder

```bash
cd ~
```

**Meaning:** `cd` = change directory, `~` = your home folder. This makes sure you start from a known place.

### Step 2 — Copy the project folder here

Copy the `LinuxHealthMonitor` folder into your home directory (via shared folder, USB, or paste). Then enter it:

```bash
cd LinuxHealthMonitor
```

### Step 3 — Check the files exist

```bash
ls -la
```

**Meaning:** list all files. You should see `health_monitor.sh`, `README.md`, `config/` and `reports/`.

### Step 4 — Give the script permission to run

```bash
chmod +x health_monitor.sh
```

**Meaning:** `chmod` = change mode (permissions), `+x` = add execute permission. Without this Linux refuses to run the file and shows `Permission denied`.

### Step 5 — Run the program

```bash
./health_monitor.sh
```

**Meaning:** `./` tells Bash "run the file in the current folder". The `#!/bin/bash` line at the top of the file tells Linux to use the Bash interpreter.

**That's it — the main menu appears.**

> If you ever see `bad interpreter: No such file or directory`, the file has Windows line endings. Fix with:
> ```bash
> sed -i 's/\r$//' health_monitor.sh
> ```

---

## 6. Menu Guide

```
========================================
      LINUX SYSTEM HEALTH MONITOR
                 VERSION 2.0
========================================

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
========================================
```

| Option | What it does |
|---|---|
| **1** | Full dashboard: hostname, OS, CPU/RAM/Disk status, load, overall health, warnings |
| **2** | CPU model, cores, usage %, status, thresholds |
| **3** | Total/used/available RAM, usage %, status, thresholds |
| **4** | Every real filesystem's size/used/available/usage + highest usage status |
| **5** | Uptime, last boot time, 1/5/15 load averages + explanation |
| **6** | Top 5 CPU processes and top 5 RAM processes |
| **7** | Saves a timestamped report into `reports/` |
| **8** | Runs every check together with warnings + recommendations |
| **9** | Lists saved reports and lets you view any of them |
| **10** | Exits the program safely |
| **11** | Shows network interfaces, default route and DNS servers |
| **12** | Lists failed systemd services (read-only) |

Invalid input shows a red error message and returns to the menu. Every option returns to the main menu afterwards.

---

## 7. Configuration (Thresholds)

Edit `config/monitor.conf` with:

```bash
nano config/monitor.conf
```

Default thresholds:

| Resource | NORMAL | WARNING | CRITICAL |
|---|---|---|---|
| CPU | Below 70% | 70–89% | 90% or higher |
| RAM | Below 70% | 70–89% | 90% or higher |
| Disk | Below 70% | 70–89% | 90% or higher |

Example — make CPU alerts stricter:

```
CPU_WARNING_THRESHOLD=60
CPU_CRITICAL_THRESHOLD=80
```

Save with `Ctrl + O`, `Enter`, then exit with `Ctrl + X`. The change takes effect on the next run — no restart of anything else needed.

**Safety:** the script validates this file. Only lines shaped exactly like `KEY=NUMBER` are accepted; anything else causes the tool to fall back to built-in defaults (70/90) and tell you why.

---

## 8. How It Works (Main Functions)

| Function | Purpose |
|---|---|
| `show_header()` | Prints the title banner |
| `show_menu()` | Prints the menu and reads your choice |
| `get_system_info()` | Collects hostname, OS, kernel, arch, date, user |
| `get_cpu_usage()` | Measures CPU % (two snapshots of `/proc/stat`) |
| `get_ram_usage()` | Reads total/used/available from `free -m` |
| `get_disk_usage()` | Reads filesystems from `df`, finds highest usage |
| `get_uptime()` | Reads uptime and last boot time |
| `get_load_average()` | Extracts 1/5/15 minute load from `uptime` |
| `get_top_cpu_processes()` | Top 5 processes sorted by CPU |
| `get_top_ram_processes()` | Top 5 processes sorted by RAM |
| `check_cpu_status()` | Classifies CPU as NORMAL/WARNING/CRITICAL |
| `check_ram_status()` | Classifies RAM status |
| `check_disk_status()` | Classifies Disk status |
| `calculate_overall_health()` | Overall = worst of the three statuses |
| `collect_warnings_and_recommendations()` | Builds warning + advice lists |
| `show_dashboard()` | The professional full dashboard |
| `generate_report()` | Writes a timestamped report (never overwrites) |
| `view_previous_reports()` | Lists and displays old reports |
| `pause_screen()` | Waits for Enter, returns to menu |
| `main()` | Entry point: starts colors, checks deps, loads config, loops the menu |

**Status logic:**

```
usage >= critical threshold  ->  CRITICAL  (red)
usage >= warning  threshold  ->  WARNING   (yellow)
otherwise                    ->  NORMAL    (green)
```

**Overall health = the WORST status among CPU, RAM and Disk.**

---

## 9. Reports

- Location: `reports/`
- Filename: `HealthReport_YYYY-MM-DD_HH-MM-SS.txt`
  (example: `HealthReport_2026-12-02_11-30-00.txt`)
- **Never overwritten** — if two reports land in the same second, a counter (`_2`) is added
- Contents: title, generation time, system info, CPU, RAM, disk, uptime, last boot, load averages (with explanation), top 5 CPU processes, top 5 RAM processes, overall health, warnings, recommendations

View old reports any time with **menu option 9**.

---

## 10. Safety and Error Handling

This tool is **read-only** by design:

- ❌ Never modifies system settings
- ❌ Never stops or kills processes
- ❌ Never deletes or changes system files
- ❌ Never changes CPU or RAM settings
- ✅ Does not require root/sudo for normal monitoring
- ✅ Checks whether required commands exist and warns if any are missing
- ✅ Handles a missing or broken config file (falls back to defaults)
- ✅ Handles unavailable system information (shows "Unknown"/"N/A" instead of crashing)
- ✅ Validates all user menu input
- ✅ Quotes all variables (safe with spaces in paths)
- ✅ The only files it writes are its own reports (and your edits to its own config)

`Ctrl + C` is trapped and exits safely with a message.

---

## 11. Testing

See **`docs/testing_guide.md`** for 12 practical tests covering every feature, including safe threshold tests (you change the config numbers instead of overloading the machine) and error-handling tests.

Quick smoke test:

```bash
chmod +x health_monitor.sh
./health_monitor.sh
# choose 1, then 7, then 9, then 10
```

---

## 12. Troubleshooting

| Error | Cause | Solution |
|---|---|---|
| `Permission denied` | No execute permission | `chmod +x health_monitor.sh` |
| `No such file or directory` | Wrong folder | `cd ~/LinuxHealthMonitor` then run again |
| `bad interpreter: ^M` | Windows line endings | `sed -i 's/\r$//' health_monitor.sh` |
| `missing command(s): free ...` | Minimal install | `sudo apt install procps coreutils lsb-release` |
| Colors look wrong / no colors | Terminal doesn't support colors | Normal behavior — colors auto-disable |
| RAM shows 0 | `free` not installed | `sudo apt install procps` |
| `Config file invalid` message | Broken edit in monitor.conf | Fix the `KEY=NUMBER` lines or restore defaults 70/90 |

---

## 13. Deliverables Checklist

1. ✅ Complete working Bash source code (`health_monitor.sh`)
2. ✅ Complete project directory structure
3. ✅ Configuration file (`config/monitor.conf`)
4. ✅ Professional terminal dashboard
5. ✅ Interactive menu (10 options)
6. ✅ CPU, RAM, disk, uptime, process monitoring
7. ✅ Health alert system (NORMAL/WARNING/CRITICAL)
8. ✅ Report generation system
9. ✅ Installation instructions (this README, Section 5)
10. ✅ Step-by-step Ubuntu commands (this README, Section 5)
11. ✅ Explanation of every major function (Section 8 + `docs/project_documentation.md`)
12. ✅ Sample terminal output (`docs/project_documentation.md`)
13. ✅ Sample generated report (`docs/project_documentation.md`)
14. ✅ Testing guide (`docs/testing_guide.md`)
15. ✅ Professional README.md (this file)
16. ✅ Project documentation (`docs/project_documentation.md`)
17. ✅ University presentation (`docs/presentation.md`, 10 slides)
18. ✅ Viva questions with answers (`docs/viva_questions_answers.md`, 25 Q&A)

---

*Linux System Health Monitor v2.0 — built for a university Computer Science project.*
