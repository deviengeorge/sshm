#!/usr/bin/env bash
# sshm creds — extract credentials from a Bitwarden item

# Sets globals: S_NAME, S_USER, S_PASS, S_IP, S_PORT, S_TUNNELS
extract_creds() {
    local item="$1"
    S_NAME=$(echo "$item" | jq -r '.name')
    S_USER=$(echo "$item" | jq -r '.login.username // "root"')
    S_PASS=$(echo "$item" | jq -r '.login.password // empty')
    S_IP=$(echo "$item" | jq -r '[(.fields // [])[] | select(.name == "ip") | .value] | first // empty')
    S_PORT=$(echo "$item" | jq -r '[(.fields // [])[] | select(.name == "port") | .value] | first // "22"')
    S_PORT="${S_PORT:-22}"

    [[ -z "$S_IP" ]] && { echo "No 'ip' field for '$S_NAME'."; exit 1; }
    [[ -z "$S_PASS" ]] && { echo "No password for '$S_NAME'."; exit 1; }

    # Parse tunnel.* custom fields into associative array
    declare -gA S_TUNNELS=()
    local tname tvalue
    while IFS=$'\t' read -r tname tvalue; do
        [[ -z "$tname" ]] && continue
        S_TUNNELS["$tname"]="$tvalue"
    done < <(echo "$item" | jq -r '
        [(.fields // [])[] | select(.name | startswith("tunnel."))] |
        .[] | [(.name | ltrimstr("tunnel.")), .value] | @tsv')
}
