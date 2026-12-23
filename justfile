home_pkgs := "zsh bash misc claude agents omp bin"
# OMP leaves a lock file beside its linked config.
stow_flags := "--no-folding --ignore='[.]bak([.].*)?$' --ignore='[.]lock$'"

# Other programs replace these files, which would break a symlink.
copies := "config/omarchy/shell.json config/omarchy/shell.toml config/alacritty/alacritty.toml home/claude/.claude/themes/omarchy.json"

# symlink everything
install:
    #!/usr/bin/env bash
    set -euo pipefail
    for pkg in {{home_pkgs}}; do
        echo "Stowing $pkg..."
        stow -d home {{stow_flags}} -t "$HOME" "$pkg"
    done
    echo "Stowing config..."
    stow {{stow_flags}} -t "$HOME/.config" config

# remove symlinks
uninstall:
    #!/usr/bin/env bash
    set -euo pipefail
    for pkg in {{home_pkgs}}; do
        echo "Unstowing $pkg..."
        stow -D -d home {{stow_flags}} -t "$HOME" "$pkg"
    done
    echo "Unstowing config..."
    stow -D {{stow_flags}} -t "$HOME/.config" config

# prune stale + restow
reinstall:
    #!/usr/bin/env bash
    set -euo pipefail
    for pkg in {{home_pkgs}}; do
        echo "Restowing $pkg..."
        stow -R -d home {{stow_flags}} -t "$HOME" "$pkg"
    done
    echo "Restowing config..."
    stow -R {{stow_flags}} -t "$HOME/.config" config

# first-time: adopt existing files into the repo
adopt:
    #!/usr/bin/env bash
    set -euo pipefail
    for pkg in {{home_pkgs}}; do
        echo "Adopting $pkg..."
        stow --adopt -d home {{stow_flags}} -t "$HOME" "$pkg"
    done
    echo "Adopting config..."
    stow --adopt {{stow_flags}} -t "$HOME/.config" config

# dry-run all packages; return failure if any package conflicts
check:
    #!/usr/bin/env bash
    set -uo pipefail
    failed=0
    for pkg in {{home_pkgs}}; do
        echo "Checking $pkg..."
        stow -n -d home {{stow_flags}} -t "$HOME" "$pkg" 2>&1 || failed=1
    done
    echo "Checking config..."
    stow -n {{stow_flags}} -t "$HOME/.config" config 2>&1 || failed=1
    exit "$failed"

# report anything missing from GitHub; nonzero exit if something is
[no-exit-message]
status:
    #!/usr/bin/env bash
    set -uo pipefail
    report=$(
        # Switching themes rewrites Claude's palette, which isn't worth a reminder.
        just stale-copies | grep -v /themes/ | sed 's/ .*//; s/^/Out of date: /'
        just check &>/dev/null || echo "Broken links: run just check"
        # hyprland.lua fails to load on a new machine if a module it requires is missing.
        find "$HOME/.config/hypr" -type f -name '*.lua' -printf 'Not in the repo: hypr/%P\n'
        files=$(git status --porcelain | wc -l)
        ((files)) && echo "Uncommitted files: $files"
        commits=$(git rev-list --count --branches --not --remotes)
        ((commits)) && echo "Unpushed commits: $commits"
    )
    if [[ $report ]]; then
        echo "$report"
        exit 1
    fi
    echo "Up to date"

# copy in the files that can't be links, then run status
sync:
    #!/usr/bin/env bash
    set -euo pipefail
    just stale-copies | while read -r copy live; do
        cp "$live" "$copy"
        echo "Updated $copy"
    done
    just status || true

# list copies that differ from their live file: path in the repo, live path
[private]
stale-copies:
    #!/usr/bin/env bash
    set -uo pipefail
    for copy in {{copies}}; do
        case $copy in
        config/*) live=$HOME/.config/${copy#config/} ;;
        home/*) live=$HOME/${copy#home/*/} ;;
        esac
        cmp -s "$live" "$copy" || echo "$copy $live"
    done

# list packages
list:
    @echo "Home packages: {{home_pkgs}}"
    @echo "Config: single package (config/)"
