# Linux System Health Monitor v2.0 — Viva Questions & Answers

25 likely viva questions with clear answers. Read these before your demonstration.

---

## Section A — Bash Basics

### 1. What is Bash and why did you choose it?

**Answer:** Bash (**B**ourne **A**gain **SH**ell) is the default command-line interpreter on Ubuntu. I chose it because the project's goal was system monitoring — Bash can directly call Linux commands (`free`, `df`, `ps`), needs no compiler or extra software, and is the standard tool for Linux administration scripts.

### 2. What is the purpose of the shebang `#!/bin/bash`?

**Answer:** It must be the very first line of the file. It tells the operating system which interpreter to use to execute the script. Without it, Linux may try to run the file with the default shell and fail on Bash-specific syntax like `[[ ]]` or arrays.

### 3. What is the difference between `echo` and `printf`?

**Answer:** `echo` simply prints text. `printf` is a formatted printer — I used `printf "  %-15s : %s\n" "HOSTNAME" "$value"` to create perfectly aligned columns where labels are padded to 15 characters. That's what makes the dashboard look professional.

### 4. What is command substitution `$( )`?

**Answer:** It runs the command inside the brackets and replaces itself with that command's output. Example: `HOST_NAME=$(hostname)` stores the hostname in the variable. I used it everywhere — dates, file sizes, OS detection.

### 5. Why do you put variables in double quotes like `"$CONFIG_FILE"`?

**Answer:** Quoting keeps a value with spaces as **one** word. This project lives in a folder path containing spaces (`OS lab`, `main project`). Without quotes, Bash would split the path into pieces and the command would fail. This is called "proper quoting" and it's a safety requirement of the project.

### 6. What is the difference between a variable and a function?

**Answer:** A variable is a **container for a value** (`CPU_USAGE=42`). A function is a **named block of reusable code** (`get_cpu_usage() { ... }`). Functions let me write the CPU-measuring logic once and call it from the menu, the dashboard and the report generator.

### 7. What does `local` mean inside a function?

**Answer:** `local` creates a variable that exists only inside that function. When the function ends, the variable disappears. It prevents accidentally overwriting global variables like `$CPU_USAGE`.

---

## Section B — Linux Commands Used

### 8. How do you calculate CPU usage without `top`?

**Answer:** I read `/proc/stat`, which contains CPU counters **since boot**. I read it, wait one second (`sleep 1`), read it again, and compare:

```
CPU% = (busy difference / total difference) × 100
```

where `busy = total − idle`. Two snapshots give the usage **for that one-second window**. This method needs no root and doesn't flicker a live screen like `top` would.

### 9. Which command shows RAM information and what do the columns mean?

**Answer:** `free -m`. Columns: **Total** RAM, **Used** RAM, **Available** RAM (how much is actually free for new programs). My usage formula is `used × 100 ÷ total`. I used `-m` so values are in megabytes, then converted to GB with `awk` because Bash arithmetic only handles whole numbers.

### 10. How does your disk monitoring avoid temporary filesystems?

**Answer:** Two filters:
1. `df -h -x tmpfs -x devtmpfs -x squashfs -x overlay` excludes RAM-disks, kernel filesystems, snap images and docker layers by **type**.
2. A `grep '^/dev/'` filter keeps only rows starting with `/dev/` — real disks like `/dev/sda1`.

Snap loop devices (`/dev/loop0`) are squashfs so they're excluded too. The status check uses the **highest** `Use%` across the remaining filesystems — the worst disk is what matters for health.

### 11. What is load average and how do you explain it to a beginner?

**Answer:** Load average is the average number of processes **waiting** for CPU time over 1, 5 and 15 minutes. Simple rule: if the load is **higher than the number of CPU cores**, the system is overloaded. Example: on a 4-core CPU, load 4.0 = all cores fully busy; load 8.0 = processes are queuing. The 15-minute value tells you the long-term trend.

### 12. What do `ps -eo pid,comm,%cpu,%mem --sort=-%cpu` and `head -6` do?

**Answer:**
- `ps` = list processes
- `-eo` = extended output with chosen columns: PID, name, CPU%, memory%
- `--sort=-%cpu` = sort descending by CPU (`-` means biggest first)
- `head -6` = keep the header row plus 5 processes → exactly the "top 5" the spec requires.

### 13. What is the difference between `grep`, `sed` and `awk`?

**Answer:** All three process text, with different strengths:
- **`grep`** = *search/filter* — keep lines containing a pattern (`grep '^/dev/'`)
- **`sed`** = *stream editor* — replace or trim text (`sed 's/^ *//'` removes leading spaces)
- **`awk`** = *column calculator* — split fields and do math (`awk '{gsub(/%/,"",$5); ...}'` extracts the disk percentage number)

### 14. What does `who -b` show and how is it used?

**Answer:** `who -b` shows the **last system boot** time (e.g. `system boot 2026-12-02 09:10`). I extract the date and time fields with `awk '{print $3" "$4}'` and display them in the uptime section and in reports.

---

## Section C — Health System & Configuration

### 15. Explain your NORMAL / WARNING / CRITICAL classification.

**Answer:** One function, `classify_usage`, holds the whole rule:

```
usage >= critical threshold  →  CRITICAL
usage >= warning  threshold  →  WARNING
otherwise                    →  NORMAL
```

Defaults: warning = 70, critical = 90. So 68% is NORMAL, 75% is WARNING, 95% is CRITICAL. The same function classifies CPU, RAM and Disk — no duplicated logic.

### 16. How is the **overall** system health calculated?

**Answer:** The **worst** status among CPU, RAM and Disk wins. If any resource is CRITICAL, overall is CRITICAL; else if any is WARNING, overall is WARNING; otherwise NORMAL. Two clear `if/elif` checks in `calculate_overall_health()`.

### 17. How does the script read `config/monitor.conf`?

**Answer:** Not with `source` — that would *execute* anything written in the file, which is unsafe. Instead I read it **line by line** and only accept lines matching the strict pattern `KEY=NUMBER` (regex `^[A-Za-z_][A-Za-z0-9_]*=[0-9]+$`). Comments and empty lines are skipped, Windows `\r` is removed.

### 18. What happens if the config file is missing or contains garbage?

**Answer:** The script falls back to built-in defaults (70/90 for all resources) and sets a status message like `Config file invalid - built-in defaults used` which appears in generated reports. Validation also rejects impossible values: anything outside 0–100, or a warning threshold **higher** than the critical threshold.

### 19. How can a user change the thresholds?

**Answer:** `nano config/monitor.conf`, edit lines like `CPU_WARNING_THRESHOLD=70`, save with `Ctrl+O`, `Enter`, `Ctrl+X`. The next run picks up the new values automatically — no restart or recompilation needed.

---

## Section D — Dashboard, Menu & Reports

### 20. How do terminal colors work in your script and how are they disabled?

**Answer:** `init_colors()` uses `tput setaf N` to get color codes. Colors are enabled only when **all** of these are true: stdout is a terminal (`[ -t 1 ]`), `TERM` isn't `dumb`, and the terminal reports ≥ 8 colors. Otherwise every color variable is set to an **empty string**, so the same `echo "${C_RED}text"` lines print plain text. This also keeps redirected output and reports free of escape codes.

### 21. How does the menu handle invalid input?

**Answer:** The menu reads the choice with `read -r CHOICE`, then a `case` statement matches `1`–`10`. The `*)` default branch prints a red `Invalid option: '...'. Please enter a number from 1 to 10.` and waits one second before redisplaying the menu — so bad input never crashes or exits the program. EOF (Ctrl+D) and the `trap` on Ctrl+C both exit cleanly.

### 22. How are report filenames generated and why can reports never be overwritten?

**Answer:** The filename is built with `date '+%Y-%m-%d_%H-%M-%S'` → `HealthReport_2026-12-02_11-30-00.txt`. Because it includes **seconds**, each report gets a unique name. As an extra guarantee, a `while [ -e "$file" ]` loop appends `_2`, `_3`… if a file with that name already exists. The `reports/` folder is created automatically with `mkdir -p` if missing.

### 23. What is a heredoc and where did you use it?

**Answer:** A heredoc writes a long block of text into a file in one operation:

```bash
cat > "$report_file" <<EOF
...
CPU usage : ${CPU_USAGE}%
...
EOF
```

Everything between `<<EOF` and `EOF` is written to the file, with `$variables` and `$(commands)` expanded live. I used it for the whole 12-section report so the report layout stays readable in the source code.

### 24. How does "View Previous Reports" work?

**Answer:** A glob (`reports/HealthReport_*.txt`) collects all report files into a Bash array with `nullglob` (so zero files isn't an error). Files are listed with numbers — alphabetical order equals chronological order because timestamps are fixed-width. The user enters a number and `cat` displays that file; `0` cancels, and non-numeric or out-of-range input shows a friendly error.

---

## Section E — Safety, Testing & Concepts

### 25. Is this tool safe? Does it need root? What can it change?

**Answer:** It is **completely read-only** regarding the system:
- It never modifies settings, never kills processes, never deletes system files, never touches CPU/RAM configuration.
- It does **not** need root — all sources it reads (`/proc/stat`, `free`, `df`, `ps`, `uptime`) are world-readable.
- The only files it creates are its **own reports** inside `reports/`, plus the user's own edits to its **own** config file.
- Every command it runs is one of the 14 standard commands listed in the spec — no third-party dependencies.

**Bonus (how did you test WARNING/CRITICAL without harming the machine?):** by temporarily setting thresholds like `RAM_CRITICAL_THRESHOLD=2` in the config — the *classification logic* is tested instantly and safely, then values are restored to 70/90.

---

## Bonus — Rapid-Fire Questions

| Q | A |
|---|---|
| What does `chmod +x` do? | Adds execute permission so the script can run as `./health_monitor.sh` |
| Why `./health_monitor.sh` and not just `health_monitor.sh`? | `./` means "in the current folder" — Bash doesn't search the current directory for security reasons |
| What does `mkdir -p` do? | Creates folders including parents, and doesn't error if they already exist |
| Why `2>/dev/null`? | Sends error messages to `/dev/null` (the "black hole") so harmless failures don't scare the user |
| What is `/proc`? | A virtual filesystem Linux exposes with live kernel/system data — reading it costs nothing |
| Why head -6 and not head -5? | Row 1 is the header; 6 rows = header + 5 processes |
| What does `-1` do in `ls -1`? | One file per line (machine-friendly list) |
| How do you exit the script safely? | Option 10, or Ctrl+C (trapped), or Ctrl+D at the prompt — all handled |
