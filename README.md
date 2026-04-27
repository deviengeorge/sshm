# sshm

A modular Bash tool for connecting to servers via SSH using credentials stored in [Bitwarden](https://bitwarden.com). Provides interactive server selection, SSH tunneling with saved presets, remote command execution, and clipboard password copy.

## Features

- **Interactive selection** — fuzzy-search folders and servers with [gum](https://github.com/charmbracelet/gum)
- **Tunnel presets** — save recurring tunnels (db, web, redis) as Bitwarden custom fields, launch by name
- **Multi-tunnel** — run multiple tunnels simultaneously with per-tunnel status monitoring
- **Remote commands** — execute commands on servers without an interactive shell
- **Clipboard copy** — copy server passwords to clipboard (Wayland & X11)
- **Session caching** — vault session token is cached so you only unlock once

## Installation

### Dependencies

| Tool | Purpose |
|------|---------|
| [bitwarden-cli](https://bitwarden.com/help/cli/) | Vault access |
| [jq](https://jqlang.github.io/jq/) | JSON parsing |
| [gum](https://github.com/charmbracelet/gum) | TUI prompts |
| [sshpass](https://sourceforge.net/projects/sshpass/) | Password-based SSH |

**Arch Linux:**

```bash
paru -S bitwarden-cli sshpass jq gum
```

**Debian / Ubuntu:**

```bash
# bitwarden-cli: download from https://bitwarden.com/help/cli/ or use npm/snap
sudo apt install jq sshpass
# gum: https://github.com/charmbracelet/gum#installation
```

**Fedora:**

```bash
sudo dnf install jq sshpass
# bitwarden-cli & gum: see links above
```

**macOS (Homebrew):**

```bash
brew install bitwarden-cli jq gum
brew install hudochenkov/sshpass/sshpass
```

For clipboard support: `wl-copy` (Wayland) or `xclip` (X11).

### Install sshm

```bash
git clone https://github.com/deviengeorge/sshm.git ~/.local/share/sshm
ln -s ~/.local/share/sshm/sshm ~/.local/bin/sshm
```

Make sure `~/.local/bin` is in your `PATH`.

### Bitwarden Setup

1. Log in: `bw login`
2. For each server, create a **Login** item in Bitwarden with:

| Custom Field | Value | Required |
|---|---|---|
| `type` | `server` | Yes |
| `ip` | Server IP or hostname | Yes |
| `port` | SSH port (default: 22) | No |
| `tunnel.db` | `5432:localhost:5432` | No |
| `tunnel.web` | `3000:localhost:3000` | No |
| `tunnel.<name>` | `local:host:remote` | No |

The item's **username** and **password** fields are used for SSH authentication.

## Usage

```bash
# Interactive mode — pick folder, then server
sshm

# Connect by server name
sshm "App Server"

# Pick server from a specific folder
sshm -f Production

# Remote command
sshm "App Server" -c "docker ps"

# Copy password to clipboard
sshm "App Server" -p

# List all servers
sshm -l
```

### Tunnels

```bash
# Ad-hoc tunnel
sshm "App Server" -t 5432:localhost:5432

# Use a saved preset
sshm "App Server" -t db

# Multiple tunnels at once
sshm "App Server" -t db -t web

# All saved presets
sshm "App Server" -t all

# Interactive preset picker
sshm "App Server" -t
```

Tunnel presets are stored as `tunnel.<name>` custom fields on the Bitwarden item. For example, a field named `tunnel.db` with value `5432:localhost:5432` can be launched with `sshm "Server" -t db`.

## Architecture

| File | Responsibility |
|------|----------------|
| `sshm` | Entry point: arg parsing, dependency checks, orchestration |
| `config.sh` | Shared constants (session path, color codes) |
| `session.sh` | Bitwarden vault unlock and session token management |
| `data.sh` | Vault sync, folder/item fetch, server filtering |
| `creds.sh` | Parse Bitwarden item JSON into credential globals and tunnel presets |
| `picker.sh` | Interactive gum-based folder, server, and tunnel selection |
| `actions.sh` | SSH connect, tunnel management, remote commands, clipboard, list |

## License

MIT
