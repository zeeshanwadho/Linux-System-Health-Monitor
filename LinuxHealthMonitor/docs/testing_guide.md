# Linux System Health Monitor v2.0 — Testing Guide

12 practical tests covering every feature of the project.

> **Golden rule from the spec:** never artificially overload the computer to force a CRITICAL status. We test WARNING/CRITICAL by changing **config values** (safe, instant, reversible).

**Before you start:**

```bash
cd ~/LinuxHealthMonitor
chmod +x health_monitor.sh
./health_monitor.sh
```

---

## Test 1 — CPU Monitoring

| | |
|---|---|
| **Goal** | CPU usage is measured and displayed correctly |
| **Steps** | Menu → option `2` |
| **Expected** | CPU MODEL, CPU CORES, CPU USAGE (a real %, e.g. 5–40%), STATUS, THRESHOLDS. The screen waits ~1 second — that's the measurement window, not a bug. |
| **Cross-check** | Open a second terminal and run `top -bn1 \| grep "Cpu(s)"` — the value should be close. |

## Test 2 — RAM Monitoring

| | |
|---|---|
| **Goal** | RAM total/used/available/usage from `free` |
| **Steps** | Menu → option `3` |
| **Expected** | TOTAL RAM ≈ your VM's RAM (e.g. 3934 MB for a 4 GB VM), USED + AVAILABLE ≈ TOTAL, RAM USAGE = used/total × 100 (a sane %), STATUS. |
| **Cross-check** | Run `free -m` in another terminal and compare numbers. |

## Test 3 — Disk Monitoring

| | |
|---|---|
| **Goal** | Only real filesystems are listed; temp filesystems excluded |
| **Steps** | Menu → option `4` |
| **Expected** | Rows like `/dev/sda1 ...46% /`. **No** `tmpfs`, `devtmpfs`, `squashfs`, `overlay` or `snap` rows. HIGHEST USAGE = the biggest Use% shown. |
| **Cross-check** | `df -h -x tmpfs -x devtmpfs -x squashfs -x overlay` in another terminal. |

## Test 4 — Uptime Monitoring

| | |
|---|---|
| **Goal** | Uptime and last boot are correct |
| **Steps** | Menu → option `5` |
| **Expected** | UPTIME like `up 2 hours, 15 minutes` and LAST BOOT with a date/time. Load averages show 3 numbers plus the explanation text. |
| **Cross-check** | `uptime` and `who -b` in another terminal. |

## Test 5 — Process Monitoring

| | |
|---|---|
| **Goal** | Top 5 CPU and top 5 RAM processes |
| **Steps** | Menu → option `6` |
| **Expected** | Two tables, each with header `PID COMMAND %CPU %MEM` and exactly **5 data rows**, sorted highest-first. CPU list starts with the most active process; RAM list starts with the biggest memory user. |
| **Cross-check** | `ps -eo pid,comm,%cpu,%mem --sort=-%cpu \| head -6` |

## Test 6 — Normal Health Classification

| | |
|---|---|
| **Goal** | Default thresholds produce NORMAL on a healthy machine |
| **Steps** | 1. Menu → `1` (dashboard) with default config |
| **Expected** | All three resources show `STATUS: NORMAL` in **green**, overall `STATUS: NORMAL`, message `No critical warnings detected.` |
| **Why it's safe** | Normal idle machines are below 70% on all three resources — no artificial load needed. |

## Test 7 — Warning Health Classification (SAFE TEST MODE)

| | |
|---|---|
| **Goal** | Force WARNING by changing config values, **not** by loading the machine |
| **Steps** | 1. `nano config/monitor.conf` <br> 2. Change `CPU_WARNING_THRESHOLD=70` → `CPU_WARNING_THRESHOLD=1` and `CPU_CRITICAL_THRESHOLD=90` → `CPU_CRITICAL_THRESHOLD=99` <br> 3. Save (`Ctrl+O`, `Enter`, `Ctrl+X`) <br> 4. Run `./health_monitor.sh` → option `1` |
| **Expected** | CPU shows `STATUS: WARNING` in **yellow**; overall status WARNING (unless another resource is critical); a warning appears with the real CPU number and a recommendation. |
| **Restore** | Set `CPU_WARNING_THRESHOLD=70` and `CPU_CRITICAL_THRESHOLD=90` back, or re-run and confirm NORMAL. |

## Test 8 — Critical Health Classification (SAFE TEST MODE)

| | |
|---|---|
| **Goal** | Force CRITICAL the safe way |
| **Steps** | 1. In `config/monitor.conf` set: <br> `RAM_WARNING_THRESHOLD=1` <br> `RAM_CRITICAL_THRESHOLD=2` <br> 2. Save and run `./health_monitor.sh` → option `1` (or `8`) |
| **Expected** | RAM shows `STATUS: CRITICAL` in **red** (any real usage ≥ 2%), overall status becomes CRITICAL, red `!! CRITICAL` alert, a disk/RAM-specific recommendation is listed. |
| **Restore** | Set both values back to `70` and `90`. |

> **Rule:** WARNING/CRITICAL must always be tested through thresholds. Overloading a VM with `yes > /dev/null` crashes the demo machine and teaches nothing — thresholds test the *logic*, which is what matters.

## Test 9 — Report Generation

| | |
|---|---|
| **Goal** | A timestamped, complete report is saved |
| **Steps** | Menu → `7` |
| **Expected** | `Report generated successfully!` plus filename `HealthReport_YYYY-MM-DD_HH-MM-SS.txt`, location and byte size. |
| **Verify** | `ls -la reports/` shows the new file. Run option `7` **again** → a second file appears (never overwritten). |
| **Content check** | `cat reports/HealthReport_*.txt` — all 12 sections present, no color escape codes. |

## Test 10 — Previous Report Viewing

| | |
|---|---|
| **Goal** | List and view saved reports |
| **Steps** | 1. Generate at least one report (test 9) <br> 2. Menu → `9` |
| **Expected** | Numbered list with filenames + sizes. Enter `1` → full report content is printed. Enter `0` → cancels. Enter `99` → `Invalid report number.` Enter `abc` → `Invalid input`. |
| **Empty case** | Delete all reports (`rm reports/HealthReport_*.txt`) and choose `9` → `No reports found... Generate your first report using menu option 7.` |

## Test 11 — Invalid Menu Input

| | |
|---|---|
| **Goal** | The program survives bad input |
| **Steps** | At the menu prompt try each of these, one after another: `abc`, `0`, `11`, `-1`, `` (just Enter), `1.5` |
| **Expected** | Every one shows `Invalid option: '...'. Please enter a number from 1 to 10.` (red) and returns to the menu. The program **never crashes and never exits** — only option `10` exits. |
| **Bonus** | Press `Ctrl+C` → `Interrupted by user - exiting safely.` (the trap works) |

## Test 12 — Missing Command Handling

| | |
|---|---|
| **Goal** | The tool warns instead of breaking when a command is absent |
| **Steps (safe simulation)** | 1. `nano health_monitor.sh` <br> 2. In `check_dependencies()`, temporarily change: <br> `local required="free df uptime ps hostname uname awk sed grep date who"` <br> to: <br> `local required="free df uptime ps hostname uname awk sed grep date who notacommand"` <br> 3. Save and run the script |
| **Expected** | At startup: `WARNING: missing command(s): notacommand` + install hint + `The tool will continue...`. The menu still works and all sections still display. |
| **Restore** | Remove ` notacommand` from the line and save. |
| **Real case** | On a minimal install without `procps` you would see `missing command(s): free` — then `sudo apt install procps` fixes it. |

---

## Quick Smoke Test (2 minutes, run before submission)

```bash
cd ~/LinuxHealthMonitor
bash -n health_monitor.sh      # 1) syntax check -> no output = OK
chmod +x health_monitor.sh     # 2) execute permission
./health_monitor.sh            # 3) start
```

Then in the menu: `1` (dashboard) → `2` → `3` → `4` → `5` → `6` → `xyz` (invalid) → `7` (report) → `9` (view) → `10` (exit).

| Check | Pass criteria |
|---|---|
| Syntax check | No output, exit code 0 |
| All sections | 8 monitoring sections display real data |
| Status colors | Green/yellow/red appear correctly (or plain text if terminal has no color) |
| Report | File created with timestamp, never overwrites an older one |
| Invalid input | Friendly red error, menu returns |
| Exit | Clean goodbye message, back to shell prompt |
| Safety | `git status`/system unchanged — tool wrote only inside `reports/` |

---

## Error-Handling Test Matrix

| Scenario | How to test | Expected behavior |
|---|---|---|
| Missing config file | `mv config/monitor.conf config/backup.conf`, run | Uses built-in 70/90 defaults, `CONFIG_STATUS` says so |
| Broken config values | Set `CPU_WARNING_THRESHOLD=abc` | Falls back to defaults, "Config file invalid" |
| Warning > critical | Set warning=95, critical=50 | Falls back to defaults (validation rejects it) |
| Wrong folder | `cd /tmp` then `./health_monitor.sh` | `No such file or directory` → `cd ~/LinuxHealthMonitor` fixes it |
| No execute permission | `chmod -x health_monitor.sh`, run | `Permission denied` → `chmod +x` fixes it |
| CRLF line endings | (Windows-edited file) run | `bad interpreter: ^M` → `sed -i 's/\r$//' health_monitor.sh` |
| Ctrl+C during run | press Ctrl+C | Clean "exiting safely" message |
| Ctrl+D at menu | press Ctrl+D | Clean "Goodbye!" exit (no infinite loop) |
