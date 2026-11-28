#!/bin/bash
set -euo pipefail

LOG_FILE="/var/log/nginx-log-rotate.log"

log_dir="/opt/docker/nginx/log"
retention_days=14

mkdir -p "$(dirname "$LOG_FILE")"

log() {
    echo "[$(date '+%d/%m/%Y %T')] [$1] $2" >> "$LOG_FILE"
}

INFO()  { log "INFO"  "$*"; }
DEBUG() { log "DEBUG" "$*"; }
WARN()  { log "WARN"  "$*"; }
ERROR() { log "ERROR" "$*"; }

fail() {
    ERROR "$1"
    ERROR "Nginx log rotation FAILED"
    exit 1
}

cleanup_on_interrupt() {
    ERROR "Nginx log rotation interrupted"
    exit 130
}
trap cleanup_on_interrupt INT TERM

rotate_logs() {
    INFO "[01] Copy-and-truncate the live logs in $log_dir"
    local file name copy
    for file in "$log_dir"/*.access.log "$log_dir"/*.error.log; do
        [ -s "$file" ] || continue                      # no match, or nothing logged
        name="$(basename "$file")"
        copy="$log_dir/$name-$(date +%Y%m%d)"
        [ -e "$copy" ] && copy="$copy-$(date +%H%M%S)"   # second run today
        cp -p "$file" "$copy" || fail "Failed to copy $name"
        truncate -s 0 "$file" || fail "Failed to truncate $name"
        DEBUG "Rotated $name"
    done
}

prune_rotated() {
    INFO "[02] Removing rotated logs older than $retention_days days"
    local file
    pruned_files="$(find "$log_dir" -maxdepth 1 -type f -name '*.log-20*' -mtime +"$retention_days")" \
        || fail "find failed in $log_dir"
    if [ -n "$pruned_files" ]; then
        while IFS= read -r file; do
            rm "$file" || fail "Failed to remove $file"
            DEBUG "Removed $(basename "$file")"
        done <<< "$pruned_files"
    else
        DEBUG "No rotated logs to prune"
    fi
}

start_rotation() {
    INFO "==================================="
    INFO "Starting nginx log rotation"
    [ -d "$log_dir" ] || fail "$log_dir does not exist"

    rotate_logs
    prune_rotated

    INFO "Nginx log rotation finished"
}

start_rotation
