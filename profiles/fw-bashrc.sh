# ~/.bashrc for firewalls v0.4 (bash only). Same file on every machine:
# colours are worked out from the hostname and IP.
# No framework, no downloads, no command run by the prompt.

# nano is a package: fall back to vi (base system) if it is missing
if [ -x /usr/local/bin/nano ]; then
    EDITOR=/usr/local/bin/nano
else
    EDITOR=/usr/bin/vi
fi
VISUAL=$EDITOR
export EDITOR VISUAL

# Interactive shells only
case $- in
    *i*) ;;
    *) return ;;
esac

# History: bash alone keeps 500 lines and would trim the existing file
HISTSIZE=100000
HISTFILESIZE=100000
HISTCONTROL=ignoreboth      # skips duplicates and lines starting with a space
shopt -s histappend

# Never expand $(...) or variables inside the prompt
shopt -u promptvars

# Colours, worked out once at login
_p_os=$(command -p uname -s)
_p_host=$(command -p uname -n | LC_ALL=C command -p tr -cd 'A-Za-z0-9._-')
_p_short=${_p_host%%.*}     # used instead of \h, which prints the name unfiltered

# Deterministic colour selection
_p_colour_for() {
    printf '%s' "$1" | command -p cksum |
        LC_ALL=C command -p awk -v avoid="${2:-}" '
            {
                n = split("20 21 24 25 26 27 28 29 54 55 56 57 61 62 63 89 90 91 92 93 94 97 98 125 126 127 128 129 130 131 161 162 163", c)
                i = 1 + ($1 % n)
                if (c[i] == avoid)
                    i = 1 + (i % n)
                print c[i]
            }'
}

# Root is always red
if [ "$EUID" = 0 ]; then
    _p_colour=160
else
    _p_colour=$(_p_colour_for "$_p_host")
fi

# Detect local IPv4 address using system binaries
_p_ip=$(
    {
        case "$_p_os" in
            Linux)
                for _p_bin in /sbin/ip /usr/sbin/ip /bin/ip /usr/bin/ip; do
                    if [ -x "$_p_bin" ]; then
                        "$_p_bin" -4 addr show 2>/dev/null
                        break
                    fi
                done
                ;;
            FreeBSD|OpenBSD|NetBSD|Darwin)
                /sbin/ifconfig -a 2>/dev/null
                ;;
        esac
    } | command -p awk '$1 == "inet" && $2 !~ /^127\./ {
        split($2, a, "/")
        print a[1]
        exit
    }'
)

# IP colour
_p_ip_colour=$(_p_colour_for "${_p_ip:-$_p_host}" "$_p_colour")

case "${TERM:-dumb}" in
    xterm*|*256color*|screen*|tmux*)
        # Time | user@host (host colour) | folder (IP colour)
        PS1='\[\e[38;5;231;48;5;238m\] \A \[\e[38;5;238;48;5;'"$_p_colour"'m\]\[\e[38;5;231;48;5;'"$_p_colour"'m\] \u@'"$_p_short"' \[\e[38;5;'"$_p_colour"';48;5;'"$_p_ip_colour"'m\]\[\e[38;5;231;48;5;'"$_p_ip_colour"'m\] \w \[\e[0;38;5;'"$_p_ip_colour"'m\]\[\e[0m\] \$ '
        _prompt_bad='\[\e[1;38;5;196m\]'      # exit code in red
        _prompt_ok='\[\e[0m\] '
        printf '\033]0;%s\007' "$_p_host"
        ;;
    *)
        # Physical console: plain text
        PS1='\u@'"$_p_short"' \w \$ '
        _prompt_bad='rc='
        _prompt_ok=' '
        ;;
esac

# Before each prompt: hide folder names holding control characters. bash filters
# most of them itself, but not all (byte 0x9b can start an escape code).
# Then show the exit code of the last command before the $, if it was not 0.
_prompt_hook() {
    local rc=$?         # keep $? intact for other hooks
    case "$PWD" in
        *[![:print:]]*) PS1=${PS1/'\w'/'[unsafe name]'} ;;
        *)              PS1=${PS1/'[unsafe name]'/'\w'} ;;
    esac
    case "$PS1" in      # take the previous code out
        *"$_prompt_bad"*'\$ ') PS1=${PS1%"$_prompt_bad"*}'\$ ' ;;
    esac
    case "$rc:$PS1" in
        0:*)     ;;
        *'\$ ')  PS1=${PS1%'\$ '}$_prompt_bad$rc$_prompt_ok'\$ ' ;;
    esac
    return "$rc"
}
case "${PROMPT_COMMAND:-}" in
    *_prompt_hook*) ;;
    *) PROMPT_COMMAND="_prompt_hook${PROMPT_COMMAND:+; $PROMPT_COMMAND}" ;;
esac

unset -f _p_colour_for
unset _p_os _p_host _p_short _p_colour _p_ip _p_ip_colour

# Completion
bind 'set completion-ignore-case on'
bind 'set completion-map-case on'
bind 'set show-all-if-ambiguous on'

# Up/down: only lines starting with what you typed. Terminals send either code.
bind '"\e[A": history-search-backward'
bind '"\eOA": history-search-backward'
bind '"\e[B": history-search-forward'
bind '"\eOB": history-search-forward'
