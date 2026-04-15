#!/usr/bin/env bash
# sshm session — Bitwarden vault authentication

ensure_session() {
    [[ -z "${BW_SESSION:-}" && -f "$SSHM_SESSION_FILE" ]] && BW_SESSION=$(cat "$SSHM_SESSION_FILE") && export BW_SESSION
    [[ -n "${BW_SESSION:-}" ]] && bw unlock --check --session "$BW_SESSION" &>/dev/null && return 0

    local bw_stat
    bw_stat=$(bw status 2>/dev/null | jq -r '.status // empty')

    if [[ "$bw_stat" == "unauthenticated" ]]; then
        echo "Not logged in. Run 'bw login' first."
        exit 1
    fi

    if [[ "$bw_stat" == "locked" || "$bw_stat" == "unlocked" ]]; then
        local pass result
        pass=$(gum input --password --prompt "Master Password: " --placeholder "Enter Bitwarden master password" --width 50)
        [[ -z "$pass" ]] && exit 0
        result=$(bw unlock "$pass" --raw 2>/dev/null)
        if [[ -z "$result" ]]; then
            echo "Wrong password."
            exit 1
        fi
        export BW_SESSION="$result"
        echo "$result" > "$SSHM_SESSION_FILE"
        chmod 600 "$SSHM_SESSION_FILE"
        gum style --foreground "$SSHM_DIM" "Vault unlocked."
    else
        echo "Could not determine Bitwarden status. Run 'bw login' first."
        exit 1
    fi
}
