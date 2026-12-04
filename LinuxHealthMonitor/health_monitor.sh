#!/bin/bash
# =====================================================================
#  Linux System Health Monitor - Version 2.0
# ---------------------------------------------------------------------
#  File        : health_monitor.sh
#  Platform    : Ubuntu Linux
#  Language    : Bash Shell Scripting
#  Mode        : READ-ONLY - never modifies system settings,
#                never kills processes, never needs root privileges.
#
#  PHASES IMPLEMENTED:
#    Phase 3 : Basic script structure (shebang, variables, functions)
#    Phase 4 : System resource monitoring (CPU/RAM/disk/uptime/...)
#    Phase 5 : Health thresholds + NORMAL/WARNING/CRITICAL status
#    Phase 6 : Professional dashboard + interactive menu (10 options)
#    Phase 7 : Automatic timestamped report generation
# =====================================================================

# ---------- PROJECT VARIABLES ----------
PROJECT_NAME="LINUX SYSTEM HEALTH MONITOR"
PROJECT_VERSION="2.0"
LINE="========================================================"
SEP="--------------------------------------------------------"

# ---------- PATHS (relative to this script's own folder) ----------
# This makes the script work no matter which folder you run it from.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/config/monitor.conf"
REPORTS_DIR="$SCRIPT_DIR/reports"

# ---------- DEFAULT THRESHOLDS (used if config file is missing) ----------
CPU_WARNING_THRESHOLD=70
CPU_CRITICAL_THRESHOLD=90
RAM_WARNING_THRESHOLD=70
RAM_CRITICAL_THRESHOLD=90
DISK_WARNING_THRESHOLD=70
DISK_CRITICAL_THRESHOLD=90
CONFIG_STATUS="Built-in defaults (config file not loaded)"

# ---------- COLORS (initialized by init_colors) ----------
C_RED="" C_GREEN="" C_YELLOW="" C_CYAN="" C_WHITE="" C_BOLD="" C_RESET=""
COLOR_ENABLED=0

# ---------- COLLECTED SYSTEM VALUES ----------
HOST_NAME="Unknown"
OS_NAME="Unknown"
KERNEL_VER="Unknown"
ARCH="Unknown"
CURRENT_USER="Unknown"
CURRENT_DATE="Unknown"

CPU_USAGE=0
CPU_MODEL="Unknown"
CPU_CORES=0
CPU_STATUS="NORMAL"

MEM_TOTAL=0
MEM_USED=0
MEM_AVAILABLE=0
MEM_USAGE=0
MEM_TOTAL_GB="0.0"
MEM_USED_GB="0.0"
MEM_AVAILABLE_GB="0.0"
RAM_STATUS="NORMAL"

DISK_REPORT=""
DISK_MAX=0
DISK_STATUS="NORMAL"

UPTIME_STR="Unknown"
LAST_BOOT="Unknown"
LOAD_1="N/A"
LOAD_5="N/A"
LOAD_15="N/A"

TOP_CPU_TABLE=""
TOP_RAM_TABLE=""
NETWORK_INFO="Unavailable"
FAILED_SERVICES="Unavailable"

OVERALL_STATUS="NORMAL"
WARNINGS=()
RECOMMENDATIONS=()
REPORT_LAST_FILE=""


# =====================================================================
#  SECTION 1 : BASIC UI HELPER FUNCTIONS
# =====================================================================

# Sets terminal colors. Colors are DISABLED automatically when:
#   - stdout is not a terminal (e.g. output redirected to a file)
#   - terminal does not support at least 8 colors
init_colors() {
    local ncolors=0
    if [ -t 1 ] && [ "${TERM:-xterm}" != "dumb" ] && command -v tput >/dev/null 2>&1; then
        ncolors=$(tput colors 2>/dev/null || echo 0)
    fi
    case "$ncolors" in
        ''|*[!0-9]*) ncolors=0 ;;
    esac

    if [ "$ncolors" -ge 8 ]; then
        C_RED=$(tput setaf 1)
        C_GREEN=$(tput setaf 2)
        C_YELLOW=$(tput setaf 3)
        C_CYAN=$(tput setaf 6)
        C_WHITE=$(tput setaf 7)
        C_BOLD=$(tput bold)
        C_RESET=$(tput sgr0)
        COLOR_ENABLED=1
    fi
}

# Prints the project title banner
show_header() {
    clear 2>/dev/null || true
    echo "${C_CYAN}${LINE}${C_RESET}"
    echo "${C_CYAN}             $PROJECT_NAME${C_RESET}"
    echo "${C_CYAN}                   VERSION $PROJECT_VERSION${C_RESET}"
    echo "${C_CYAN}${LINE}${C_RESET}"
}

# Prints a section heading with separator lines
print_section() {
    echo ""
    echo "$SEP"
    echo "${C_CYAN}  $1${C_RESET}"
    echo "$SEP"
}

# Prints a status word with the correct color
#   NORMAL = green, WARNING = yellow, CRITICAL = red
color_status() {
    case "$1" in
        NORMAL)   printf '%s%s%s' "$C_GREEN" "$1" "$C_RESET" ;;
        WARNING)  printf '%s%s%s' "$C_YELLOW" "$1" "$C_RESET" ;;
        CRITICAL) printf '%s%s%s' "$C_RED" "$1" "$C_RESET" ;;
        *)        printf '%s' "$1" ;;
    esac
}

# Prints a colored alert line for WARNING / CRITICAL status
print_alert() {
    local status="$1"
    local label="$2"
    if [ "$status" = "WARNING" ]; then
        echo ""
        echo "  ${C_YELLOW}! WARNING: $label usage is high. Take action soon.${C_RESET}"
    elif [ "$status" = "CRITICAL" ]; then
        echo ""
        echo "  ${C_RED}!! CRITICAL: $label usage is dangerously high. Action needed now!${C_RESET}"
    fi
}

# Waits for the user to press Enter before returning to the menu
pause_screen() {
    echo ""
    read -r -p "Press Enter to return to the main menu..." _dummy || true
}


# =====================================================================
#  SECTION 2 : DEPENDENCY CHECK + CONFIGURATION LOADING (Phase 5)
# =====================================================================

# Checks that every command used by this script exists.
# READ-ONLY tool: it only WARNS, it never installs or changes anything.
check_dependencies() {
    local required="free df uptime ps hostname uname awk sed grep date who"
    local optional="hostnamectl lsb_release tput"
    local missing=""
    local c

    for c in $required $optional; do
        if ! command -v "$c" >/dev/null 2>&1; then
            missing="$missing $c"
        fi
    done

    if [ -n "$missing" ]; then
        echo "${C_YELLOW}WARNING: missing command(s):$missing${C_RESET}"
        echo "Install them with: sudo apt install procps coreutils lsb-release"
        echo "The tool will continue, but some sections may show limited data."
        echo ""
    fi
    return 0
}

# Loads thresholds from config/monitor.conf SAFELY.
# Instead of 'source' (which could execute harmful lines), every line is
# checked: only lines like  KEY=NUMBER  are accepted.
# If the file is missing or invalid -> built-in defaults are used.
load_config() {
    # 1) Start with built-in defaults
    CPU_WARNING_THRESHOLD=70
    CPU_CRITICAL_THRESHOLD=90
    RAM_WARNING_THRESHOLD=70
    RAM_CRITICAL_THRESHOLD=90
    DISK_WARNING_THRESHOLD=70
    DISK_CRITICAL_THRESHOLD=90
    CONFIG_STATUS="Built-in defaults (config file not loaded)"

    if [ ! -f "$CONFIG_FILE" ]; then
        return 1
    fi

    # 2) Parse the file line by line
    local v_cpu_w=70 v_cpu_c=90
    local v_ram_w=70 v_ram_c=90
    local v_disk_w=70 v_disk_c=90
    local line key value valid=1 parsed=0

    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"                       # remove Windows CR characters
        if [[ "$line" =~ ^[[:space:]]*$ ]]; then continue; fi   # skip empty lines
        if [[ "$line" =~ ^[[:space:]]*# ]]; then continue; fi   # skip comments

        if [[ "$line" =~ ^([A-Za-z_][A-Za-z0-9_]*)=([0-9]+)$ ]]; then
            key="${BASH_REMATCH[1]}"
            value="${BASH_REMATCH[2]}"
            case "$key" in
                CPU_WARNING_THRESHOLD)  v_cpu_w="$value";  parsed=$((parsed+1)) ;;
                CPU_CRITICAL_THRESHOLD) v_cpu_c="$value";  parsed=$((parsed+1)) ;;
                RAM_WARNING_THRESHOLD)  v_ram_w="$value";  parsed=$((parsed+1)) ;;
                RAM_CRITICAL_THRESHOLD) v_ram_c="$value";  parsed=$((parsed+1)) ;;
                DISK_WARNING_THRESHOLD) v_disk_w="$value";  parsed=$((parsed+1)) ;;
                DISK_CRITICAL_THRESHOLD) v_disk_c="$value"; parsed=$((parsed+1)) ;;
                # unknown keys are simply ignored
            esac
        else
            # Not a comment, not empty, not KEY=NUMBER -> broken file
            if [[ "$line" =~ [A-Za-z0-9] ]]; then
                valid=0
            fi
        fi
    done < "$CONFIG_FILE"

    # 3) Validate: values must be 0-100 and warning must be <= critical
    if [ "$valid" -eq 1 ]; then
        for v in "$v_cpu_w" "$v_cpu_c" "$v_ram_w" "$v_ram_c" "$v_disk_w" "$v_disk_c"; do
            if [ "$v" -lt 0 ] || [ "$v" -gt 100 ]; then
                valid=0
            fi
        done
    fi
    if [ "$valid" -eq 1 ]; then
        if [ "$v_cpu_w" -gt "$v_cpu_c" ] || [ "$v_ram_w" -gt "$v_ram_c" ] || [ "$v_disk_w" -gt "$v_disk_c" ]; then
            valid=0
        fi
    fi

    # 4) Apply or fall back
    if [ "$valid" -eq 1 ] && [ "$parsed" -gt 0 ]; then
        CPU_WARNING_THRESHOLD=$v_cpu_w
        CPU_CRITICAL_THRESHOLD=$v_cpu_c
        RAM_WARNING_THRESHOLD=$v_ram_w
        RAM_CRITICAL_THRESHOLD=$v_ram_c
        DISK_WARNING_THRESHOLD=$v_disk_w
        DISK_CRITICAL_THRESHOLD=$v_disk_c
        CONFIG_STATUS="Loaded from config/monitor.conf ($parsed thresholds)"
        return 0
    fi

    CONFIG_STATUS="Config file invalid - built-in defaults used"
    return 2
}


# =====================================================================
#  SECTION 3 : DATA COLLECTION FUNCTIONS (Phase 4)
#  These functions only COLLECT data into global variables.
# =====================================================================

# Collects hostname, OS, kernel, architecture, date and user
get_system_info() {
    HOST_NAME=$(hostname 2>/dev/null)
    [ -z "$HOST_NAME" ] && HOST_NAME="Unknown"

    # Try 3 sources for OS name until one works
    OS_NAME=$(hostnamectl 2>/dev/null | grep 'Operating System' | cut -d: -f2- | sed 's/^ *//')
    if [ -z "$OS_NAME" ]; then
        OS_NAME=$(lsb_release -ds 2>/dev/null)
    fi
    if [ -z "$OS_NAME" ]; then
        OS_NAME=$(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d'"' -f2)
    fi
    [ -z "$OS_NAME" ] && OS_NAME="Unknown Linux"

    KERNEL_VER=$(uname -r 2>/dev/null)
    [ -z "$KERNEL_VER" ] && KERNEL_VER="Unknown"

    ARCH=$(uname -m 2>/dev/null)
    [ -z "$ARCH" ] && ARCH="Unknown"

    CURRENT_DATE=$(date 2>/dev/null)
    CURRENT_USER=$(whoami 2>/dev/null)
    [ -z "$CURRENT_USER" ] && CURRENT_USER="Unknown"
}

# Measures CPU usage by reading /proc/stat twice, 1 second apart.
# CPU% = (busy time / total time) x 100
get_cpu_usage() {
    CPU_USAGE=0
    local sample1 sample2 total1 total2 idle1 idle2 total_delta idle_delta

    # Read exactly the aggregate CPU counters. Linux exposes 10 fields;
    # guest/guest_nice are already included in user/nice, so do not add them.
    read_cpu_counters() {
        awk '$1 == "cpu" {
            total=0
            for (i=2; i<=9; i++) total += $i
            idle=$5+$6
            printf "%.0f %.0f\n", total, idle
            exit
        }' /proc/stat 2>/dev/null
    }

    if [ -r /proc/stat ]; then
        sample1=$(read_cpu_counters)
        read -r total1 idle1 <<< "$sample1"
        if [[ "$total1" =~ ^[0-9]+$ && "$idle1" =~ ^[0-9]+$ ]]; then
            sleep 1
            sample2=$(read_cpu_counters)
            read -r total2 idle2 <<< "$sample2"
            if [[ "$total2" =~ ^[0-9]+$ && "$idle2" =~ ^[0-9]+$ ]]; then
                total_delta=$((total2 - total1))
                idle_delta=$((idle2 - idle1))
                if [ "$total_delta" -gt 0 ] && [ "$idle_delta" -ge 0 ]; then
                    CPU_USAGE=$(((total_delta - idle_delta) * 100 / total_delta))
                    (( CPU_USAGE < 0 )) && CPU_USAGE=0
                    (( CPU_USAGE > 100 )) && CPU_USAGE=100
                fi
            fi
        fi
    fi

    CPU_MODEL=$(awk -F: '/model name/ {gsub(/^[ \t]+/, "", $2); print $2; exit}' /proc/cpuinfo 2>/dev/null)
    CPU_CORES=$(getconf _NPROCESSORS_ONLN 2>/dev/null)
    [[ "$CPU_CORES" =~ ^[0-9]+$ ]] || CPU_CORES=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)
    [[ "$CPU_CORES" =~ ^[0-9]+$ ]] || CPU_CORES=0
    [ -z "$CPU_MODEL" ] && CPU_MODEL="Unknown"
}

# Collects RAM total / used / available using 'free -m'
get_ram_usage() {
    local mem_line
    mem_line=$(free -m 2>/dev/null | awk '$1 == "Mem:" {print $2, $3, $7; exit}')
    read -r MEM_TOTAL MEM_USED MEM_AVAILABLE <<< "$mem_line"

    if [[ "$MEM_TOTAL" =~ ^[0-9]+$ && "$MEM_USED" =~ ^[0-9]+$ && "$MEM_AVAILABLE" =~ ^[0-9]+$ ]] && [ "$MEM_TOTAL" -gt 0 ]; then
        MEM_USAGE=$((MEM_USED * 100 / MEM_TOTAL))
        (( MEM_USAGE > 100 )) && MEM_USAGE=100
    else
        MEM_TOTAL=0 MEM_USED=0 MEM_AVAILABLE=0 MEM_USAGE=0
    fi

    MEM_TOTAL_GB=$(awk -v m="$MEM_TOTAL" 'BEGIN{printf "%.1f", m/1024}')
    MEM_USED_GB=$(awk -v m="$MEM_USED" 'BEGIN{printf "%.1f", m/1024}')
    MEM_AVAILABLE_GB=$(awk -v m="$MEM_AVAILABLE" 'BEGIN{printf "%.1f", m/1024}')
}

# Collects disk usage of real filesystems only.
# Excluded: tmpfs (RAM disks), devtmpfs (kernel), squashfs (snaps/ISO),
#           overlay (docker layers).
get_disk_usage() {
    local raw
    raw=$(df -P -h -x tmpfs -x devtmpfs -x squashfs -x overlay 2>/dev/null)

    DISK_REPORT=$(echo "$raw" | grep -E '^(Filesystem|/dev/)')
    DISK_MAX=$(echo "$raw" | awk 'NR>1 && $1 ~ /^\/dev\// {
        gsub(/%/, "", $5)
        if ($5+0 > m) m = $5+0
    } END { print m+0 }')

    [ -z "$DISK_MAX" ] && DISK_MAX=0
}

# Collects uptime and last boot time
get_uptime() {
    UPTIME_STR=$(uptime -p 2>/dev/null)
    if [ -z "$UPTIME_STR" ]; then
        UPTIME_STR=$(uptime 2>/dev/null | sed 's/.*up *//; s/, *[0-9]* user.*//')
    fi
    [ -z "$UPTIME_STR" ] && UPTIME_STR="Unknown"

    LAST_BOOT=$(who -b 2>/dev/null | awk '{print $3" "$4}')
    [ -z "$LAST_BOOT" ] && LAST_BOOT="Unknown"
}

# Collects 1, 5 and 15 minute load averages from uptime
get_load_average() {
    local loads
    loads=$(uptime 2>/dev/null | sed 's/.*load average[s]*: *//' | tr -d ' ')
    LOAD_1=$(echo "$loads"  | cut -d',' -f1)
    LOAD_5=$(echo "$loads"  | cut -d',' -f2)
    LOAD_15=$(echo "$loads" | cut -d',' -f3)

    [ -z "$LOAD_1" ]  && LOAD_1="N/A"
    [ -z "$LOAD_5" ]  && LOAD_5="N/A"
    [ -z "$LOAD_15" ] && LOAD_15="N/A"
}

# Collects the top 5 CPU-consuming processes (header + 5 rows)
get_top_cpu_processes() {
    TOP_CPU_TABLE=$(ps -eo pid,comm,%cpu,%mem --sort=-%cpu 2>/dev/null | head -6)
    [ -z "$TOP_CPU_TABLE" ] && TOP_CPU_TABLE="  (process information unavailable)"
}

# Collects the top 5 RAM-consuming processes (header + 5 rows)
get_top_ram_processes() {
    TOP_RAM_TABLE=$(ps -eo pid,comm,%cpu,%mem --sort=-%mem 2>/dev/null | head -6)
    [ -z "$TOP_RAM_TABLE" ] && TOP_RAM_TABLE="  (process information unavailable)"
}

# Read-only network overview: addresses, default route and DNS servers.
get_network_info() {
    local addresses route dns
    if command -v ip >/dev/null 2>&1; then
        addresses=$(ip -brief address 2>/dev/null | awk '$1 != "lo" {print "  " $0}')
        route=$(ip route show default 2>/dev/null | head -1)
    else
        addresses="ip command not installed"
        route="Unavailable"
    fi
    dns=$(awk '/^nameserver/ {print "  " $2}' /etc/resolv.conf 2>/dev/null | head -5)
    [ -z "$addresses" ] && addresses="  No active network interfaces found"
    [ -z "$route" ] && route="Unavailable"
    [ -z "$dns" ] && dns="  Not configured"
    NETWORK_INFO=$(printf 'Network interfaces:\n%s\nDefault route: %s\nDNS servers:\n%s' "$addresses" "$route" "$dns")
}

# Reports failed systemd services without attempting to start/stop anything.
get_failed_services() {
    if command -v systemctl >/dev/null 2>&1; then
        FAILED_SERVICES=$(systemctl --failed --no-legend --no-pager 2>/dev/null | head -10)
        [ -z "$FAILED_SERVICES" ] && FAILED_SERVICES="No failed services reported (or systemd unavailable)."
    else
        FAILED_SERVICES="systemctl not available on this system."
    fi
}

# Runs every collector in one call
collect_all() {
    get_system_info
    get_cpu_usage
    get_ram_usage
    get_disk_usage
    get_uptime
    get_load_average
    get_top_cpu_processes
    get_top_ram_processes
    get_network_info
    get_failed_services
    check_cpu_status
    check_ram_status
    check_disk_status
    calculate_overall_health
    collect_warnings_and_recommendations
}


# =====================================================================
#  SECTION 4 : HEALTH STATUS FUNCTIONS (Phase 5)
# =====================================================================

# Classifies a usage value using the three-level threshold rule:
#   usage >= critical      -> CRITICAL
#   usage >= warning       -> WARNING
#   anything else          -> NORMAL
classify_usage() {
    local usage="$1"
    local warn="$2"
    local crit="$3"

    if ! [[ "$usage" =~ ^[0-9]+$ && "$warn" =~ ^[0-9]+$ && "$crit" =~ ^[0-9]+$ ]]; then
        echo "NORMAL"
        return
    fi

    if [ "$usage" -ge "$crit" ]; then
        echo "CRITICAL"
    elif [ "$usage" -ge "$warn" ]; then
        echo "WARNING"
    else
        echo "NORMAL"
    fi
}

check_cpu_status() {
    CPU_STATUS=$(classify_usage "$CPU_USAGE" "$CPU_WARNING_THRESHOLD" "$CPU_CRITICAL_THRESHOLD")
}

check_ram_status() {
    RAM_STATUS=$(classify_usage "$MEM_USAGE" "$RAM_WARNING_THRESHOLD" "$RAM_CRITICAL_THRESHOLD")
}

check_disk_status() {
    DISK_STATUS=$(classify_usage "$DISK_MAX" "$DISK_WARNING_THRESHOLD" "$DISK_CRITICAL_THRESHOLD")
}

# Overall health = the WORST status among CPU, RAM and Disk
calculate_overall_health() {
    OVERALL_STATUS="NORMAL"

    if [ "$CPU_STATUS" = "CRITICAL" ] || [ "$RAM_STATUS" = "CRITICAL" ] || [ "$DISK_STATUS" = "CRITICAL" ]; then
        OVERALL_STATUS="CRITICAL"
    elif [ "$CPU_STATUS" = "WARNING" ] || [ "$RAM_STATUS" = "WARNING" ] || [ "$DISK_STATUS" = "WARNING" ]; then
        OVERALL_STATUS="WARNING"
    fi
}

# Builds the WARNINGS and RECOMMENDATIONS lists
collect_warnings_and_recommendations() {
    WARNINGS=()
    RECOMMENDATIONS=()

    if [ "$CPU_STATUS" != "NORMAL" ]; then
        WARNINGS+=("CPU usage is ${CPU_USAGE}% - ${CPU_STATUS} (warning at ${CPU_WARNING_THRESHOLD}%, critical at ${CPU_CRITICAL_THRESHOLD}%)")
        if [ "$CPU_STATUS" = "CRITICAL" ]; then
            RECOMMENDATIONS+=("CPU CRITICAL: check top CPU processes (menu option 6) and close heavy applications now.")
        else
            RECOMMENDATIONS+=("CPU WARNING: avoid running many heavy applications at the same time.")
        fi
    fi

    if [ "$RAM_STATUS" != "NORMAL" ]; then
        WARNINGS+=("RAM usage is ${MEM_USAGE}% - ${RAM_STATUS} (used ${MEM_USED} MB of ${MEM_TOTAL} MB)")
        if [ "$RAM_STATUS" = "CRITICAL" ]; then
            RECOMMENDATIONS+=("RAM CRITICAL: close unused applications immediately to free memory.")
        else
            RECOMMENDATIONS+=("RAM WARNING: close unused applications to free memory soon.")
        fi
    fi

    if [ "$DISK_STATUS" != "NORMAL" ]; then
        WARNINGS+=("Disk usage is ${DISK_MAX}% - ${DISK_STATUS} (highest mounted filesystem)")
        if [ "$DISK_STATUS" = "CRITICAL" ]; then
            RECOMMENDATIONS+=("Disk CRITICAL: free space now - clear logs (/var/log), caches and old files.")
        else
            RECOMMENDATIONS+=("Disk WARNING: clean up old files, logs and temporary data soon.")
        fi
    fi

    if [ ${#RECOMMENDATIONS[@]} -eq 0 ]; then
        RECOMMENDATIONS+=("All monitored resources are within normal limits. Keep monitoring regularly.")
    fi
}


# =====================================================================
#  SECTION 5 : DISPLAY FUNCTIONS (Phase 6 - Dashboard)
# =====================================================================

# Full-screen professional dashboard (menu option 1)
show_dashboard() {
    echo "${C_CYAN}${LINE}${C_RESET}"
    echo "${C_CYAN}             $PROJECT_NAME${C_RESET}"
    echo "${C_CYAN}                   VERSION $PROJECT_VERSION${C_RESET}"
    echo "${C_CYAN}${LINE}${C_RESET}"
    echo "HOSTNAME       : $HOST_NAME"
    echo "OS             : $OS_NAME"
    echo "DATE & TIME    : $CURRENT_DATE"
    echo "UPTIME         : $UPTIME_STR"
    echo "$SEP"
    echo "${C_CYAN}                    RESOURCE MONITOR${C_RESET}"
    echo "$SEP"
    printf "CPU USAGE      : %-8s STATUS: " "${CPU_USAGE}%"
    color_status "$CPU_STATUS"
    echo ""
    printf "RAM USAGE      : %-8s STATUS: " "${MEM_USAGE}%"
    color_status "$RAM_STATUS"
    echo ""
    printf "DISK USAGE     : %-8s STATUS: " "${DISK_MAX}%"
    color_status "$DISK_STATUS"
    echo ""
    echo "$SEP"
    echo "${C_CYAN}                    SYSTEM LOAD${C_RESET}"
    echo "$SEP"
    echo "1 MINUTE       : $LOAD_1"
    echo "5 MINUTES      : $LOAD_5"
    echo "15 MINUTES     : $LOAD_15"
    echo "$SEP"
    echo "${C_CYAN}                 OVERALL SYSTEM HEALTH${C_RESET}"
    echo "$SEP"
    printf "STATUS         : "
    color_status "$OVERALL_STATUS"
    echo ""
    echo ""
    if [ ${#WARNINGS[@]} -eq 0 ]; then
        echo "  No critical warnings detected."
    else
        local i=1
        local w
        for w in "${WARNINGS[@]}"; do
            echo "  [$i] $w"
            i=$((i+1))
        done
    fi
    echo "${C_CYAN}${LINE}${C_RESET}"
}

# Detailed system information block
show_system_info_full() {
    print_section "SYSTEM INFORMATION"
    printf "  %-15s : %s\n" "HOSTNAME"     "$HOST_NAME"
    printf "  %-15s : %s\n" "OS"           "$OS_NAME"
    printf "  %-15s : %s\n" "KERNEL"       "$KERNEL_VER"
    printf "  %-15s : %s\n" "ARCHITECTURE" "$ARCH"
    printf "  %-15s : %s\n" "DATE & TIME"  "$CURRENT_DATE"
    printf "  %-15s : %s\n" "LOGGED USER"  "$CURRENT_USER"
}

# Detailed CPU section (menu option 2)
show_cpu_info() {
    print_section "CPU INFORMATION"
    printf "  %-15s : %s\n"   "CPU MODEL" "$CPU_MODEL"
    printf "  %-15s : %s\n"   "CPU CORES" "$CPU_CORES"
    printf "  %-15s : %s%%\n" "CPU USAGE" "$CPU_USAGE"
    printf "  %-15s : "       "STATUS"
    color_status "$CPU_STATUS"
    echo ""
    printf "  %-15s : warning at %s%%, critical at %s%%\n" "THRESHOLDS" "$CPU_WARNING_THRESHOLD" "$CPU_CRITICAL_THRESHOLD"
    print_alert "$CPU_STATUS" "CPU"
    if [ "$CPU_STATUS" != "NORMAL" ]; then
        echo "  Recommendation: open menu option 6 and close the heaviest processes."
    fi
}

# Detailed RAM section (menu option 3)
show_ram_info() {
    print_section "RAM INFORMATION"
    printf "  %-15s : %s MB (%s GB)\n" "TOTAL RAM"     "$MEM_TOTAL"    "$MEM_TOTAL_GB"
    printf "  %-15s : %s MB (%s GB)\n" "USED RAM"      "$MEM_USED"     "$MEM_USED_GB"
    printf "  %-15s : %s MB (%s GB)\n" "AVAILABLE RAM" "$MEM_AVAILABLE" "$MEM_AVAILABLE_GB"
    printf "  %-15s : %s%%\n"          "RAM USAGE"     "$MEM_USAGE"
    printf "  %-15s : "                "STATUS"
    color_status "$RAM_STATUS"
    echo ""
    printf "  %-15s : warning at %s%%, critical at %s%%\n" "THRESHOLDS" "$RAM_WARNING_THRESHOLD" "$RAM_CRITICAL_THRESHOLD"
    print_alert "$RAM_STATUS" "RAM"
    if [ "$RAM_STATUS" != "NORMAL" ]; then
        echo "  Recommendation: close unused applications to free memory."
    fi
}

# Detailed Disk section (menu option 4)
show_disk_info() {
    print_section "DISK INFORMATION"
    if [ -n "$DISK_REPORT" ]; then
        echo "$DISK_REPORT" | sed 's/^/  /'
    else
        echo "  (no disk information available)"
    fi
    echo ""
    printf "  %-15s : %s%%\n" "HIGHEST USAGE" "$DISK_MAX"
    printf "  %-15s : "        "STATUS"
    color_status "$DISK_STATUS"
    echo ""
    printf "  %-15s : warning at %s%%, critical at %s%%\n" "THRESHOLDS" "$DISK_WARNING_THRESHOLD" "$DISK_CRITICAL_THRESHOLD"
    echo "  Note: temporary filesystems (tmpfs, devtmpfs, squashfs,"
    echo "        overlay) are excluded from this check."
    print_alert "$DISK_STATUS" "Disk"
    if [ "$DISK_STATUS" != "NORMAL" ]; then
        echo "  Recommendation: delete old files and clear logs/cache to free space."
    fi
}

# Uptime + load average with explanation (menu option 5)
show_uptime_info() {
    print_section "SYSTEM UPTIME"
    printf "  %-15s : %s\n" "UPTIME"    "$UPTIME_STR"
    printf "  %-15s : %s\n" "LAST BOOT" "$LAST_BOOT"
    print_section "LOAD AVERAGE"
    printf "  %-15s : %s\n" "1 MINUTE"   "$LOAD_1"
    printf "  %-15s : %s\n" "5 MINUTES"  "$LOAD_5"
    printf "  %-15s : %s\n" "15 MINUTES" "$LOAD_15"
    echo ""
    echo "  What is load average?"
    echo "    It shows the average number of processes waiting for CPU time."
    echo "    1 minute  = short-term load"
    echo "    5 minutes = medium-term load"
    echo "    15 minutes = long-term trend"
    echo "    Rule of thumb: if load is higher than the number of CPU"
    echo "    cores, the system is overloaded."
}

# Top 5 CPU + Top 5 RAM processes (menu option 6)
show_top_processes() {
    print_section "TOP 5 CPU CONSUMING PROCESSES"
    echo "  (sorted by CPU %, highest first)"
    echo ""
    echo "$TOP_CPU_TABLE" | sed 's/^/  /'
    print_section "TOP 5 RAM CONSUMING PROCESSES"
    echo "  (sorted by RAM %, highest first)"
    echo ""
    echo "$TOP_RAM_TABLE" | sed 's/^/  /'
}

show_network_info() {
    print_section "NETWORK INFORMATION"
    printf '%s\n' "$NETWORK_INFO"
}

show_failed_services() {
    print_section "FAILED SYSTEMD SERVICES (READ-ONLY)"
    printf '%s\n' "$FAILED_SERVICES"
    echo "  Note: this check only reads service status; it does not change services."
}

# Runs EVERY check and shows detailed results (menu option 8)
show_all_checks() {
    show_header
    show_system_info_full
    show_cpu_info
    show_ram_info
    show_disk_info
    show_uptime_info
    show_top_processes

    print_section "HEALTH CHECK RESULTS"
    printf "  %-6s : %s%%   STATUS: " "CPU" "$CPU_USAGE"
    color_status "$CPU_STATUS"
    printf "   (warning>=%s%% critical>=%s%%)\n" "$CPU_WARNING_THRESHOLD" "$CPU_CRITICAL_THRESHOLD"

    printf "  %-6s : %s%%   STATUS: " "RAM" "$MEM_USAGE"
    color_status "$RAM_STATUS"
    printf "   (warning>=%s%% critical>=%s%%)\n" "$RAM_WARNING_THRESHOLD" "$RAM_CRITICAL_THRESHOLD"

    printf "  %-6s : %s%%   STATUS: " "DISK" "$DISK_MAX"
    color_status "$DISK_STATUS"
    printf "   (warning>=%s%% critical>=%s%%)\n" "$DISK_WARNING_THRESHOLD" "$DISK_CRITICAL_THRESHOLD"

    printf "  %-6s : %s / %s / %s   STATUS: INFO\n" "LOAD" "$LOAD_1" "$LOAD_5" "$LOAD_15"
    printf "  %-6s : %s   STATUS: INFO\n" "UPTIME" "$UPTIME_STR"

    print_section "WARNINGS"
    if [ ${#WARNINGS[@]} -eq 0 ]; then
        echo "  None. No warnings detected."
    else
        local i=1
        local w
        for w in "${WARNINGS[@]}"; do
            printf "  [%d] %s\n" "$i" "$w"
            i=$((i+1))
        done
    fi

    print_section "RECOMMENDATIONS"
    local j=1
    local r
    for r in "${RECOMMENDATIONS[@]}"; do
        printf "  [%d] %s\n" "$j" "$r"
        j=$((j+1))
    done

    print_section "OVERALL SYSTEM HEALTH"
    printf "  STATUS : "
    color_status "$OVERALL_STATUS"
    echo ""
}


# =====================================================================
#  SECTION 6 : REPORT GENERATION (Phase 7)
# =====================================================================

# Creates a unique timestamped report inside reports/.
# Filename example: HealthReport_2026-12-02_11-30-00.txt
# Reports are NEVER overwritten - a counter is added if needed.
generate_report() {
    mkdir -p "$REPORTS_DIR" 2>/dev/null
    if [ ! -d "$REPORTS_DIR" ]; then
        echo "  ${C_RED}Error: cannot create reports directory: $REPORTS_DIR${C_RESET}"
        return 1
    fi

    local ts report_file n
    ts=$(date '+%Y-%m-%d_%H-%M-%S')
    report_file="$REPORTS_DIR/HealthReport_${ts}.txt"
    n=2
    while [ -e "$report_file" ]; do
        report_file="$REPORTS_DIR/HealthReport_${ts}_${n}.txt"
        n=$((n+1))
    done

    # Build warnings / recommendations text blocks
    local warn_text="" rec_text=""
    if [ ${#WARNINGS[@]} -eq 0 ]; then
        warn_text="  None. No warnings detected."
    else
        local i=1 w first=1
        for w in "${WARNINGS[@]}"; do
            if [ "$first" -eq 1 ]; then first=0; else warn_text+=$'\n'; fi
            warn_text="${warn_text}  [$i] $w"
            i=$((i+1))
        done
    fi
    local j=1 r first_r=1
    for r in "${RECOMMENDATIONS[@]}"; do
        if [ "$first_r" -eq 1 ]; then first_r=0; else rec_text+=$'\n'; fi
        rec_text="${rec_text}  [$j] $r"
        j=$((j+1))
    done

    local disk_text table_cpu table_ram
    disk_text=$(echo "$DISK_REPORT" | sed 's/^/  /')
    table_cpu=$(echo "$TOP_CPU_TABLE" | sed 's/^/  /')
    table_ram=$(echo "$TOP_RAM_TABLE" | sed 's/^/  /')

    # ------------------------------------------------------------
    # Write the report file (heredoc = the text between the two EOF
    # markers is written into the file, with $variables expanded)
    # ------------------------------------------------------------
    cat > "$report_file" <<EOF
================================================================================
                  LINUX SYSTEM HEALTH MONITOR - HEALTH REPORT
================================================================================
Report generated : $(date '+%Y-%m-%d %H:%M:%S')
Report file      : $(basename "$report_file")
Tool version     : $PROJECT_VERSION
Config status    : $CONFIG_STATUS

--------------------------------------------------------------------------------
1. SYSTEM INFORMATION
--------------------------------------------------------------------------------
Hostname         : $HOST_NAME
OS               : $OS_NAME
Kernel           : $KERNEL_VER
Architecture     : $ARCH
Date & Time      : $CURRENT_DATE
Logged-in user   : $CURRENT_USER

--------------------------------------------------------------------------------
2. CPU STATISTICS
--------------------------------------------------------------------------------
CPU model        : $CPU_MODEL
CPU cores        : $CPU_CORES
CPU usage        : ${CPU_USAGE}%
Status           : $CPU_STATUS
Thresholds       : warning at ${CPU_WARNING_THRESHOLD}%, critical at ${CPU_CRITICAL_THRESHOLD}%

--------------------------------------------------------------------------------
3. RAM STATISTICS
--------------------------------------------------------------------------------
Total RAM        : ${MEM_TOTAL} MB (${MEM_TOTAL_GB} GB)
Used RAM         : ${MEM_USED} MB (${MEM_USED_GB} GB)
Available RAM    : ${MEM_AVAILABLE} MB (${MEM_AVAILABLE_GB} GB)
RAM usage        : ${MEM_USAGE}%
Status           : $RAM_STATUS
Thresholds       : warning at ${RAM_WARNING_THRESHOLD}%, critical at ${RAM_CRITICAL_THRESHOLD}%

--------------------------------------------------------------------------------
4. DISK STATISTICS
--------------------------------------------------------------------------------
$disk_text

Highest usage    : ${DISK_MAX}%
Status           : $DISK_STATUS
Thresholds       : warning at ${DISK_WARNING_THRESHOLD}%, critical at ${DISK_CRITICAL_THRESHOLD}%
Note             : temporary filesystems (tmpfs, devtmpfs, squashfs,
                   overlay) are excluded from this check.

--------------------------------------------------------------------------------
5. SYSTEM UPTIME
--------------------------------------------------------------------------------
Uptime           : $UPTIME_STR
Meaning          : how long the computer has been running since the
                   last boot.

--------------------------------------------------------------------------------
6. LAST BOOT INFORMATION
--------------------------------------------------------------------------------
Last boot        : $LAST_BOOT
Source           : who -b

--------------------------------------------------------------------------------
7. LOAD AVERAGES
--------------------------------------------------------------------------------
1 minute         : $LOAD_1
5 minutes        : $LOAD_5
15 minutes       : $LOAD_15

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
$table_cpu

--------------------------------------------------------------------------------
9. TOP 5 RAM CONSUMING PROCESSES
--------------------------------------------------------------------------------
$table_ram

--------------------------------------------------------------------------------
10. OVERALL SYSTEM HEALTH
--------------------------------------------------------------------------------
Overall status   : $OVERALL_STATUS
Rule             : overall status = the WORST status among CPU, RAM and Disk.

--------------------------------------------------------------------------------
11. WARNINGS
--------------------------------------------------------------------------------
$warn_text

--------------------------------------------------------------------------------
12. RECOMMENDATIONS
--------------------------------------------------------------------------------
$rec_text

================================================================================
                              END OF REPORT
================================================================================
EOF

    if [ $? -eq 0 ] && [ -f "$report_file" ]; then
        REPORT_LAST_FILE="$report_file"
        echo ""
        echo "  ${C_GREEN}Report generated successfully!${C_RESET}"
        echo "  File     : $(basename "$report_file")"
        echo "  Location : $report_file"
        echo "  Size     : $(wc -c < "$report_file" | tr -d ' ') bytes"
        return 0
    fi

    echo "  ${C_RED}Error: could not write report file.${C_RESET}"
    return 1
}

# Shows a numbered list of saved reports and lets the user view one
view_previous_reports() {
    mkdir -p "$REPORTS_DIR" 2>/dev/null

    local files=()
    shopt -s nullglob
    files=("$REPORTS_DIR"/HealthReport_*.txt)
    shopt -u nullglob

    # Glob returns alphabetically sorted names = chronological for
    # fixed-width timestamps, so the last item is the newest report.
    if [ ${#files[@]} -eq 0 ]; then
        echo ""
        echo "  No reports found in: $REPORTS_DIR"
        echo "  Generate your first report using menu option 7."
        return 1
    fi

    print_section "PREVIOUS REPORTS"
    local i=1
    local f
    for f in "${files[@]}"; do
        printf "  %d) %s  (%s bytes)\n" "$i" "$(basename "$f")" "$(wc -c < "$f" | tr -d ' ')"
        i=$((i+1))
    done

    echo ""
    local choice
    read -r -p "  Enter report number to view (0 to cancel): " choice || return 0

    case "$choice" in
        0) return 0 ;;
        ''|*[!0-9]*)
            echo "  ${C_RED}Invalid input. Please enter a number.${C_RESET}"
            return 1 ;;
    esac

    if [ "$choice" -ge 1 ] && [ "$choice" -le ${#files[@]} ]; then
        local idx=$((choice - 1))
        print_section "REPORT CONTENT: $(basename "${files[$idx]}")"
        cat "${files[$idx]}"
        echo ""
        echo "$SEP"
    else
        echo "  ${C_RED}Invalid report number.${C_RESET}"
        return 1
    fi
}


# =====================================================================
#  SECTION 7 : INTERACTIVE MENU (Phase 6)
# =====================================================================

# Prints the main menu and reads the user's choice into $CHOICE
show_menu() {
    show_header
    echo ""
    echo "$SEP"
    echo "${C_CYAN} LINUX SYSTEM HEALTH MONITOR - MAIN MENU${C_RESET}"
    echo "$SEP"
    echo "  1. View Full System Health"
    echo "  2. CPU Information"
    echo "  3. RAM Information"
    echo "  4. Disk Information"
    echo "  5. Uptime and Load Average"
    echo "  6. Top Processes"
    echo "  7. Generate Health Report"
    echo "  8. Run All Checks"
    echo "  9. View Previous Reports"
    echo "  10. Exit"
    echo "  11. Network Information"
    echo "  12. Failed Services Check"
    echo "$SEP"
    printf "  Enter your choice [1-12]: "
    read -r CHOICE || {
        echo ""
        echo "  Goodbye!"
        exit 0
    }
}

# The program entry point
main() {
    init_colors
    check_dependencies
    load_config
    mkdir -p "$REPORTS_DIR" 2>/dev/null

    while true; do
        show_menu
        case "$CHOICE" in
            1)
                collect_all
                show_dashboard
                pause_screen
                ;;
            2)
                get_cpu_usage
                check_cpu_status
                show_cpu_info
                pause_screen
                ;;
            3)
                get_ram_usage
                check_ram_status
                show_ram_info
                pause_screen
                ;;
            4)
                get_disk_usage
                check_disk_status
                show_disk_info
                pause_screen
                ;;
            5)
                get_uptime
                get_load_average
                show_uptime_info
                pause_screen
                ;;
            6)
                get_top_cpu_processes
                get_top_ram_processes
                show_top_processes
                pause_screen
                ;;
            7)
                collect_all
                generate_report
                pause_screen
                ;;
            8)
                collect_all
                show_all_checks
                pause_screen
                ;;
            9)
                view_previous_reports
                pause_screen
                ;;
            11)
                get_network_info
                show_network_info
                pause_screen
                ;;
            12)
                get_failed_services
                show_failed_services
                pause_screen
                ;;
            10)
                echo ""
                echo "  Thank you for using $PROJECT_NAME v$PROJECT_VERSION."
                echo "  Goodbye! Stay healthy, stay monitored."
                echo ""
                exit 0
                ;;
            *)
                echo ""
                echo "  ${C_RED}Invalid option: '$CHOICE'. Please enter a number from 1 to 12.${C_RESET}"
                sleep 1
                ;;
        esac
    done
}

# Exit safely if the user presses Ctrl+C
trap 'echo ""; echo "  Interrupted by user - exiting safely."; exit 0' INT

# ---------- START THE PROGRAM ----------
main
