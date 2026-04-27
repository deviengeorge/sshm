#!/usr/bin/env bash
# sshm picker — interactive folder and server selection

pick_folder() {
    local valid_folders=()
    local valid_folder_ids=()

    while IFS=$'\t' read -r fid count; do
        [[ -z "$fid" ]] && continue
        local fname
        fname=$(get_folder_name "$fid")
        [[ -z "$fname" ]] && fname="(none)"
        valid_folders+=("$fname ($count)")
        valid_folder_ids+=("$fid")
    done < <(jq -r '
        group_by(.folderId) |
        map({fid: .[0].folderId, count: length}) |
        .[] | [.fid, .count] | @tsv' "$SERVERS_FILE")

    if [[ ${#valid_folders[@]} -eq 0 ]]; then
        echo "No folders with servers found." >&2
        exit 1
    fi

    if [[ ${#valid_folders[@]} -eq 1 ]]; then
        echo "${valid_folder_ids[0]}"
        return
    fi

    local selected
    selected=$(printf '%s\n' "${valid_folders[@]}" | gum filter --placeholder "Search folders...")
    [[ -z "$selected" ]] && exit 0

    local i=0
    for entry in "${valid_folders[@]}"; do
        if [[ "$entry" == "$selected" ]]; then
            echo "${valid_folder_ids[$i]}"
            return
        fi
        ((i++))
    done
}

pick_server() {
    local folder_id="${1:-}"
    local server_lines=()
    local server_names=()

    while IFS=$'\t' read -r sname suser sip sport; do
        [[ -z "$sname" ]] && continue
        sport="${sport:-22}"
        server_lines+=("$sname  $suser@$sip:$sport")
        server_names+=("$sname")
    done < <(
        if [[ -n "$folder_id" ]]; then
            jq -r --arg fid "$folder_id" '
                .[] | select(.folderId == $fid) |
                [.name, (.login.username // "root"),
                 ([(.fields // [])[] | select(.name == "ip") | .value] | first // "-"),
                 ([(.fields // [])[] | select(.name == "port") | .value] | first // "22")
                ] | @tsv' "$SERVERS_FILE"
        else
            jq -r '.[] |
                [.name, (.login.username // "root"),
                 ([(.fields // [])[] | select(.name == "ip") | .value] | first // "-"),
                 ([(.fields // [])[] | select(.name == "port") | .value] | first // "22")
                ] | @tsv' "$SERVERS_FILE"
        fi
    )

    if [[ ${#server_lines[@]} -eq 0 ]]; then
        echo "No servers found." >&2
        exit 1
    fi

    local selected
    selected=$(printf '%s\n' "${server_lines[@]}" | gum filter --placeholder "Search servers...")
    [[ -z "$selected" ]] && exit 0

    local i=0
    for entry in "${server_lines[@]}"; do
        if [[ "$entry" == "$selected" ]]; then
            echo "${server_names[$i]}"
            return
        fi
        ((i++))
    done
}

# Interactive tunnel preset picker (multi-select)
pick_tunnels() {
    if [[ ${#S_TUNNELS[@]} -eq 0 ]]; then
        echo "No tunnel presets saved for '$S_NAME'." >&2
        echo "Add tunnel.<name> custom fields in Bitwarden." >&2
        exit 1
    fi

    local lines=()
    local names=()
    for tname in "${!S_TUNNELS[@]}"; do
        lines+=("$tname  ${S_TUNNELS[$tname]}")
        names+=("$tname")
    done

    local selected
    selected=$(printf '%s\n' "${lines[@]}" | gum choose --no-limit --header "Select tunnels")
    [[ -z "$selected" ]] && exit 0

    while IFS= read -r line; do
        local i=0
        for entry in "${lines[@]}"; do
            if [[ "$entry" == "$line" ]]; then
                echo "${names[$i]}"
                break
            fi
            ((i++))
        done
    done <<< "$selected"
}

# Resolve a server item from args (folder, server name, or interactive)
resolve_item() {
    local folder="$1"
    local server="$2"

    if [[ -n "$folder" ]]; then
        local target_fid
        target_fid=$(get_folder_id "$folder")
        [[ -z "$target_fid" ]] && { echo "Folder '$folder' not found."; exit 1; }

        local count
        count=$(jq --arg fid "$target_fid" '[.[] | select(.folderId == $fid)] | length' "$SERVERS_FILE")
        [[ "$count" -eq 0 ]] && { echo "No servers in '$folder'. Items need type=server field."; exit 1; }

        if [[ -n "$server" ]]; then
            jq --arg name "$server" --arg fid "$target_fid" \
                '.[] | select(.name == $name and .folderId == $fid)' "$SERVERS_FILE"
        else
            local selected_name
            selected_name=$(pick_server "$target_fid")
            jq --arg name "$selected_name" --arg fid "$target_fid" \
                '.[] | select(.name == $name and .folderId == $fid)' "$SERVERS_FILE"
        fi

    elif [[ -n "$server" ]]; then
        local result
        result=$(jq --arg name "$server" '.[] | select(.name == $name)' "$SERVERS_FILE")
        [[ -z "$result" ]] && { echo "Server '$server' not found. Run 'sshm --list'."; exit 1; }
        echo "$result"

    else
        local server_count
        server_count=$(jq 'length' "$SERVERS_FILE")
        [[ "$server_count" -eq 0 ]] && { echo "No servers found. Run 'sshm --help' for setup."; exit 1; }

        local target_fid
        target_fid=$(pick_folder)
        local selected_name
        selected_name=$(pick_server "$target_fid")
        jq --arg name "$selected_name" '.[] | select(.name == $name)' "$SERVERS_FILE"
    fi
}
