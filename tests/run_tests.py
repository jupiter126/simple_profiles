#!/usr/bin/env python3
"""Tests for the six shell profiles. Needs python3, bash, dash or sh, git.
Run: python3 tests/run_tests.py    (works in a temp folder, changes nothing else)
Faster: start one run per group at the same time, with the group as argument:
"fw-bashrc", "fw-root (ksh)", "alpine (bash)", "alpine (ash)", "linux-bashrc", "freebsd-bashrc",
"freebsd-desktop-bashrc". Together they cover all.

Real bash sessions run in a pseudo-terminal, and real busybox ash sessions on
Alpine. OpenBSD ksh is tested with its portable version "oksh", if that is in PATH.
"""
import os, pty, re, select, shutil, signal, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROF = {n: os.path.join(ROOT, "profiles", n)
        for n in ("fw-bashrc.sh", "fw-root-profile.sh",
                  "alpine-profile.sh", "freebsd-bashrc.sh", "freebsd-desktop-bashrc.sh", "linux-bashrc.sh")}
FW, FWROOT, ALPINE, FREEBSD, DESKTOP, LINUX = PROF.values()
TMP = os.path.realpath(tempfile.mkdtemp(prefix="profiles-"))
BASH = shutil.which("bash")
# ash only on Alpine: other builds of busybox may lack prompt features
ASH = os.path.exists("/etc/alpine-release") and shutil.which("busybox")
KSH = shutil.which("oksh")
UNSHARE = subprocess.run(["unshare", "-r", "-u", "true"], capture_output=True).returncode == 0
ENV = {"HOME": TMP, "PATH": "/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
       "TERM": "xterm-256color", "LANG": "C.UTF-8", "HISTFILE": "/dev/null",
       "GIT_CONFIG_GLOBAL": "/dev/null"}
fails = 0


def check(name, ok, detail=""):
    global fails
    fails += not ok
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else f"  {detail!r}"))


def session(profile, cmds, wait=0.3, sh=None, host=None, **env):
    """Run commands in an interactive bash (or sh=...) using this profile, return output."""
    pid, fd = pty.fork()
    if pid == 0:
        os.chdir(TMP)
        cmd = sh or [BASH, "--noprofile", "--rcfile", profile, "-i"]
        if host:        # a hostile hostname, in a namespace of its own
            cmd = ["unshare", "-r", "-u", "sh", "-c", 'hostname "$0"; exec "$@"', host, *cmd]
        os.execvpe(cmd[0], cmd, {**ENV, "ENV": profile if sh else "", **env})
    out = b""
    for c in [None] + cmds:
        if c is not None:
            os.write(fd, c.encode() + b"\n")
        end = time.time() + wait
        while time.time() < end:
            if select.select([fd], [], [], 0.05)[0]:
                try:
                    out += os.read(fd, 65536)
                except OSError:
                    break
    os.close(fd)
    try:
        os.kill(pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    os.waitpid(pid, 0)
    return out


def prompt(out):
    """Last line of the output as a person would see it."""
    t = re.sub(r"\x1b\][^\x07]*\x07|\x1b\[[0-9;?]*[a-zA-Z]", "", out.decode("utf8", "replace"))
    return t.replace("\ue0b0", ">").strip().split("\n")[-1].split("\r")[-1]


def mkhead(name, head):
    os.makedirs(f"{TMP}/{name}/.git")
    with open(f"{TMP}/{name}/.git/HEAD", "wb") as f:
        f.write(head)


# Every profile and shell that gets the behaviour tests: name, file, options
RUNS = [("fw-bashrc", FW, {}), ("alpine (bash)", ALPINE, {}),
        ("freebsd-bashrc", FREEBSD, {}), ("linux-bashrc", LINUX, {}), ("freebsd-desktop-bashrc", DESKTOP, {})]
if ASH:
    RUNS.append(("alpine (ash)", ALPINE, {"sh": [ASH, "ash", "-i"]}))
if KSH:
    RUNS.append(("fw-root (ksh)", FWROOT, {"sh": [KSH, "-i"]}))
else:
    print("skip  fw-root-profile.sh in ksh: oksh is not in PATH")
if sys.argv[1:]:
    RUNS = [r for r in RUNS if r[0] == sys.argv[1]] or sys.exit("unknown group")
GIT_RUNS = [r for r in RUNS if r[1] not in (FW, FWROOT)]      # no Git on firewalls

try:
    # 1. Syntax, with every shell present here
    for shell in ("bash", "dash", "sh", "zsh", "ksh", "busybox"):
        if not shutil.which(shell):
            continue
        for n, p in PROF.items():
            if n in ("fw-bashrc.sh", "freebsd-bashrc.sh", "freebsd-desktop-bashrc.sh", "linux-bashrc.sh") and shell != "bash":
                continue    # bash only
            cmd = [shell, "sh", "-n", p] if shell == "busybox" else [shell, "-n", p]
            check(f"syntax {shell}: {n}", subprocess.run(cmd).returncode == 0)

    # 2. Hostile folder names
    for d in ("$(touch PWNED)", "`touch PWNED`", "x\x1b]0;HACK\x07\x1b[31m", "y\udc9b31mZ",
              "z\udcff\x1b[31m"):
        os.makedirs(f"{TMP}/{d}")
        for n, p, k in RUNS:
            o = session(p, ['cd "$T"', "true"], T=f"{TMP}/{d}", **k)
            check(f"{n}: folder {d!r} is inert", b"\x1b]0;HACK" not in o
                  and b"\x1b[31m" not in o and b"\x9b31m" not in o, o[-200:])

    # The path that is checked must be the path that is shown: reach a hostile
    # folder through a harmless link, or rename it while the shell is inside
    bad = "x\x1b[31mX"
    os.makedirs(f"{TMP}/real/{bad}"); os.symlink(f"real/{bad}", f"{TMP}/link")
    for n, p, k in RUNS:
        for what, cmds in (("link", ["cd link", "true"]), ("link, cd -P", ["cd -P link", "true"]),
                           ("rename", ["cd ren", 'mv "$A" "$B"', "true"])):
            os.makedirs(f"{TMP}/ren", exist_ok=True)
            new = f"{TMP}/{bad}"
            o = session(p, cmds, A=f"{TMP}/ren", B=new, **k)
            if what == "rename":
                check(f"{n}: the rename happened", os.path.isdir(new))
                shutil.rmtree(new, ignore_errors=True)
            check(f"{n}: hostile folder by {what} is inert", b"\x1b[31m" not in o, o[-200:])

    # ... and a hostile hostname
    for n, p, k in RUNS:
        for t in ("xterm-256color", "vt220"):
            if UNSHARE:
                o = session(p, ["true"], host="h\x1b]0;HACK\x07\x1b[31mX", TERM=t, **k)
                check(f"{n}: hostile hostname is inert, TERM={t}", b"@h0HACK31mX" in o
                      and b"\x1b]0;HACK" not in o and b"\x1b[31m" not in o, o[-200:])

    o = session(FW, ['cd "$T"', "cd /"], T=f"{TMP}/y\udc9b31mZ")
    check("fw-bashrc: folder name comes back after an unsafe one", prompt(o).endswith("> / > $"), prompt(o))

    # 3. Consoles get a plain prompt; the emacs/dumb case too
    for t in ("linux", "vt220", "dumb"):
        for n, p, k in RUNS:
            check(f"{n}: TERM={t} has no colours", b"38;5" not in session(p, [], TERM=t, **k))

    # 4. Git branch display, without running git
    git = lambda *a, cwd=TMP: subprocess.run(["git", *a], cwd=cwd, check=True, env=ENV,
                                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    git("init", "repo"); r = f"{TMP}/repo"
    git("checkout", "-b", "main2", cwd=r)
    git("-c", "user.email=a@b", "-c", "user.name=a", "commit", "--allow-empty", "-m", "x", cwd=r)
    git("worktree", "add", "-b", "feat/wt", f"{TMP}/wt", cwd=r)
    git("config", "core.fsmonitor", f"touch {TMP}/PWNED", cwd=r)
    os.makedirs(f"{r}/sub")
    mkhead("esc", b"ref: refs/heads/a\x1b]0;HACK\x07\n")
    mkhead("cmd", b"ref: refs/heads/$(touch${IFS}PWNED)\n")
    mkhead("long", b"ref: refs/heads/" + b"a" * 2000000)
    os.makedirs(f"{TMP}/fifo/.git"); os.mkfifo(f"{TMP}/fifo/.git/HEAD")
    for d, want in (("repo", "main2"), ("repo/sub", "main2"), ("wt", "feat/wt"),
                    ("esc", "[unsafe name]"), ("cmd", "[unsafe name]"),
                    ("long", "[long name]"), ("fifo", "?")):
        for n, p, k in GIT_RUNS:
            o = session(p, [f"cd {d}"], **k)
            check(f"{n}: git: {d} shows {want}", f"\ue0a0 {want} >" in prompt(o), prompt(o))
    for n, p, k in GIT_RUNS:
        o = session(p, ["cd repo", "cd /"], **k)
        check(f"{n}: git: icon goes away outside a repo", "\ue0a0" not in prompt(o), prompt(o))

    # 5. Works alongside other settings
    for n, p, k in RUNS:
        o = session(p, ["false", "echo rc=$?"], **k)
        check(f"{n}: exit status is kept", b"rc=1" in o)
        o = session(p, ['PS1="(venv) $PS1"', "cd repo"], **k)
        check(f"{n}: (venv) prefix is kept", prompt(o).startswith("(venv)"), prompt(o))
        if not k:       # ash has no PROMPT_COMMAND
            o = session(p, ["false"], PROMPT_COMMAND="echo HOOK$?")
            check(f"{n}: existing PROMPT_COMMAND is kept", b"HOOK1" in o)

    # The exit code of the last command is shown, only if it is not 0
    for n, p, k in RUNS:
        bad = "sh -c 'exit 42'"
        for what, cmds, want, term in (
                ("is shown", [bad], "> 42 $", "xterm-256color"),
                ("is replaced by the next one", [bad, "false"], "> 1 $", "xterm-256color"),
                ("goes away after a success", [bad, "true"], "> $", "xterm-256color"),
                ("does not stick to a saved PS1", [bad, "S=$PS1", bad, "PS1=$S", "true"], "> $", "xterm-256color"),
                ("is shown on a console", [bad], " rc=42 $", "vt220"),
                ("goes away on a console", [bad, "true"], "~ $", "vt220")):
            o = prompt(session(p, cmds, TERM=term, **k))
            check(f"{n}: exit code {what}", o.endswith(want)
                  and ("42" in want or "42" not in o), o)

    if any(r[1] == LINUX for r in RUNS):    # some distros make it a list
        o = session(LINUX, ["PROMPT_COMMAND=('echo ONE$?' 'echo TWO')", f". {LINUX}", "false"])
        check("linux-bashrc: PROMPT_COMMAND as a list is kept", b"ONE1" in o and b"TWO" in o, o[-200:])

    # 6. History is not trimmed to 500 lines
    for n, p, k in RUNS:
        if k:
            continue    # bash only
        h = f"{TMP}/hist"
        with open(h, "w") as f:
            f.writelines(f"cmd{i}\n" for i in range(3000))
        session(p, ["echo hi", "exit"], HISTFILE=h)
        check(f"{n}: 3000-line history survives", sum(1 for _ in open(h)) >= 3000)

    # Arrow up/down only go through the lines that start with what was typed
    for n, p, k in RUNS:
        if k:
            continue    # bash only
        first = ["echo X$((40+1))", "echo X$((40+2))", "echo other"]
        for what, keys, want in (("up", "echo X\x1b[A", b"X42"), ("up, up", "echo X\x1b[A\x1b[A", b"X41"),
                                 ("up, up, down", "echo X\x1b[A\x1b[A\x1b[B", b"X42"),
                                 ("up, other code", "echo X\x1bOA", b"X42"),
                                 ("up, up, down, other code", "echo X\x1bOA\x1bOA\x1bOB", b"X42"),
                                 ("up on an empty line", "\x1b[A", b"other")):
            o = session(p, first + [keys])      # printed once before, once by the recalled line
            check(f"{n}: history by prefix: {what}", len(re.findall(rb"[\r\n]" + want + rb"\r\n", o)) == 2, o[-300:])

    # 7. OpenBSD ksh: inside $( ) a case pattern needs "(x)", never bare "x)"
    for p in (FWROOT,):
        src = open(p, encoding="utf8").read()
        bad = [m for m in re.findall(r"\$\(\n.*?\n +\)", src, re.S)
               if re.search(r"^\s+[A-Za-z|]+\)\s*$", m, re.M)]
        check(f"ksh-safe case patterns: {os.path.basename(p)}", not bad)

    # Alpine: ~/.local/bin is added once, at the end of PATH
    os.makedirs(f"{TMP}/.local/bin")
    for n, p, k in RUNS:
        if p == ALPINE:
            o = session(p, [f". {p}", 'echo "P=$PATH="'], **k)
            want = f"P={ENV['PATH']}:{TMP}/.local/bin=".encode()
            check(f"{n}: ~/.local/bin is last in PATH, once", want in o, o[-300:])

    # Small profiles: an odd PWD must not hang, a linked .git is not followed
    os.makedirs(f"{TMP}/linked"); os.symlink(f"{TMP}/repo/.git", f"{TMP}/linked/.git")
    for n, p, k in RUNS:
        if p in (ALPINE, FREEBSD, DESKTOP, LINUX):
            o = session(p, ["PWD=foo", "echo ALIVE$((1+1))"], **k)
            check(f"{n}: PWD without a slash does not hang", b"ALIVE2" in o)
            o = session(p, ["cd linked"], **k)
            check(f"{n}: linked .git is ignored", "\ue0a0" not in prompt(o), prompt(o))

    # 8. The same colour list everywhere
    lists = {re.search(r'split\("([0-9 ]+)"', open(p, encoding="utf8").read())[1]
             for p in PROF.values()}
    check("colour list is the same in all profiles", len(lists) == 1)

    check("no planted command ever ran",
          not any("PWNED" in f for _, _, fs in os.walk(TMP) for f in fs))
finally:
    shutil.rmtree(TMP, ignore_errors=True)

print("\nALL PASSED" if not fails else f"\n{fails} FAILED")
sys.exit(bool(fails))
