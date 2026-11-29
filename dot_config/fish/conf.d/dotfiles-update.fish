# Zero-lag Oh-My-Zsh-style dotfiles update check for interactive fish shells.
# Fetches origin in the background at most once per DOTFILES_UPDATE_INTERVAL (default 24h)
# and prompts when new commits are waiting on the upstream tracking branch.

if not status is-interactive
    return
end

function __dotfiles_check_update --on-event fish_prompt
    # Run once per shell session, then unregister this hook.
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

    # 1. Instant local check: are we already behind origin?
    set -l behind (git -C "$repo" rev-list --count 'HEAD..@{u}' 2>/dev/null)
    if test -n "$behind"; and test "$behind" -gt 0
        set -l last_prompt 0
        if test -f "$prompt_stamp"
            set last_prompt (cat "$prompt_stamp" 2>/dev/null; or echo 0)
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

    # 2. Async background fetch (0ms added to shell startup).
    set -l last_fetch 0
    if test -f "$fetch_stamp"
        set last_fetch (cat "$fetch_stamp" 2>/dev/null; or echo 0)
    end
    if test (math "$now - $last_fetch") -ge "$fetch_interval"
        echo "$now" >"$fetch_stamp"
        fish -c "git -C '$repo' fetch --quiet origin" >/dev/null 2>&1 &
        disown 2>/dev/null
    end
end
