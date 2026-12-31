# Homebrew (Apple Silicon)
if test -x /opt/homebrew/bin/brew
    /opt/homebrew/bin/brew shellenv fish | source
end

# Paths (failure-safe)
fish_add_path --path --prepend "$HOME/.local/bin"

# mise runtime & dev tool manager
if command -q mise
    if status is-interactive
        mise activate fish | source
    else
        mise activate fish --shims | source
    end
end

# Environment
if command -q hx
    set -gx EDITOR hx
else if command -q helix
    set -gx EDITOR helix
end

# Interactive config
if status is-interactive
    set -g fish_greeting
    if command -q zoxide
        zoxide init fish --cmd cd | source
    end
end

# OrbStack (only if installed)
if test -f "$HOME/.orbstack/shell/init2.fish"
    source "$HOME/.orbstack/shell/init2.fish"
end
