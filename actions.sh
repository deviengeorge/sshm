#!/usr/bin/env bash
# sshm actions — connect, tunnel, run command, copy password

# Resolve tunnel specs into forwarding strings
# Input: raw tunnel args (ad-hoc, preset names, "all", "__interactive__")
# Output: RESOLVED_TUNNELS array of forwarding strings
resolve_tunnels() {
    RESOLVED_TUNNELS=()
    local -a raw=("$@")

    for spec in "${raw[@]}"; do
        if [[ "$spec" == *:* ]]; then
            # Ad-hoc forwarding string (contains colon)
            RESOLVED_TUNNELS+=("$spec")
        elif [[ "$spec" == "all" ]]; then
            if [[ ${#S_TUNNELS[@]} -eq 0 ]]; then
                echo "No tunnel presets saved for '$S_NAME'." >&2
                return 1
            fi
            for tname in "${!S_TUNNELS[@]}"; do
                RESOLVED_TUNNELS+=("${S_TUNNELS[$tname]}")
            done
        elif [[ "$spec" == "__interactive__" ]]; then
            local picked
            picked=$(pick_tunnels)
            [[ -z "$picked" ]] && return 1
            while IFS= read -r tname; do
                RESOLVED_TUNNELS+=("${S_TUNNELS[$tname]}")
            done <<< "$picked"
        else
            # Preset name lookup
            if [[ -n "${S_TUNNELS[$spec]+x}" ]]; then
                RESOLVED_TUNNELS+=("${S_TUNNELS[$spec]}")
            else
                echo "Unknown tunnel preset '$spec' for '$S_NAME'." >&2
                if [[ ${#S_TUNNELS[@]} -gt 0 ]]; then
                    echo "Available: ${!S_TUNNELS[*]}" >&2
                else
                    echo "No presets saved. Add tunnel.<name> fields in Bitwarden." >&2
                fi
                return 1
            fi
        fi
    done
}

do_connect() {
    local item="$1"; shift
    local -a tunnel_args=("$@")
    extract_creds "$item"

    echo ""
    gum style --foreground "$SSHM_ACCENT" --bold "$S_NAME"

    if [[ ${#tunnel_args[@]} -gt 0 ]]; then
        # Resolve tunnel specs to forwarding strings
        if ! resolve_tunnels "${tunnel_args[@]}"; then
            return 1
        fi

        if [[ ${#RESOLVED_TUNNELS[@]} -eq 0 ]]; then
            echo "No tunnels selected."
            return 1
        fi

        gum style --foreground "$SSHM_DIM" "$S_USER@$S_IP:$S_PORT"
        echo ""

        # Start each tunnel as a background process
        local -a tunnel_pids=()
        local -a tunnel_specs=()
        local failed=false

        for fwd in "${RESOLVED_TUNNELS[@]}"; do
            local local_port="${fwd%%:*}"
            sshpass -p "$S_PASS" ssh \
                -o StrictHostKeyChecking=accept-new \
                -o ServerAliveInterval=30 \
                -o ServerAliveCountMax=3 \
                -o ExitOnForwardFailure=yes \
                -p "$S_PORT" -L "$fwd" -N "$S_USER@$S_IP" &
            tunnel_pids+=($!)
            tunnel_specs+=("$fwd")
        done

        # Wait briefly and check which tunnels started
        sleep 1

        local -a live_pids=()
        local -a live_specs=()
        for i in "${!tunnel_pids[@]}"; do
            if kill -0 "${tunnel_pids[$i]}" 2>/dev/null; then
                local lp="${tunnel_specs[$i]%%:*}"
                gum style --foreground "120" "  ✓ localhost:$lp  (pid ${tunnel_pids[$i]})"
                live_pids+=("${tunnel_pids[$i]}")
                live_specs+=("${tunnel_specs[$i]}")
            else
                local lp="${tunnel_specs[$i]%%:*}"
                gum style --foreground "196" "  ✗ localhost:$lp  failed to start"
                wait "${tunnel_pids[$i]}" 2>/dev/null
                failed=true
            fi
        done

        if [[ ${#live_pids[@]} -eq 0 ]]; then
            echo ""
            gum style --foreground "196" --bold "All tunnels failed to start."
            return 1
        fi

        echo ""
        gum style --foreground "120" --bold "${#live_pids[@]} tunnel(s) active"
        gum style --foreground "$SSHM_DIM" "Press Ctrl+C to stop"
        echo ""

        # Trap to kill all live tunnel PIDs
        trap "for p in ${live_pids[*]}; do kill \$p 2>/dev/null; done; echo ''; gum style --foreground '$SSHM_DIM' 'Tunnels closed.'; exit 0" INT TERM

        # Monitor loop — check all PIDs every 10s
        while true; do
            local all_dead=true
            for i in "${!live_pids[@]}"; do
                if [[ -n "${live_pids[$i]:-}" ]] && ! kill -0 "${live_pids[$i]}" 2>/dev/null; then
                    local lp="${live_specs[$i]%%:*}"
                    gum style --foreground "196" "Tunnel localhost:$lp (pid ${live_pids[$i]}) disconnected."
                    wait "${live_pids[$i]}" 2>/dev/null
                    live_pids[$i]=""
                fi
                [[ -n "${live_pids[$i]:-}" ]] && all_dead=false
            done
            $all_dead && break
            sleep 10
        done

        echo ""
        gum style --foreground "196" --bold "All tunnels disconnected."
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
        while IFS=$'\t' read -r sname suser sip sport stunnels; do
            [[ -z "$sname" ]] && continue
            if [[ -z "$rows" ]]; then
                rows="$sname,$suser,$sip,$sport,$stunnels"
            else
                rows="$rows"$'\n'"$sname,$suser,$sip,$sport,$stunnels"
            fi
        done < <(jq -r --arg fid "$fid" '
            .[] | select(.folderId == $fid) |
            [
                .name,
                (.login.username // "root"),
                ([(.fields // [])[] | select(.name == "ip") | .value] | first // "-"),
                ([(.fields // [])[] | select(.name == "port") | .value] | first // "22"),
                ([(.fields // [])[] | select(.name | startswith("tunnel.")) | (.name | ltrimstr("tunnel."))] | join(" ") // "-")
            ] | @tsv' "$SERVERS_FILE")

        if [[ -n "$rows" ]]; then
            echo ""
            gum style --foreground "$SSHM_ACCENT" --bold "$fname"
            printf "Server,User,Host,Port,Tunnels\n%s\n" "$rows" | gum table --print
        fi
    done <<< "$folder_ids"
    echo ""
}
