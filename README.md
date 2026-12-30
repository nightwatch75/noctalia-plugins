# noctalia-plugins

Personal collection of [noctalia](https://github.com/noctalia-dev/noctalia) plugins.
Each plugin lives in its own subdirectory (`<plugin>/plugin.toml`), following
noctalia's git plugin-source convention.

Add this repo as a source in `~/.config/noctalia/config.toml`:

```toml
[[plugins.source]]
kind = "git"
name = "nightwatch75"
location = "https://github.com/nightwatch75/noctalia-plugins.git"
```

## Plugins

| Plugin | Id | Description |
|--------|----|-------------|
| [nnotes](nnotes/) | `nightwatch75/nnotes` | One-click scratchpad: a bar glyph toggles a floating editor panel on a single notes file, with autosave |
| [keysmith](keysmith/) | `nightwatch75/keysmith` | Password, key, htpasswd and JWT tools: a bar glyph opens a tabbed panel with Passgen (random or memorable), Keygen (`openssl rand`), a JWT decoder and htpasswd (with `$$` escape) |
| [dns-switcher](dns-switcher/) | `nightwatch75/dns-switcher` | Switch the system DNS resolver from the bar, with a right-click row menu to copy a provider's addresses or test a lookup through it without switching |
| [file-search](file-search/) | `nightwatch75/file-search` | Fuzzy search files and folders as you type (fzf-powered), across your search folder plus folders you add (or the whole system, remote mounts excluded) and/or the mounted USB disks; a right-click row menu to open, reveal or copy, and a disk usage donut showing what fills the folder; a Space tab (ncdu) to browse disk usage by folder or file type; a Content tab (rg) to search text inside files |
| [todo](todo/) | `nightwatch75/todo` | Prioritised to-do list on the bar: editable tasks with low/medium/important colour chips, drag reorder, bulk priority set, a right-click row menu for edit/priority/delete, due dates, and quick add from the launcher or a middle click |
| [kuma-status](kuma-status/) | `nightwatch75/kuma-status` | Uptime Kuma on the bar: overall state with up/down counts, and a panel with monitors grouped as in Kuma (or by tag), their last 40 heartbeats and your status pages, with the share of checks up in the header |
| [topgrade-wrapper](topgrade-wrapper/) | `nightwatch75/topgrade-wrapper` | Drive topgrade from the bar: a pending-update count per package manager, and the upgrade run in a terminal window |
| [claude-cockpit](claude-cockpit/) | `nightwatch75/claude-cockpit` | Live Claude Code sessions on the bar (who needs you, model, context, cost) with session/weekly limit rings, usage (rate limits, tokens, cost) and a session manager: browse every local session grouped by project, resume one in a terminal or copy its resume command, rename, preview, lock against deletion, delete or repair it, flag broken ones, clean up orphan leftovers, and open its project's CLAUDE.md in your editor; install, update and uninstall skills and mods |

## License

MIT — see [LICENSE](LICENSE).
