#!/usr/bin/env bash
# ==============================================================================
# Author:      Ashraful Hoque Miraj
# Date:        2026-12-05
# Description: Collects CPU, memory, filesystem, load, and top-process metrics, appends a timestamped report to health_log.txt, and rotates it at 1 MiB. Exits with 0 if healthy, 1 if warning thresholds are exceeded, or 2 if critical thresholds are exceeded or collection/logging fails.
# ==============================================================================
set -euo pipefail

WARN_DISK=80
WARN_CPU=90
WARN_MEM=85
CRITICAL_DISK=95
CRITICAL_CPU=98
CRITICAL_MEM=95
LOG_FILE=health_log.txt
MAX_LOG_BYTES=1048576
JSON_OUTPUT=false
EXIT_CODE=0
FS_ROWS=''
PROCESS_ROWS=''
ALERT_ROWS=''

usage() {
  cat <<'HELP'
Usage: system_health.sh [OPTIONS]

Collect CPU, memory, filesystem, load, and top-process metrics.
Append a timestamped report to health_log.txt; rotate it at 1 MiB.

Options:
  --disk PERCENT  Disk warning threshold (default: 80)
  --cpu PERCENT   CPU warning threshold (default: 90)
  --mem PERCENT   Memory warning threshold (default: 85)
  --log-file PATH Output log path (default: health_log.txt)
  --json          Output the report as JSON (requires jq)
  --help          Show this help

Critical thresholds are disk 95%, CPU 98%, and memory 95%.
Exit codes: 0 healthy, 1 warning, 2 critical or collection/logging error.
HELP
}

fail() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 2
}

while (($#)); do
  case "$1" in
    --help) usage; exit 0 ;;
    --json) JSON_OUTPUT=true; shift ;;
    --disk|--cpu|--mem|--log-file)
      (($# >= 2)) || fail "Missing value for $1"
      case "$1" in
        --disk) WARN_DISK=$2 ;;
        --cpu) WARN_CPU=$2 ;;
        --mem) WARN_MEM=$2 ;;
        --log-file) LOG_FILE=$2 ;;
      esac
      shift 2
      ;;
    *) fail "Unknown option: $1 (use --help)" ;;
  esac
done

for threshold in "$WARN_DISK" "$WARN_CPU" "$WARN_MEM"; do
  [[ "$threshold" =~ ^[0-9]+$ ]] ||
    fail 'Thresholds must be integers from 0 to 100'
  ((10#$threshold <= 100)) ||
    fail 'Thresholds must be integers from 0 to 100'
done
WARN_DISK=$((10#$WARN_DISK))
WARN_CPU=$((10#$WARN_CPU))
WARN_MEM=$((10#$WARN_MEM))
((WARN_DISK < CRITICAL_DISK && WARN_CPU < CRITICAL_CPU && WARN_MEM < CRITICAL_MEM)) ||
  fail 'Warning thresholds must be below their critical thresholds'

for tool in awk date df findmnt ps sleep tee wc mv; do
  command -v "$tool" >/dev/null 2>&1 || fail "Required command not found: $tool"
done
if [[ "$JSON_OUTPUT" == true ]]; then
  command -v jq >/dev/null 2>&1 || fail 'jq is required for --json output'
fi

cpu_snapshot() {
  awk '/^cpu / { total=0; for (i=2; i<=9; i++) total += $i; idle=$5+$6; printf "%.0f %.0f\n", total, idle; exit }' /proc/stat
}

cpu_before=$(cpu_snapshot) || fail 'Unable to read CPU metrics'
read -r total_before idle_before <<< "$cpu_before"
sleep 1
cpu_after=$(cpu_snapshot) || fail 'Unable to read CPU metrics'
read -r total_after idle_after <<< "$cpu_after"
CPU_PERCENT=$(awk -v t1="$total_before" -v i1="$idle_before" -v t2="$total_after" -v i2="$idle_after" 'BEGIN { total=t2-t1; idle=i2-i1; if (total<=0) print "0.00"; else printf "%.2f", (total-idle)*100/total }')
MEMORY_PERCENT=$(awk '/^MemTotal:/ { total=$2 } /^MemAvailable:/ { available=$2 } END { if (total<=0) exit 1; printf "%.2f", (total-available)*100/total }' /proc/meminfo) ||
  fail 'Unable to read memory metrics'
read -r LOAD_1 LOAD_5 LOAD_15 _ < /proc/loadavg ||
  fail 'Unable to read load average'
DF_OUTPUT=$(df -PT) || fail 'Unable to collect filesystem usage'

declare -a MOUNTS=() DISK_USAGE=() READ_ONLY=() PIDS=() PROCESS_NAMES=() PROCESS_MEMORY=()
while IFS= read -r line; do
  read -r _ _ _ _ _ percent mountpoint <<< "$line"
  [[ "$percent" =~ ^[0-9]+%$ ]] || continue
  usage=${percent%%%}
  options=$(findmnt -no OPTIONS -T "$mountpoint") ||
    fail "Unable to inspect $mountpoint"
  MOUNTS+=("$mountpoint")
  DISK_USAGE+=("$usage")
  [[ ",$options," == *,ro,* ]] && READ_ONLY+=(true) || READ_ONLY+=(false)
  FS_ROWS+="$mountpoint"$'\t'"$usage"$'\n'
done <<< "$DF_OUTPUT"
((${#MOUNTS[@]} > 0)) || fail 'No mounted filesystems found'

PROCESS_OUTPUT=$(ps -eo pid=,comm=,%mem= --sort=-%mem |
  awk 'NR<=5 { printf "%s\t%s\t%s\n", $1, $2, $3 }') ||
  fail 'Unable to collect process metrics'
while IFS=$'\t' read -r pid name memory; do
  [[ -n "${pid:-}" ]] || continue
  PIDS+=("$pid")
  PROCESS_NAMES+=("$name")
  PROCESS_MEMORY+=("$memory")
  PROCESS_ROWS+="$pid"$'\t'"$name"$'\t'"$memory"$'\n'
done <<< "$PROCESS_OUTPUT"

check_threshold() {
  local name=$1 value=$2 warning=$3 critical=$4 severity limit
  if awk -v value="$value" -v limit="$critical" 'BEGIN { exit !(value>limit) }'; then
    severity=CRITICAL
    limit=$critical
    EXIT_CODE=2
  elif awk -v value="$value" -v limit="$warning" 'BEGIN { exit !(value>limit) }'; then
    severity=WARNING
    limit=$warning
    ((EXIT_CODE == 2)) || EXIT_CODE=1
  else
    return 0
  fi
  printf '[%s] %s usage is %s%% (threshold: %s%%)\n' "$severity" "$name" "$value" "$limit" >&2
  ALERT_ROWS+="$severity"$'\t'"$name"$'\t'"$value"$'\t'"$limit"$'\n'
}

check_threshold CPU "$CPU_PERCENT" "$WARN_CPU" "$CRITICAL_CPU"
check_threshold Memory "$MEMORY_PERCENT" "$WARN_MEM" "$CRITICAL_MEM"
for i in "${!MOUNTS[@]}"; do
  [[ "${READ_ONLY[$i]}" == false ]] || continue
  check_threshold "Disk ${MOUNTS[$i]}" "${DISK_USAGE[$i]}" "$WARN_DISK" "$CRITICAL_DISK"
done
TIMESTAMP=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

if [[ "$JSON_OUTPUT" == true ]]; then
  FILESYSTEMS=$(printf '%s' "$FS_ROWS" | jq -Rn '[inputs | select(length>0) | split("\t") | {mount:.[0],usage_percent:(.[1]|tonumber)}]')
  PROCESSES=$(printf '%s' "$PROCESS_ROWS" | jq -Rn '[inputs | select(length>0) | split("\t") | {pid:(.[0]|tonumber),name:.[1],memory_percent:(.[2]|tonumber)}]')
  ALERTS=$(printf '%s' "$ALERT_ROWS" | jq -Rn '[inputs | select(length>0) | split("\t") | {severity:.[0],metric:.[1],value:(.[2]|tonumber),threshold:(.[3]|tonumber)}]')
  REPORT=$(jq -cn --arg timestamp "$TIMESTAMP" --argjson cpu "$CPU_PERCENT" --argjson memory "$MEMORY_PERCENT" --argjson load1 "$LOAD_1" --argjson load5 "$LOAD_5" --argjson load15 "$LOAD_15" --argjson filesystems "$FILESYSTEMS" --argjson processes "$PROCESSES" --argjson alerts "$ALERTS" --argjson exit_code "$EXIT_CODE" '{timestamp:$timestamp,cpu_percent:$cpu,memory_percent:$memory,load_average:{"1m":$load1,"5m":$load5,"15m":$load15},filesystems:$filesystems,top_processes_by_memory:$processes,alerts:$alerts,exit_code:$exit_code}')
else
  REPORT=$(printf 'Timestamp: %s\nCPU: %s%%\nMemory: %s%%\nLoad average (1m, 5m, 15m): %s, %s, %s\n\nFilesystem usage:\n' "$TIMESTAMP" "$CPU_PERCENT" "$MEMORY_PERCENT" "$LOAD_1" "$LOAD_5" "$LOAD_15")
  REPORT+=$'\n'
  for i in "${!MOUNTS[@]}"; do
    REPORT+="  ${MOUNTS[$i]}: ${DISK_USAGE[$i]}%"$'\n'
  done
  REPORT+=$'\nTop 5 processes by memory:\n'
  for i in "${!PIDS[@]}"; do
    REPORT+="  PID ${PIDS[$i]} ${PROCESS_NAMES[$i]} ${PROCESS_MEMORY[$i]}%"$'\n'
  done
  if [[ -n "$ALERT_ROWS" ]]; then
    REPORT+=$'\nAlerts:\n'
    while IFS=$'\t' read -r severity name value limit; do
      [[ -n "${severity:-}" ]] || continue
      REPORT+="  [$severity] $name: ${value}% (threshold: ${limit}%)"$'\n'
    done <<< "$ALERT_ROWS"
  else
    REPORT+=$'\nStatus: healthy\n'
  fi
fi

if [[ -f "$LOG_FILE" ]]; then
  size=$(wc -c < "$LOG_FILE") || fail 'Unable to read log size'
  if ((size >= MAX_LOG_BYTES)); then
    mv -f -- "$LOG_FILE" "${LOG_FILE}.1" || fail 'Unable to rotate log'
  fi
fi
printf '%s\n' "$REPORT" | tee -a "$LOG_FILE" || fail 'Unable to write log'
exit "$EXIT_CODE"
