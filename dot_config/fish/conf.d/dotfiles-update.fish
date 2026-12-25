# Periodic background dotfiles update check for interactive fish shells.
# Fetches origin at most once per DOTFILES_UPDATE_INTERVAL (default 24h)
# and prompts when new commits are waiting on the upstream tracking branch.

if not status is-interactive
    return
end

function __dotfiles_check_update --on-event fish_prompt
    functions -e __dotfiles_check_update

    set -l repo "$HOME/.local/share/chezmoi"
    if not test -d "$repo/.git"; or not command -q git
        return
    end

    set -l cache_dir "$HOME/.cache"
    mkdir -p "$cache_dir"
    set -l fetch_stamp "$cache_dir/dotfiles-update-fetch"
    set -l prompt_stamp "$cache_dir/dotfiles-update-prompt"

    set -l fetch_interval 86400
    if set -q DOTFILES_UPDATE_INTERVAL
        set fetch_interval "$DOTFILES_UPDATE_INTERVAL"
    end
    set -l prompt_interval 43200
    set -l now (date +%s)

    # 1. Local check: are we already behind origin?
    set -l behind (git -C "$repo" rev-list --count 'HEAD..@{u}' 2>/dev/null)
    if test -n "$behind"; and test "$behind" -gt 0
        set -l last_prompt 0
        if test -f "$prompt_stamp"
            set -l raw (string trim -- (cat "$prompt_stamp" 2>/dev/null))
            if string match -qr '^[0-9]+$' -- "$raw"
                set last_prompt "$raw"
            end
        end
        if test (math "$now - $last_prompt") -ge "$prompt_interval"; and isatty stdin
            echo "$now" >"$prompt_stamp"
            set_color cyan
            printf '[dotfiles] %s update(s) available from upstream.\n' "$behind"
            set_color normal
            read -l -P '[dotfiles] Run dotfiles-update now? [y/N] ' reply
            switch (string lower -- "$reply")
                case y yes
                    if test -x "$HOME/.local/bin/dotfiles-update"
                        "$HOME/.local/bin/dotfiles-update"
                    else if command -q chezmoi
                        chezmoi update
                    end
                case '*'
                    printf '[dotfiles] Skipped. Run "dotfiles-update" anytime.\n'
            end
        end
    end

    # 2. Background fetch so shell startup isn't blocked.
    set -l last_fetch 0
    if test -f "$fetch_stamp"
        set -l raw (string trim -- (cat "$fetch_stamp" 2>/dev/null))
        if string match -qr '^[0-9]+$' -- "$raw"
            set last_fetch "$raw"
        end
    end
    if test (math "$now - $last_fetch") -ge "$fetch_interval"
        echo "$now" >"$fetch_stamp"
        git -C "$repo" fetch --quiet origin >/dev/null 2>&1 &
        disown 2>/dev/null
    end
end
