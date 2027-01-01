# simple_profiles

**A good-looking shell prompt in one file you can read in five minutes.**

Shell frameworks such as Oh My Bash are convenient, but they bring a lot of code
that most people never read, and it runs every time a shell opens, even as root.
They can also update themselves, so what you trusted yesterday may not be what runs
today.

This project keeps the part worth having, a clear and colourful prompt with the Git
branch, and leaves out the rest.

- **Small enough to trust.** One commented file per system, about 200 lines at most.
- **Static by design.** No installer, no plugins, no updates, no network access.
  Nothing changes unless you change it.
- **Yours to edit.** Plain shell, with no framework or settings to learn.
- **Careful with what it shows.** The prompt runs no external commands, never calls
  `git`, and filters hostile folder, branch and host names.

    time > user@host > folder [git icon + branch] > [exit code] $

| File in `profiles/` | For | Save as |
|---|---|---|
| `alpine-profile.sh` | Alpine, bash or busybox ash, users and root | `~/.profile` |
| `linux-bashrc.sh` | Debian, Gentoo and other Linux, bash, users and root | `~/.bashrc` |
| `freebsd-bashrc.sh` | FreeBSD, bash, users and root | `~/.bashrc` |
| `freebsd-desktop-bashrc.sh` | FreeBSD desktop, bash: the same plus ibus input, Chrome without GPU and a longer history | `~/.bashrc` |
| `fw-bashrc.sh` | OpenBSD firewalls, bash users, no branch display | `~/.bashrc` |
| `fw-root-profile.sh` | OpenBSD firewalls, root, ksh, no branch display | `/root/.profile` |

**No file ever runs `git`**: the branch name is read as plain text.

- The colours come from the hostname and the first IPv4 address, so each machine
  looks different without any settings. Only root gets the dark red.
- The exit code of the last command is shown in red, only if it is not 0. On a
  physical console it reads `rc=1`.
- In bash, arrow up/down only go through the history lines that start with what you
  typed: type `ssh`, then up. On an empty line they go through everything.
- Physical consoles get a plain prompt. The arrows need a Powerline or Nerd font.

## Footprint, compared with Oh My Bash

**This is not a full replacement for Oh My Bash, and never will be.** It is the
minimal expression of the functions that are most useful to me: the prompt, the Git
branch, the history search and a few completion settings. Oh My Bash has dozens of
themes, plugins, aliases and completions. If you use those, it is the better choice.

| | Oh My Bash | `alpine-profile.sh` |
|---|---|---|
| On disk | 401 files, 5.6 MB | 1 file, 7 KB |
| All shell code | 31,767 lines | 199 lines |
| Loaded at each start | about 5,500 lines, 187 KB | 199 lines, 7 KB |

Counted on 2027-01-01 with Oh My Bash `94c2977`, without its Git history. Lines
include comments and blank lines. "Loaded at each start" is an estimate for its
default setup, made by reading the files, not by running them: main loader, library,
theme, plugins, aliases and completions, without the Git completion. Start times
were not compared.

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

## Make it yours

There is no configuration file, because the profile is the configuration:

| To change | Look for |
|---|---|
| Aliases | add them below the `Interactive shells only` block (root on OpenBSD: at the end) |
| Exports that scripts need too | add them above that block |
| Prompt | `_prompt_head` and `_prompt_end`, or `PS1` in the firewall files |
| Exit code | `_prompt_bad` (its colour or label) |
| Colours | the list of numbers in `split("20 21 24 ...")` |
| Editor | the `nano` lines near the top |

Then try the result in a temporary shell before you log out:

    bash --noprofile --rcfile ~/.bashrc

The price of a static file is that fixes do not arrive by themselves. Check back
here from time to time.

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

The exit code in the prompt and the history search with the arrows are newer: they
pass the tests, but so far they are in use on Alpine only.

An AI reviewer checked an earlier version of the Alpine file. Its findings are
fixed, but there has been no security review by a person. Reports are welcome.

Checksums: `sha256sum -c SHA256SUMS`

## Licence

ISC, see `LICENSE`.
