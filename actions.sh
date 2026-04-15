#!/usr/bin/env bash
# sshm actions — connect, tunnel, run command, copy password

do_connect() {
    local item="$1"
    local tunnel="${2:-}"
    extract_creds "$item"

    echo ""
    gum style --foreground "$SSHM_ACCENT" --bold "$S_NAME"

    if [[ -n "$tunnel" ]]; then
        gum style --foreground "$SSHM_DIM" "tunnel $tunnel -> $S_USER@$S_IP:$S_PORT"
        echo ""
        sshpass -p "$S_PASS" ssh -o StrictHostKeyChecking=accept-new -p "$S_PORT" -L "$tunnel" -N "$S_USER@$S_IP"
    else
        gum style --foreground "$SSHM_DIM" "$S_USER@$S_IP:$S_PORT"
        echo ""
        sshpass -p "$S_PASS" ssh -o StrictHostKeyChecking=accept-new -p "$S_PORT" "$S_USER@$S_IP"
    fi
}

do_run_cmd() {
    local item="$1"
    local cmd="$2"
    extract_creds "$item"

    echo ""
    gum style --foreground "$SSHM_ACCENT" --bold "$S_NAME"
    gum style --foreground "$SSHM_DIM" "$ $cmd"
    echo ""

    sshpass -p "$S_PASS" ssh -o StrictHostKeyChecking=accept-new -p "$S_PORT" "$S_USER@$S_IP" "$cmd"
}

do_copy_pass() {
    local item="$1"
    extract_creds "$item"

    if command -v wl-copy &>/dev/null; then
        echo -n "$S_PASS" | wl-copy
    elif command -v xclip &>/dev/null; then
        echo -n "$S_PASS" | xclip -selection clipboard
    else
        echo "No clipboard tool found. Install wl-copy or xclip."
        exit 1
    fi

    gum style --foreground "$SSHM_DIM" "Password for '$S_NAME' copied to clipboard."
}

do_list() {
    local server_count
    server_count=$(jq 'length' "$SERVERS_FILE")

    if [[ "$server_count" -eq 0 ]]; then
        echo "No servers found. Add items with custom field type=server."
        return
    fi

    local folder_ids
    folder_ids=$(jq -r '[.[].folderId] | unique | .[]' "$SERVERS_FILE")

    while IFS= read -r fid; do
        [[ -z "$fid" ]] && continue
        local fname
        fname=$(get_folder_name "$fid")
        [[ -z "$fname" ]] && fname="(none)"

        local rows=""
        while IFS=$'\t' read -r sname suser sip sport; do
            [[ -z "$sname" ]] && continue
            if [[ -z "$rows" ]]; then
                rows="$sname,$suser,$sip,$sport"
            else
                rows="$rows"$'\n'"$sname,$suser,$sip,$sport"
            fi
        done < <(jq -r --arg fid "$fid" '
            .[] | select(.folderId == $fid) |
            [
                .name,
                (.login.username // "root"),
                ([(.fields // [])[] | select(.name == "ip") | .value] | first // "-"),
                ([(.fields // [])[] | select(.name == "port") | .value] | first // "22")
            ] | @tsv' "$SERVERS_FILE")

        if [[ -n "$rows" ]]; then
            echo ""
            gum style --foreground "$SSHM_ACCENT" --bold "$fname"
            printf "Server,User,Host,Port\n%s\n" "$rows" | gum table --print
        fi
    done <<< "$folder_ids"
    echo ""
}
