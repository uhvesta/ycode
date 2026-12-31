# The window's API

Other programs can set breakpoints in an open ycode window, hear when they change, show where a
program they debug has stopped, and read and write comments on the code. It is made for agents: an MCP server that debugs can let the person
see what it does, and use the breakpoints that the person sets.

What another tool set is purple and has its name beside it. The person can take it away like any
other, and Run stops at it too.

## From a shell

```bash
ycode break add src/cache.rs:24 src/lib.rs:3 --by claude
```

`ycode break` lists every breakpoint as JSON, `ycode break remove FILE:LINE` takes some away,
`ycode break clear --by claude` takes away what that name set, and `ycode break sync JSON` syncs
external debugger state (`breakpoints`, `stopped`, `continued`, or `terminated`). `ycode FILE:LINE`
opens a place. It exits with 1 when no window has the project open.

```bash
ycode comments
ycode comments add src/cache.rs:24 "This takes the lock twice" --by claude
ycode comments resolve src/cache.rs:24
```

`ycode comments` is how an agent reads what the person wrote on the code, and answers there.

## Over the socket

Each window listens on a Unix socket, `~/.local/state/ycode/PID.sock` (in `$XDG_STATE_HOME/ycode` if
that is set). Only the user who runs the window can open it. Connect to each `*.sock` there and say
`hello` with your project's folder; the window that has it answers with a result, others with an
error. A socket that refuses the connection was left by a window that was killed.

A window can have several projects. `hello` picks the one that you talk about from then on; without its
`root` that is the one in front.

Messages are JSON objects, one a line, both ways. A request has an `id`, a `method` and `params`;
its answer has the same `id` and either a `result` or an `error`, which is text. Lines count from 1.
A file is a full path or one relative to the project, and must be in the project.

The API is on the machine that shows the window. A project on another machine is a copy here, which is
the `root` that `hello` answers with, so say file names relative to it.

```json
{"id":1,"method":"hello","params":{"name":"claude","root":"/home/me/ember","keep":false}}
{"id":1,"result":{"name":"ycode","api":1,"root":"/home/me/ember"}}
{"id":2,"method":"add","params":{"breakpoints":[{"file":"src/cache.rs","line":24}]}}
{"id":2,"result":{"active":true,"breakpoints":[{"file":"/home/me/ember/src/cache.rs","line":24,"by":"claude"}]}}
```

| Method | Params | What it does |
|---|---|---|
| `hello` | `name`, `root`, `keep` | Says who you are. With `keep` false, your breakpoints go when you disconnect |
| `breakpoints` | | Answers with every breakpoint. `by` is null for one that the person set |
| `add` | `breakpoints`, or `file` and `line` | Sets them. One that is there already stays whose it is |
| `remove` | the same | Takes them away, whoever set them |
| `clear` | | Takes away all that your name set |
| `watch` | | From now on you hear of every change, the person's and your own |
| `stopped` | `file`, `line`, `reason`, `show` | Marks where your program stopped. With `show` true the window goes there |
| `running` | | Your program went on, or ended |
| `sync` | `event` (`breakpoints`, `stopped`, `continued`, `terminated`) and event fields | Syncs external debugger state (breakpoints, stack frames, variables, execution state) |
| `open` | `file`, `line` | Opens a file |
| `selection` | | Answers with the current editor selection snapshot |
| `comments` | | Answers with every comment: `file`, `line` (its last), `count` of lines, `text`, and `by`, null for the person. `quote` is the text it is about, if some was selected, and `col` where that began |
| `comment` | `file`, `line`, `count`, `text` | Comments on lines, as your name |
| `resolve` | `file`, `line` | Takes away the comments on that line, whoever wrote them |

`add`, `remove`, `clear` and `watch` answer with every breakpoint, as `breakpoints` does. `active` is
false while the person has breakpoints switched off.

`comment` and `resolve` answer with every comment, as `comments` does. `watch` doesn't tell of them.

After `watch`, the window sends this whenever the breakpoints differ from what it last told you. It
has no `id`, and it moves with the text: a line added above a breakpoint changes its number.

```json
{"method":"breakpoints","params":{"active":true,"breakpoints":[]}}
```

What `stopped` marked goes when you disconnect. A caller that doesn't read its answers is
disconnected.

## In an MCP server that debugs

Connect when a session starts, and go on without the window if there is none. Then:

- **Breakpoints set or removed by the agent:** `add` or `remove`, with the lines that the debugger
  settled on.
- **The program stops:** `stopped`, with the innermost frame that is in the project.
- **It goes on or ends:** `running`.
- **A `breakpoints` message comes:** set or remove in the debugger what the person changed.

Conditions, hit counts, log points and watchpoints aren't shown, and Run in ycode stops at such a
breakpoint every time.

## Pull requests

These need no window and no socket. `ycode pr` reads and writes the repository's file of them, and a
window that is open shows the change within a second. An agent that wants its work reviewed:

```bash
ycode pr new "Drain the queue on shutdown" --body "Why, in Markdown" --by claude
ycode pr wait 1
ycode pr reply 1 4 "Renamed it" --by claude
ycode pr resolve 1 4
```

- `new` compares the branch that is checked out with `main`, or the working tree if the branch has no
  commits of its own. `--base`, `--head`, `--working` and `--patch FILE` say otherwise.
- `wait` returns when the person comments on the whole, approves, asks for changes, merges or closes.
  It writes what `show` does: each open comment with its number, file, line and code. It ends with 3
  if `--timeout` passes first.
- `--json` makes `pr`, `new` and `show` answer in JSON. `by` is null for the person.
- Only the person can merge, in the window.
