# Zabbix Problems for Omarchy

[Guida in italiano](README.it.md)

A bar widget for [Omarchy](https://omarchy.org) with your Zabbix problems: the
counts as `disaster/high/average/warning` in the bar, the list in a popup, and a
desktop notification when something serious breaks.

## Credits

Based on [geoweir/zabbix-bar](https://github.com/geoweir/zabbix-bar) by George
Weir (MIT, see [LICENSE](LICENSE)), which shows the four counts in the bar. This
version adds the popup list, ignoring problems, notifications, the warning when
the server cannot be reached, translations, and support for Zabbix before 6.4.

## Use

- Left click opens the popup, right click refreshes.
- Click a severity to filter the list, a problem to open it in Zabbix.
- The crossed-out eye ignores a problem: it leaves the list and the counts until
  it recovers. If it fires again, it shows again. The line at the bottom of the
  popup lists the ignored ones, to bring them back.
- A new **high** or **disaster** problem sends a notification; click it to open
  the problem. More than three at once are grouped into one.
- `⚠ Zabbix` in the bar means the server could not be read. The popup says why
  and keeps the last good list.

Ignoring is local to this computer; nothing is changed in Zabbix. Information
and not classified problems, disabled hosts and triggers, and dependent triggers
are left out.

## Requirements

- Omarchy with the Quickshell bar, `curl`, `jq`, `flock` and `xdg-open`.
- Zabbix 5.4 or later, and an API token with read access.

## Install

```bash
omarchy plugin add https://github.com/piermark/omarchy-zabbix-problems.git --enable
```

Create the token in Zabbix (Users > API tokens; before 6.4, Administration >
General > API tokens), for a user that can only read. Then create
`~/.config/omarchy/zabbix-bar.env`:

```bash
ZABBIX_URL="https://zabbix.example.com/zabbix"
ZABBIX_API_TOKEN="paste-token-here"
# Optional
ZABBIX_TIMEOUT_SECONDS=8
# Optional: allow plain http to a server that has no https (see below)
# ZABBIX_ALLOW_HTTP=1
```

It holds your token, so make it readable only by you:

```bash
chmod 600 ~/.config/omarchy/zabbix-bar.env
```

`ZABBIX_URL` must use `https`, because over `http` the token crosses the network
in the clear. `http://localhost`, `http://127.0.0.1` and `http://[::1]` are
accepted. For a server that only offers plain http, set `ZABBIX_ALLOW_HTTP=1` in
the same file. **Warning:** anyone on the network path can then read your token.
Use it only on a network you trust.
It must start with `https://` (or `http://`): an address without the scheme is
refused.

The file is read as settings, not run as a shell script. Only `ZABBIX_URL`,
`ZABBIX_API_TOKEN` (or `ZABBIX_TOKEN`), `ZABBIX_TIMEOUT_SECONDS` and
`ZABBIX_ALLOW_HTTP` are used; other lines are ignored. It must belong to you and
must not be writable by others, otherwise the widget refuses it: `chmod 600` fixes
that.

A reply from the server larger than 16 MiB is refused before it is read or
parsed.

After an update, run `omarchy restart shell` to load the new code.

## Settings

`refreshSeconds` in the widget's entry in `~/.config/omarchy/shell.json`: 60 by
default, at least 15.

## Troubleshooting

```bash
bash ~/.config/omarchy/plugins/community.zabbix-problems/zabbix-counts          # what the bar reads
bash ~/.config/omarchy/plugins/community.zabbix-problems/zabbix-counts --debug  # the triggers behind the counts
```

The widget asks the server for its version and sends the token the way it
expects: an `Authorization: Bearer` header from 6.4 on, the JSON `auth` field
before that. Tested against a real 6.2 server; the header only against a
simulated one.

## Files

In `~/.local/state/omarchy/`: `zabbix-ignored.json` (ignored problems) and
`zabbix-known.json` (problems already notified). Delete them to start over.

## Update and remove

```bash
omarchy plugin update community.zabbix-problems
omarchy plugin remove community.zabbix-problems
```

Its settings stay in `~/.config/omarchy/zabbix-bar.env`, and its state files in `~/.local/state/omarchy/` (see Files); delete them too if you want them gone.
