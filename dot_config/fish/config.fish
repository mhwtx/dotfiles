# Homebrew (Apple Silicon or Intel)
if test -x /opt/homebrew/bin/brew
    /opt/homebrew/bin/brew shellenv fish | source
else if test -x /usr/local/bin/brew
    /usr/local/bin/brew shellenv fish | source
end

# Paths (failure-safe)
fish_add_path --path --prepend "$HOME/.local/bin"
if test -d "$HOME/.lmstudio/bin"
    fish_add_path --path --append "$HOME/.lmstudio/bin"
end
if test -d /opt/cuda/bin
    fish_add_path --path --append /opt/cuda/bin
end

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
end

# Interactive config
if status is-interactive
    set -g fish_greeting
    if command -q zoxide
        zoxide init fish --cmd cd | source
    end
end

# Abbreviations
abbr -a c chezmoi
abbr -a cls clear
abbr -a d docker
abbr -a e exit
abbr -a ff fastfetch
abbr -a k kubectl
abbr -a nsmi nvidia-smi
abbr -a t temporal
abbr -a tf tofu

# OrbStack (only if installed)
if test -f "$HOME/.orbstack/shell/init2.fish"
    source "$HOME/.orbstack/shell/init2.fish"
end
