# $OpenBSD: dot.profile,v 1.10 2023/11/16 16:03:51 millert Exp $
#
# sh/ksh initialization for root on firewalls, v0.3 - no bash needed.
# Local changes: editor and prompt. Same look as fw-bashrc.sh, host in red.

PATH=/sbin:/usr/sbin:/bin:/usr/bin:/usr/X11R6/bin:/usr/local/sbin:/usr/local/bin
export PATH
: ${HOME='/root'}
export HOME
umask 022

# nano is a package: fall back to vi (base system) if it is missing
if [ -x /usr/local/bin/nano ]; then
	VISUAL=nano
else
	VISUAL=vi
fi
export VISUAL

case "$-" in
*i*)    # interactive shell
	if [ -x /usr/bin/tset ]; then
		eval `/usr/bin/tset -IsQ '-munknown:?vt220' $TERM`
	fi

	# Hostname without anything a terminal could interpret
	_host=$(uname -n | LC_ALL=C tr -cd 'A-Za-z0-9._-')

	# Folder name, or a fixed text if it holds control characters: ksh
	# prints them raw. Accented letters count as unsafe here.
	_prompt_folder() {
		case "$PWD" in
		*[![:print:]]*) print -rn -- '[unsafe name]' ;;
		*) print -rn -- '\w' ;;
		esac
	}

	# Exit code $1 of the last command, only if it was not 0
	_prompt_status() {
		[ "$1" = 0 ] || print -rn -- "$_prompt_bad$1$_prompt_ok"
	}

	case "$TERM" in
	xterm*|*256color*|screen*|tmux*)
		# Folder colour: hash of the first local IPv4 address, or of the
		# hostname if there is none (same list as fw-bashrc.sh)
		_ip=$(ifconfig -a | awk '$1 == "inet" && $2 !~ /^127\./ { print $2; exit }')
		_c=$(printf '%s' "${_ip:-$_host}" | cksum | awk '{
			n = split("20 21 24 25 26 27 28 29 54 55 56 57 61 62 63 89 90 91 92 93 94 97 98 125 126 127 128 129 130 131 161 162 163", c)
			print c[1 + ($1 % n)]
		}')

		# Arrow (U+E0B0), split so that ksh counts one column, not three:
		# first byte outside \[ \], the other two inside
		_a=$(printf '\356')
		_b=$(printf '\202\260')

		# Time | user@host (red) | folder (IP colour)
		PS1='\[\e[38;5;231;48;5;238m\] \A \[\e[38;5;238;48;5;160m\]'$_a'\['$_b
		PS1=$PS1'\e[38;5;231;48;5;160m\] \u@'${_host%%.*}' \[\e[38;5;160;48;5;'$_c'm\]'$_a'\['$_b
		PS1=$PS1'\e[38;5;231;48;5;'$_c'm\] $(_prompt_folder) \[\e[0;38;5;'$_c'm\]'$_a'\['$_b'\e[0m\] $(_prompt_status $?)\$ '
		_prompt_bad='\[\e[1;38;5;196m\]'      # exit code in red
		_prompt_ok='\[\e[0m\] '

		printf '\033]0;%s\007' "$_host"
		unset _ip _c _a _b
		;;
	*)
		# Physical console: plain text
		PS1='\u@'${_host%%.*}':$(_prompt_folder) $(_prompt_status $?)\$ '
		_prompt_bad='rc='
		_prompt_ok=' '
		;;
	esac
	unset _host
	;;
esac
