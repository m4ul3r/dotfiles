# dotfiles

Stow-managed dotfiles for XPS running omarchy v4 (Hyprland, Lua config).

## Structure

```
home/    -> per-app stow packages, target: ~
config/  -> single stow package, target: ~/.config
```

## Usage

```bash
just install     # create symlinks
just uninstall   # remove symlinks
just reinstall   # prune stale + restow
just adopt       # first-time setup (adopt existing files)
just check       # dry-run all packages; nonzero exit if any package conflicts
just status      # report anything missing from GitHub; nonzero exit if something is
just sync        # copy in the files that can't be links, then run status
just list        # list packages
```

Git and all Stow recipes ignore `*.bak` and `*.bak.*` backup files, and Stow also
ignores `*.lock`. `just check` reports all package conflicts before returning
failure. If an update replaces a managed symlink with a regular file, compare its
contents before adopting it; `just adopt` imports live files into the repository.

## Keeping it current

Most live files are symlinks into this repo, so an edit shows up in `git status`
right away. After changing something, run `just sync`, read the diff for secrets
(this repo is public), then commit and push. At login, the
`post-boot.d/dotfiles-status` hook runs `just status` and sends a notification
if anything is missing from GitHub.

## Other machines

The Beelink and the desktop share only the agent setup: the Tern skill and the
rules in `home/claude/.claude/CLAUDE.md`. They use plain links into their own
checkout instead of Stow, so the `just` recipes are for the XPS only.

```bash
git clone git@github.com:m4ul3r/dotfiles.git /opt/dotfiles
mkdir -p ~/.agents/skills ~/.claude ~/.omp/agent
ln -s /opt/dotfiles/home/agents/.agents/skills/tern ~/.agents/skills/tern
ln -s /opt/dotfiles/home/claude/.claude/CLAUDE.md ~/.claude/CLAUDE.md
ln -s ~/.claude/CLAUDE.md ~/.omp/agent/RULES.md   # OMP doesn't read ~/.claude
ln -s ~/.agents/skills/tern/scripts/open-work ~/.local/bin/open-work
```

`tern-host` runs `tern` over noninteractive SSH, so `~/.local/bin` must be on the
PATH in `~/.zshenv`. Run `git pull` to get changes made on another machine. OMP's
`config.yml` and Tern's `settings.json` stay separate on each machine.

## What's tracked

**home/** (per-app packages symlinked into `~`)
- `zsh/` - `.zshrc`, `.zshenv` (oh-my-zsh crunch, zoxide `zd`, RE/agent aliases)
- `bash/` - `.bashrc`, `.bash_profile`, `.profile` (thin shims sourcing omarchy defaults)
- `misc/` - `.gdbinit` (pwndbg), `.gdbearlyinit` (quiet startup), `.XCompose`
- `bin/` - hand-written `~/.local/bin` helpers: `hypr-maximize-toggle` (SUPER+M
  scrolling-layout workaround), `omarchy-brightness-display` (0%-floor fork that
  shadows the omarchy bin), `omarchy-power-notify` (udev-triggered AC notify;
  the udev rule itself lives outside this repo), `omarchy-launch-dropterm`
  (drop-down terminal, not bound to a key at the moment), and a link to the Tern
  skill's `open-work`
- `claude/` - `~/.claude` as a whitelist-only package: settings.json, CLAUDE.md,
  statusline-command.sh, themes/omarchy.json. Everything else under `~/.claude`
  (credentials, history, sessions, skills) is blocked by `.gitignore`.
- `agents/` - the custom Tern skill in `~/.agents/skills/tern`. `tern-host status`
  can only report on a remote machine that has it too, see
  [Other machines](#other-machines). It includes `open-work`, which lists what
  agents left open on every machine: questions for you, work sitting in `/tmp`,
  running and finished chats, and unsynced copies of this setup.
- `omp/` - OMP's `config.yml`, whitelisted the same way

**config/** (single package symlinked into `~/.config/`)
- `hypr/` - omarchy v4 Lua config: bindings (vim-style hjkl, group state machine,
  resize submap), gestures, scrolling layout, looknfeel, autostart (hyprpm
  bootstrap), hypridle/hyprlock/hyprsunset/xdph. `workspaces-dock.lua` gives
  workspaces 1-10 to whichever display is active alone, and 11-20 to an external
  beside the laptop. `monitors.lua` keeps VRR always on while on battery.
- `systemd/` - `vrr-follow-power.service`, which re-applies that VRR setting when
  the charger is plugged in or unplugged. On a new machine, enable it with
  `systemctl --user enable --now vrr-follow-power`.
- `omarchy/` - shell.json/shell.toml snapshots, `m4ul3r.workspaces` plugin fork,
  menu extension, hooks, branding, dell-haptic.conf
- `ghostty/` - primary terminal
- `alacritty/` - fallback terminal (snapshot, see below)
- `nvim/` - LazyVim, omarchy theme hot-reload, transparency overrides
- `tmux/` - C-a prefix, vi copy mode, M-Enter splits, transparent theme
- `tern/` - settings.json and the Host Fold sidebar plugin. Hosts, host keys and
  tokens in the same folder are blocked by `.gitignore`. Tern doesn't load plugin
  files that are symlinks, so stow skips the plugin. Load it from here with
  `tern plugin link "$PWD/config/tern/plugins/host-fold"`, or on a machine
  without this repo:
  `tern plugin install github.com/m4ul3r/dotfiles/config/tern/plugins/host-fold`
- `herdr/` - config.toml (tmux-style keys) and `config-gpui.local.toml`, the
  Herdr App overrides
- `voxtype/` - dictation settings
- `git/` - global ignore file, Git LFS and GitHub/Gist credential helpers via
  `mise exec -- gh auth git-credential`, using the configured gh version without
  hardcoding a version directory or running the Omarchy auto-install wrapper
- `walker/`

## Snapshots (tracked but not symlinked)

Some writers replace their file via atomic rename, which destroys a symlink,
so these are excluded from stow (`.stow-local-ignore` files) and `just sync`
copies them into the repo:

- `config/omarchy/shell.json`, `shell.toml` - written by omarchy-bar / shell
- `config/alacritty/alacritty.toml` - regenerated by omarchy theme-set
- `home/claude/.claude/themes/omarchy.json` - rewritten on every theme switch, so
  `just status` leaves it out

## Not tracked

- `~/.local/state/omarchy/current/` - theme state, regenerated on theme switch
- `~/.local/state/omarchy/monitors/` - resolution, scale and arrangement picked in
  the monitor panel, which override `monitors.lua` for that monitor
- `~/.config/omarchy/hooks/theme-set.d/10-owe-sync` and `omaterm`, and
  `~/.config/omarchy/themed/tern.json.tpl` - installed by owe and omaterm
- `~/.config/nvim/lazy-lock.json` - auto-generated plugin lock
- `~/.config/nvim/lua/config/remote_clipboard.lua` - installed by omarchy
  migration `1781587663`; `options.lua` pcall-guards the require so a fresh
  stow works before that migration runs
- `~/.claude/hooks/herdr-agent-state.sh` - referenced by the SessionStart hook
  in settings.json, but installed and managed by herdr, not this repo

## Dependencies

GNU Stow and just manage installation. The Git credential helpers require Mise
with gh configured and authenticated; Git LFS repositories require git-lfs.

Tern's `omarchy` theme is generated by [omaterm](https://github.com/betizzel/omaterm).
Herdr's `ALT+D` binding needs the [bn lens](https://github.com/m4ul3r/bn-lens)
plugin. Voxtype needs its GPU build and the model named in its config:

```bash
sudo voxtype setup gpu --enable
voxtype setup --download --model parakeet-ultra-Q8_0.gguf
```

The following Hyprland plugin is installed outside this repo; its configuration
and bindings are guarded when it is missing.

- [hyprland-scroll-overview](https://github.com/yayuuu/hyprland-scroll-overview) -
  niri-style workspace overview (`SUPER + W`, 3-finger vertical swipe).
  Managed by hyprpm (state in `/var/cache/hyprpm/$USER`, invisible to config greps):

  ```bash
  hyprpm add https://github.com/yayuuu/hyprland-scroll-overview.git
  hyprpm enable scrolloverview
  hyprpm reload
  ```

  ABI-sensitive: rerun `hyprpm update` after Hyprland updates to rebuild.

The shell snapshot also references externally installed plugins:

- `tornikegomareli.spaces` - `https://github.com/tornikegomareli/omarchy-spaces.git`
- `troyseff.better-battery` - `https://github.com/Troyseff/Better-Battery.git`
- `felixzsh.key-visualizer` - `https://github.com/felixzsh/omarchy-key-visualizer.git`
- `io.github.sirjul1337.lock-explorer` - `https://github.com/SirJul1337/omarchy-lock-explorer.git`
- `io.voxtype.settings` - shipped by `voxtype-bin`; link
  `/usr/share/voxtype/omarchy-plugin/io.voxtype.settings` into
  `~/.config/omarchy/plugins/`.

Restore these plugins before applying the shell snapshot on a fresh machine,
especially the lock replacement. `m4ul3r.workspaces` is retained but the
current bar uses `tornikegomareli.spaces`.
