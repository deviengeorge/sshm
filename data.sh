#!/usr/bin/env bash
# sshm data — vault sync and server filtering

SSHM_TMPDIR=""
FOLDERS_FILE=""
ITEMS_FILE=""
SERVERS_FILE=""

sshm_cleanup() {
    [[ -n "$SSHM_TMPDIR" && -d "$SSHM_TMPDIR" ]] && rm -rf "$SSHM_TMPDIR"
}

fetch_data() {
    SSHM_TMPDIR=$(mktemp -d)
    FOLDERS_FILE="$SSHM_TMPDIR/folders.json"
    ITEMS_FILE="$SSHM_TMPDIR/items.json"
    SERVERS_FILE="$SSHM_TMPDIR/servers.json"

    gum spin --spinner dot --title "Syncing..." -- bash -c "
        bw sync --session '$BW_SESSION' 2>/dev/null
        bw list folders --session '$BW_SESSION' 2>/dev/null > '$FOLDERS_FILE'
        bw list items --session '$BW_SESSION' 2>/dev/null > '$ITEMS_FILE'
    "

    [[ ! -s "$ITEMS_FILE" ]] && { echo "Failed to fetch vault data."; exit 1; }

    jq '[.[] | select(
        .login != null and
        any((.fields // [])[]; .name == "type" and .value == "server")
    )]' "$ITEMS_FILE" > "$SERVERS_FILE" 2>/dev/null || echo "[]" > "$SERVERS_FILE"
}

get_folder_name() {
    jq -r --arg fid "$1" '.[] | select(.id == $fid) | .name' "$FOLDERS_FILE"
}

get_folder_id() {
    jq -r --arg name "$1" \
        '.[] | select(.name | ascii_downcase == ($name | ascii_downcase)) | .id' "$FOLDERS_FILE"
}
