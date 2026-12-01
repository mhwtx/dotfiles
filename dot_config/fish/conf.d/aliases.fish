# Aliases & abbreviations — managed by chezmoi; edit here, not with `funcsave`/`abbr` at the prompt.
status is-interactive; or return

# Aliases (eza check is at call time: conf.d loads before config.fish runs `mise activate`)
function ls --wraps=eza --description 'alias ls=eza -lh --icons=always'
    if command -q eza
        eza -lh --icons=always $argv
    else
        command ls $argv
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
