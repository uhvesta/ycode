# hold

Terminal sessions that outlive the window they were opened in. Each session is one small
background process that owns the program's terminal and remembers its screen. There is no server
in common: when one session dies, the others don't notice.

```bash
hold new                 # a shell here, in a new session
hold new -n build -- make -j8
hold list
hold open build          # from any terminal, any number at once
hold end build           # stops the program; what was on its screen stays
hold forget build        # deletes that too
```

Ctrl-\ leaves a session without ending it.

## What survives

| What happens | The program | The screen, history, folder |
|---|---|---|
| The window or the SSH connection closes | keeps running | kept |
| The session's process is stopped, or the machine shuts down | ends | written out first |
| It is killed outright, or the power goes | ends | as of at most 2 seconds before |
| The program exits by itself | is done | forgotten |

`hold open` of a saved session starts its shell or command again, in the folder it had last, under
its old text. Programs themselves can't be written to disk, so what was running is not.

## Where things are

In `$HOLD_DIR`, or `$XDG_STATE_HOME/hold`, or `~/.local/state/hold`, open to you alone:
`NAME.sock` while a session runs, `NAME.json` about it and `NAME.screen` with its last 5,000 lines.
**Whatever a terminal showed is in that file**, in the clear, until the session is forgotten.

## As a library

Everything the command does is there for Blood programs: `hold.begin` starts a session,
`hold.Client.attach` watches one without ever waiting, `hold.sessions` lists them. `ycode` shows its
terminals this way. It depends on Blood's own `pty` and `vt` packages and nothing else.
