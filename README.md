# Small, safe shell profiles

Five short profiles for Linux, FreeBSD and OpenBSD with a "powerline" prompt.
A replacement for Oh My Bash and similar frameworks: no downloads, no plugins, no
updates, and no external command run by the prompt. Short enough to read before
you use them, and you should.

    time > user@host > folder [git icon + branch] > $

| File in `profiles/` | For | Save as |
|---|---|---|
| `alpine-profile.sh` | Alpine, bash or busybox ash, users and root | `~/.profile` |
| `linux-bashrc.sh` | Debian, Gentoo and other Linux, bash, users and root | `~/.bashrc` |
| `freebsd-bashrc.sh` | FreeBSD, bash, users and root | `~/.bashrc` |
| `fw-bashrc.sh` | OpenBSD firewalls, bash users, no Git code | `~/.bashrc` |
| `fw-root-profile.sh` | OpenBSD firewalls, root, ksh, no Git code | `/root/.profile` |

- The colours come from the hostname and the first IPv4 address, so each machine
  looks different without any settings. Only root gets the dark red.
- Physical consoles get a plain prompt. The arrows need a Powerline or Nerd font.

## Installing

Keep a second session open. Move your own aliases and exports from your old file
into the new one first. Example for `~/.bashrc`, with the new file saved as
`~/.bashrc.new`:

    command cp -p ~/.bashrc ~/.bashrc.bak              # back up
    bash --noprofile --rcfile ~/.bashrc.new            # try, then "exit"
    command mv -f ~/.bashrc.new ~/.bashrc              # put in place

- bash reads `.bashrc` at login only if `.bash_profile` or `.profile` loads it:
  `[ -f ~/.bashrc ] && . ~/.bashrc`
- The file replaces the one from your distro. It does not load `bash-completion`:
  its Git completion runs `git`, also inside repositories you do not trust.
- On Alpine, end `~/.bashrc` with `[ -f ~/.profile ] && . ~/.profile` instead. The
  two files must never load each other. Do not replace `/bin/sh`.
- OpenBSD root: first `ksh -n FILE && echo OK`, then try it with `ENV=FILE ksh`.
- Root gets its own copy, owned by root, mode 600. Use `su -`, not plain `su`.
- Coming from Oh My Bash: `cp` and `mv` no longer ask before overwriting. Delete
  `~/.oh-my-bash` by its exact name once a new login works.

## Security

- **Git is never executed**, because a repository's own config can run commands.
  The branch is read as text from `.git/HEAD`, size-capped, and checked against a
  list of safe characters. A `.git` that is a link or not yours is ignored.
- **Names cannot run commands or send escape codes**: folders, branches and the
  hostname are all filtered. Unsafe folder and branch names show as `[unsafe name]`.
- **PATH**: root has a fixed one in every file except `fw-bashrc.sh`, which leaves
  `PATH` alone. Where `~/.local/bin` is added for users, it comes last.

Known limits:

- Folder names can hold invisible or right-to-left characters, so a name may look
  different from what it is.
- `fw-root-profile.sh` also shows `[unsafe name]` for accented letters.
- There is no marker for uncommitted changes, since that needs `git status`.

If you clone repositories you do not fully trust, also set this (Git 2.38 or newer):

    git config --system safe.bareRepository explicit

## Tests

    python3 tests/run_tests.py

This runs real sessions with hostile folder, branch and host names: bash
everywhere, ash on Alpine, and ksh if `oksh` (portable OpenBSD ksh) is in `PATH`.
The tests run on Linux. `linux-bashrc.sh` was also tried by hand on Debian and
Gentoo, as a normal user and as root. On FreeBSD and OpenBSD the files run on
real machines, but the test suite has not been run there.

An AI reviewer checked an earlier version of the Alpine file. Its findings are
fixed, but there has been no security review by a person. Reports are welcome.

Checksums: `sha256sum -c SHA256SUMS`

## Licence

ISC, see `LICENSE`.
