# Alpine shell profile v0.5: bash and busybox ash, for users and root.
# Same look on every machine: colours come from the hostname and IP.
# No framework, no downloads, no external command run by the prompt.
# Git is never executed: the branch name is read as text from .git/HEAD.

# PATH. Root: system folders only, so nothing is inherited from a user's PATH
# after a plain "su". Users: ~/.local/bin comes last, so a fake "su" or "doas"
# there never replaces the real one.
_p_uid=$(command -p id -u)
if [ "$_p_uid" = 0 ]; then
    PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
else
    case ":$PATH:" in
        *":$HOME/.local/bin:"*) ;;
        *) [ -O "$HOME/.local/bin" ] && PATH=${PATH:+$PATH:}$HOME/.local/bin ;;
    esac
fi
export PATH

# nano is a package: fall back to vi (busybox) if it is missing
if [ -x /usr/bin/nano ]; then
    EDITOR=/usr/bin/nano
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

# Folder and Git part of the prompt, into _prompt_mid. Builtins only.
_prompt_build() {
    # Hide folder names holding control characters: ash prints them raw
    case "$PWD" in
        *[![:print:]]*) _prompt_mid='[unsafe name] ' ;;
        *)              _prompt_mid='\w ' ;;
    esac

    # Find .git here or in a parent folder; stop if there is none
    case "$PWD" in
        /*) ;;
        *)  return 0 ;;     # not a full path: the loop below would never end
    esac
    _prompt_dir=${PWD%/}
    while [ ! -e "$_prompt_dir/.git" ]; do
        [ -n "$_prompt_dir" ] || return 0
        _prompt_dir=${_prompt_dir%/*}
    done
    _prompt_git=$_prompt_dir/.git

    # Only your own .git, and no links: the owner of a file can make opening it
    # block, so another user's .git in /tmp could freeze this shell
    [ -O "$_prompt_git" ] && [ ! -L "$_prompt_git" ] || return 0

    # Worktrees, submodules: .git is a file "gitdir: PATH"
    if [ -f "$_prompt_git" ]; then
        _prompt_read "$_prompt_git"
        case "$_prompt_line" in
            'gitdir: /'*) _prompt_git=${_prompt_line#gitdir: } ;;
            'gitdir: '*)  _prompt_git=$_prompt_dir/${_prompt_line#gitdir: } ;;
        esac
    fi

    _prompt_read "$_prompt_git/HEAD"
    _prompt_ref='?'
    case "$_prompt_line" in
        'ref: refs/heads/'*)
            _prompt_ref=${_prompt_line#ref: refs/heads/}
            # Whitelist: nothing a prompt could interpret
            case "$_prompt_ref" in
                *[!A-Za-z0-9._/@#+=-]*) _prompt_ref='[unsafe name]' ;;
            esac
            [ "${#_prompt_ref}" -le 60 ] || _prompt_ref='[long name]'
            ;;
        [0-9a-f][0-9a-f][0-9a-f][0-9a-f]*)
            _prompt_ref='[detached]' ;;
    esac
    _prompt_mid="$_prompt_mid$_prompt_icon $_prompt_ref "
}

# Exit code $1 of the last command, into _prompt_err. Empty if it was 0.
_prompt_status() {
    _prompt_err=
    [ "$1" = 0 ] || _prompt_err=$_prompt_bad$1$_prompt_ok
}

# First line of file $1 into _prompt_line, 512 characters at most.
# Regular files only: a named pipe would hang the shell.
_prompt_read() {
    _prompt_line=
    [ -f "$1" ] && [ -r "$1" ] || return 0
    IFS= read -r -n 512 _prompt_line 2>/dev/null <"$1"
    return 0
}

# Colours, worked out once at login. "command -p" ignores a fake tool in PATH.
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
_p_host=$(command -p uname -n | LC_ALL=C command -p tr -cd 'A-Za-z0-9._-')
_p_short=${_p_host%%.*}     # used instead of \h, which prints the name unfiltered
_p_ip=$(/sbin/ip -4 addr show 2>/dev/null |
    command -p awk '$1 == "inet" && $2 !~ /^127\./ { split($2, a, "/"); print a[1]; exit }')

# Root is always red
if [ "$_p_uid" = 0 ]; then
    _p_c=160
else
    _p_c=$(_p_colour_for "$_p_host")
fi
_p_i=$(_p_colour_for "${_p_ip:-$_p_host}" "$_p_c")

case "${TERM:-dumb}" in
    xterm*|*256color*|screen*|tmux*)
        # Time | user@host (host colour) | folder and branch (IP colour)
        _p_a=$(printf '\356\202\260')           # arrow, U+E0B0
        _prompt_icon=$(printf '\356\202\240')   # branch, U+E0A0
        _prompt_head='\[\e[38;5;231;48;5;238m\] \A \[\e[38;5;238;48;5;'$_p_c'm\]'$_p_a
        _prompt_head=$_prompt_head'\[\e[38;5;231;48;5;'$_p_c'm\] \u@'$_p_short' \[\e[38;5;'$_p_c';48;5;'$_p_i'm\]'$_p_a
        _prompt_head=$_prompt_head'\[\e[38;5;231;48;5;'$_p_i'm\] '
        _prompt_end='\[\e[0;38;5;'$_p_i'm\]'$_p_a'\[\e[0m\] '
        _prompt_bad='\[\e[1;38;5;196m\]'      # exit code in red
        _prompt_ok='\[\e[0m\] '
        printf '\033]0;%s\007' "$_p_host"
        ;;
    *)
        # Physical console: plain text
        _prompt_icon=git:
        _prompt_head='\u@'$_p_short' '
        _prompt_end=
        _prompt_bad='rc='
        _prompt_ok=' '
        ;;
esac

if [ -n "${BASH_VERSION:-}" ]; then
    # Never expand $(...) or variables inside the prompt
    shopt -u promptvars

    # Before each prompt: rebuild our part only. Keeps a "(venv)" prefix, and
    # leaves a prompt you set yourself alone.
    _prompt_hook() {
        _prompt_rc=$?       # keep $? intact for other hooks
        case "$PS1" in
            *"$_prompt_head"*)
                _prompt_build
                _prompt_status "$_prompt_rc"
                PS1=${PS1%%"$_prompt_head"*}$_prompt_head$_prompt_mid$_prompt_end$_prompt_err'\$ ' ;;
        esac
        return "$_prompt_rc"
    }
    PS1=$_prompt_head$_prompt_end'\$ '

    # Add our hook once; existing hooks are kept
    case "${PROMPT_COMMAND:-}" in
        *_prompt_hook*) ;;
        *) PROMPT_COMMAND="_prompt_hook${PROMPT_COMMAND:+; $PROMPT_COMMAND}" ;;
    esac

    # History: bash alone keeps 500 lines and would trim the existing file
    HISTSIZE=100000
    HISTFILESIZE=100000
    HISTCONTROL=ignoreboth      # skips duplicates and lines starting with a space
    shopt -s histappend

    # Completion
    bind 'set completion-ignore-case on'
    bind 'set completion-map-case on'
    bind 'set show-all-if-ambiguous on'

    # Up/down: only lines starting with what you typed. Terminals send either code.
    bind '"\e[A": history-search-backward'
    bind '"\eOA": history-search-backward'
    bind '"\e[B": history-search-forward'
    bind '"\eOB": history-search-forward'

elif [ -n "${BB_ASH_VERSION:-}" ]; then
    # ash has no hook, but it runs $(...) in PS1. This text is fixed, and ash
    # does not expand the result again, so names cannot run commands.
    PS1=$_prompt_head'$(_prompt_status $?; _prompt_build; printf %s "$_prompt_mid$_prompt_end$_prompt_err")\$ '

else
    PS1='$ '        # other shell: nothing to expand
fi

unset -f _p_colour_for
unset _p_uid _p_host _p_short _p_ip _p_c _p_i _p_a
