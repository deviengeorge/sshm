# Tunnel Presets Design

Save per-server SSH tunnel configurations in Bitwarden so they can be recalled by name instead of re-typed every time.

## Requirements

- Multiple named tunnel presets per server
- Open several tunnels simultaneously
- Interactive multi-select picker (`gum choose --no-limit`)
- CLI selection by name: `sshm "App Server" -t db -t web`
- `-t all` shortcut to open every preset
- Raw ad-hoc tunnels still work: `-t 5432:localhost:5432`
- No-value `-t` triggers interactive picker

## Bitwarden Data Model

Tunnel presets are stored as custom fields on the existing server Login item using a `tunnel.<name>` naming convention:

```
Name:     App Server
Username: deploy
Password: ••••••••

Custom Fields:
  type         = server
  ip           = 10.0.1.50
  port         = 22
  tunnel.db    = 5432:localhost:5432
  tunnel.web   = 3000:localhost:3000
  tunnel.redis = 6379:localhost:6379
```

Any custom field where the name starts with `tunnel.` is a tunnel preset. The part after the dot is the preset name. The value is the standard `local:host:remote` SSH forwarding string.

## CLI Interface

The `-t` flag is overloaded — detection logic determines the type:

| Input | Behavior |
|-------|----------|
| `-t db` | Look up preset name `db` in `S_TUNNELS` |
| `-t db -t web` | Open both presets simultaneously |
| `-t all` | Open every saved preset |
| `-t 5432:localhost:5432` | Ad-hoc raw forwarding (contains `:`) |
| `-t` (no value / last arg) | Interactive multi-select picker |

Multiple `-t` flags accumulate into an array. Ad-hoc and named presets can be mixed.

## Multiple Simultaneous Tunnels

Each tunnel is a separate background SSH process:

- Each gets its own `sshpass ssh -L ... -N &` with PID tracked in an array
- Status output lists all active tunnels:

```
 App Server
 tunnel db    -> localhost:5432 (pid 12340)
 tunnel web   -> localhost:3000 (pid 12341)
 tunnel redis -> localhost:6379 (pid 12342)

 3 tunnels active — Press Ctrl+C to stop
```

- Health check loop monitors all PIDs — reports which tunnel dropped
- Ctrl+C kills all tunnel PIDs
- If one tunnel fails to start, report it but keep others running

## Interactive Tunnel Picker

Shown when `-t` is passed with no value and the server has `tunnel.*` fields:

```
? Select tunnels:
  [x] db     5432:localhost:5432
  [ ] web    3000:localhost:3000
  [ ] redis  6379:localhost:6379
```

- Uses `gum choose --no-limit` for multi-select
- Only shown if server has tunnel presets
- If no presets exist and `-t` has no value: error with `"No tunnel presets for '<name>'. Use -t local:host:remote for ad-hoc."`

## Data Flow

### Extraction (`creds.sh`)

`extract_creds()` gains a new global — an associative array:

```bash
declare -gA S_TUNNELS=()
while IFS=$'\t' read -r tname tval; do
    S_TUNNELS["$tname"]="$tval"
done < <(echo "$item" | jq -r '
    [(.fields // [])[] | select(.name | startswith("tunnel."))]
    | .[] | [(.name | sub("^tunnel\\."; "")), .value] | @tsv')
```

### Resolution (`actions.sh`)

New `resolve_tunnels()` function takes raw `-t` arguments and returns final forwarding strings:

- Value contains `:` — use as-is (ad-hoc)
- Value is `all` — return all values from `S_TUNNELS`
- Otherwise — look up name in `S_TUNNELS`, error if not found
- No value — call `pick_tunnels()`, return selected

### Picker (`picker.sh`)

New `pick_tunnels()` function presents `gum choose --no-limit` with preset names and their forwarding strings.

## File Changes

| File | Change |
|------|--------|
| `creds.sh` | `extract_creds()` populates `S_TUNNELS` associative array from `tunnel.*` fields |
| `actions.sh` | New `resolve_tunnels()`. `do_connect()` refactored for multiple simultaneous tunnels with PID array, multi-tunnel status, grouped cleanup |
| `sshm` | `-t` flag accumulates into an array. Detects no-value `-t` for interactive mode |
| `picker.sh` | New `pick_tunnels()` using `gum choose --no-limit` |
| `actions.sh` `do_list()` | Show saved tunnel presets in server list output |

No new files. All changes fit into existing modules following current responsibilities.
