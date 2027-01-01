# ycode

An Xcode-style code editor for any language, written in [Blood](https://github.com/anomalyco/blood).
Tree-sitter does the colouring and symbols, language servers do errors, completion, definitions,
Quick Help, references and rename, and themes are Xcode's own `.xccolortheme` files.

![Go, with an error from gopls](docs/go.png)

| | |
|---|---|
| ![Python](docs/python.png) Python, completion from pyright, Default (Light) | ![Rust](docs/rust.png) Rust, a build in the console, Dracula |
| ![Swift](docs/swift.png) Swift, Default (Dark) | ![Blood](docs/blood.png) Blood, with the inspector |
| ![Java](docs/java.png) Java, Solarized Light | ![TypeScript](docs/typescript.png) TypeScript, Find, Midnight |
| ![Rename](docs/rename.png) A project-wide rename, with change bars, Dusk | ![References](docs/references.png) Find References, Default (Light) |
| ![Folding](docs/folding.png) Folded functions | ![Carets](docs/carets.png) Four carets, Midnight |
| ![Bazel](docs/bazel.png) Bazel, Open Quickly, Tokyo Night | ![Starlark](docs/starlark.png) Starlark, Nord |

![Resting on a name](docs/hover.png)

![Project search](docs/search.png)

Every image is a frame the app drew itself, with `--snapshot`.

## Install on a Mac

```bash
brew install --cask uhvesta/tap/ycode
```

For Apple silicon with macOS 26 or later. It also links two commands, `ycode` and `hold`. Every push
to `main` that passes its checks is released as `0.1.N` and updates the cask; a tag such as `v0.2.0` releases
that version instead. The tap takes the change from a deploy key in the secret `HOMEBREW_TAP_DEPLOY_KEY`.

## Build and run

You need Blood 0.0.30, a C compiler, `curl` and, for Blood's own grammar, `npx`.

```bash
scripts/grammars.sh
scripts/langserve.sh
scripts/there.sh   # only for projects on other machines
```

```bash
cd program && blood build -o ../build/ycode && cd ..
```

```bash
./build/ycode path/to/project
```

It finds `resources/` beside `build/`; elsewhere, set `YCODE_RESOURCES`.

**Linux.** The `ui` package holds inline assembly that `blood build` tells clang to refuse. Until
the next release, build with clang 19 and `export BLOOD_CC=$PWD/scripts/cc`, which drops that flag.

**macOS.** The app for Apple silicon is built and tested on Linux, then installed with Homebrew and
opened on a Mac, on every push. `scripts/package-mac.sh` builds it, on either system.

## From a shell

```bash
ycode src/main.go:12:4
```

A file goes to the window that has its project open, or starts one. A folder is a project. `--wait`
returns when the file's tab closes, so `EDITOR="ycode --wait"` works for commit messages.

## Several projects in one window

```bash
ycode attach ../tca-blood-v2 box:src/loom
```

adds projects to the window that you type it in, and they show above the files. A click puts one in front,
with its own tabs, terminals, git and language servers; the others go on behind it, and say what they are
busy with. ⌃⌘O lists them, and ⌃⌘↓ and ⌃⌘↑ go to the next and the one before. Worktrees of a repository
stand together under its name, by their branches, and projects of one name have the folder or machine that
tells them apart, such as `loom (work)` and `loom on box`.

`ycode ls` lists all windows and their projects. `ycode detach loom` takes one out, by its name or folder.
A project is open in one window at a time: `--move` brings it over from another, and `--to PROJECT` names the
window to add to. A window that is closed forgets which projects were attached.

## For agents

![An agent's breakpoints](docs/agent.png)

Agents and scripts can set breakpoints in an open window, see the ones you set, and show where a
program they debug stopped: `ycode break add FILE:LINE --by claude`, or JSON over a local socket. See
[docs/api.md](docs/api.md).

## Agents mode

"Agents Mode" in the quick actions (⇧⌘A), or `ycode agents` with no folder, turns the window into workspaces:
a card for each in the sidebar, and terminals that fill the rest. + makes a workspace in a folder of its
own, under `~/.local/state/ycode/scratch`; a new tab or pane is in its workspace's folder. A card shows what
was last said there, the branch, the folder, the ports that its programs listen on and a review that waits.

⌘N makes a new workspace. ⌃\ splits the terminal side by side and ⌃- one under the other. The same
"Agents Mode" action goes back to the code, with the same terminals.

A program in a terminal can show things beside it and call for you:

```bash
ycode pane open report.md       # beside the terminals; Markdown reads as its page
ycode pane review 3
ycode pane split --down "npm run dev"
ycode pane tab
ycode notify "Read it, then press enter"   # a ring round the pane until you are there
```

Work can be written down as a definition of done: a Markdown file in `done-when/` with a title and checks.
The ones that nobody is on are under To do; ▶ starts an agent on one. In a project it works in the project's
folder, and in `ycode agents` in one of its own. Mount more folders with "Mount folder" or
`ycode goal mount FILE FOLDER`; Claude Code and Codex are given them with `--add-dir`.

Agents use `ycode goal`, `ycode pane` and `ycode notify`, or the tools of `ycode mcp`. `ycode install-skills`
adds the `ycode-done` skill, and for Claude Code the MCP server and hooks that ring a pane when it waits for
you. A review that an agent opens with `ycode pr new` is tied to its definition.

## Terminals

⌃` opens one at the bottom, ⌃⇧` on the right, beside the code, ⌃⇧M moves it from one to the other, and ⌘T in a terminal another. The bottom panel has tabs for
Problems, Output, Terminal and Comments; ⌘J hides or shows it as it was. ⌘D in a terminal splits it to the
right and ⇧⌘D down, ⌃W and then h, j, k or l goes to the terminal or the code that way, and the list at the right has them all. They keep running when the window
closes and come back with it, splits and names too. If they are killed or the machine restarts, their text, folder and
command are read back from disk and the shell starts again. Each is a separate process of about
1.3 MB: see [`hold/`](hold/README.md), which works without the editor too.

Drag a terminal by its title, or from the list, to put it next to another, in its place, beside the code or
below it; what lights up is where it goes. In a shell ⌃W still deletes a word: it only means a direction when
h, j, k or l follows at once and something is that way. `["ctrl+w", "none"]` in `keymap.json` turns it off.

## Markdown

Markdown is coloured, and so is the code in its fences. ⇧⌘V, or the eye above the code, shows it as it
reads: tables, task lists, quotes, links and pictures from
files of the project. A double click goes to that place in the source. A picture on the web shows as a link
with its description, and italics as a medium weight.

![Markdown as it reads](docs/markdown.png)

## Comments

Select some text in Markdown, as it is written or as it reads, and press the Comment button that comes up
beside it, or ⌥⌘M. In a review it works the same on code: select some, and Comment comes up beside it. ⌥⌘M works in source code too, but nothing offers it there. What you selected stays marked. The comment stays under its lines as the text moves, and
is kept outside the project until you delete it. The Comments tab lists them all, and ⌥⇧⌘C copies them with their code, to paste to an LLM. An agent
can read them, and answer beside the code, with `ycode comments`.

![Comments in the code](docs/comments.png)

## Reviewing changes

⌥⇧⌘↩ compares the working tree with the last commit; `ycode review main` compares it with a branch, and `ycode review fix.patch` reads a patch. The changed files are a tree on the left, each with its changes under it. The right shows one file at a time, from its first line to its last, with what changed marked in it. The tree follows as you scroll, and ↑ and ↓ in the bar step through the file's changes; a click on one in the tree goes to it.

Text is selected as in the editor, in one column when the sides are next to each other. A press on the line numbers takes the whole line, and a drag along them several. `j` and `k` move by line, `n` and `p` by change, `]` and `[` by file. `c` comments on what is selected, or on the line, `v` ticks the file off, `s` puts the sides next to each other, `f` shows only the changes.

![A change under review](docs/review.png)

The code there can be asked about as in the editor. Rest the pointer on a name for Quick Help, right-click or ⌘-click it for a menu, ⌃⌘-click to jump. A definition that is part of the change opens in the review, and a peek at it is marked as new; ⌃⌘← goes back. Errors and warnings show on their lines. A removed line, or a branch that isn't checked out, isn't what the language server sees, so names there are looked up in the project's symbols instead.

![Peeking from a change at a method it adds](docs/review-peek.png)

### Pull requests that stay here

⌥⌘N opens a pull request on this machine, and so does an agent with `ycode pr new "Title"`. A title is all it takes. It compares two branches, a branch with the working tree, or holds a patch. It has a conversation, comments on lines with answers, Approve and Request Changes, and Merge. Nothing goes to a server: they are in a file under `~/.local/state/ycode/pulls`, one for all of a repository's worktrees.

```bash
ycode pr wait 1
```

returns once you have answered, with everything that is still open, so an agent can ask for a review and go on from it. `ycode pr help` has the rest.

![A pull request's conversation](docs/pull.png)

## On another machine

![Debugging on another machine](docs/remote.png)

```bash
ycode box:src/loom
```

`box` is any name `ssh` takes. The window is drawn here, and git, builds, language servers, debuggers
and terminals run there. That machine needs only a shell, `tar` and `base64`, plus the project's own
tools. A helper of about 2 MB goes to `~/.cache/ycode/bin` there, for Linux on x64 and arm64 and Macs with
Apple silicon; elsewhere, or if it can't run, gzip packs and ycode looks for changes now and then. The files are copied to `~/.cache/ycode/far` and followed both ways:

- What changes there shows here at once: 0.56 s on a 2 MB/s line with 80 ms there and back. And what you save is there after one round trip.
- More than 16 KB at once is packed with zstd, where that is quicker: on a 2 MB/s line, 672 Python files (13 MB)
  arrive in 2.2 s instead of 6.5 s, connecting included. If the line is so quick that packing would hold it up, files go as they are.
- The helper says when something changes; a look when nothing has brings back one word, not the whole list.
- Files travel on an SSH connection of their own, so that they don't hold up typing: on that line a key took
  81 ms during a copy, against 1.05 s on a shared one. A machine that asks for a password has just the one.
- A save made while the connection is down is kept, and sent when it is back.
- A file ignored by git, over 2 MB, or a link isn't copied.

In any terminal whose echo takes more than 12 ms, what you type shows at once, and gives way to what really
comes back. It starts after a line's first echo, so a password never shows, and a guess that proves wrong goes.

In a terminal on that machine, inside the editor, `ycode FILE:LINE` opens the file in your window.

**Its terminals stay, as in tmux.** They run there in `hold` sessions, which the helper brings along, so there
is nothing to install. When the connection drops, this machine sleeps or ycode quits, their programs go on; the
terminal connects again by itself, with its history. When that machine restarts, the text, folder and command
come back and the shell starts again, but what ran in it is over. Closing a terminal ends it there too, if the
machine can be reached. Without ycode, `~/.cache/ycode/bin/hold list` and `hold open NAME` there show them.
Where the helper can't run, a machine's own `hold` is used, and without one a lost connection ends the shell.
Some Linux systems end everything of yours once you log out: `loginctl enable-linger` there stops that.

## Shortcuts

Xcode's, all in `resources/keymap.json`. On Linux, Control stands for ⌘.

Rest the pointer on a button to see what it does and its keys. The parts of the path above the editor
are menus: a folder lists what is in it, and typing narrows the list.

| Keys | |
|---|---|
| ⇧⌘O | Open Quickly: files and symbols |
| ⌘T | New tab: a file in the code, a terminal in a terminal |
| ⌃⇥, ⌃⇧⇥ | Next tab, previous tab |
| ⌃W then h, j, k, l | Go left, down, up or right, between the code and the terminals. With ⇧ the terminal trades places |
| ⌃⇧H, ⌃⇧J, ⌃⇧K, ⌃⇧L | Move the edge of what has the keys. Or drag any edge; two clicks put it back |
| ⌃⌘], ⌃⌘[ | Next, previous project window |
| ⌃⌘O | Go to a project in this window |
| ⌃⌘↓, ⌃⌘↑ | Next, previous project in this window |
| ⇧⌘A | Quick Actions: every command by name |
| ⌘B, ⌘R, ⌘U, ⌘. | Build, run, test, stop |
| ⌃\` or ⌘\`, ⌥⌘\` | Terminals below the code, or beside it |
| ⌃⇧`, ⌃⇧M | Terminals on the right, move one there or back to the bottom |
| ⌘⇧T, ⌥⇧⌘T | Reopen a closed terminal or tab, open a terminal over SSH or resume one |
| ⌘J | Show or hide the bottom panel |
| ⌘D, ⇧⌘D in a terminal | Split it to the right, or down |
| ⇧⌘M, ⇧⌘U | Problems, output |
| ⌥⌘M, ⌥⇧⌘C, ⇧⌘V | Comment on what is selected, copy all comments, show Markdown as it reads |
| ⌘1 to ⌘9 | Navigators: project, source control, bookmarks, find, issues, tests, debug, breakpoints, reports |
| ⌘0, ⌥⌘0, ⇧⌘Y | Show or hide the navigator, inspector, debug area |
| ⌘F, ⌘G, ⇧⌘F | Find in the file, next match, find in the project |
| ⌘L, ⌃⌘J, ⌃⌘←, ⌃⌘→ | Go to line, definition, back, forward |
| Right-click, ⌘-click, ⌃⌘-click | A menu for a name (definition, callers, references…) or for what is selected (find in the project, cut, copy, toggle comment), or straight to its definition; where it is declared, its uses |
| Resting on a name | Its declaration, its documentation and where it is defined |
| ⌃⇧⌘J, ⌃6 | Peek at a definition in place, jump to a symbol in the file |
| In a peek | Right-click or ⌘-click a name, or click it and press ⌃⇧⌘J, to peek further; ⎋ goes back one, ⇧⎋ closes them all |
| ⌃⇧⌘H, ⌃⇧⌘G | Who calls this and what it calls, as a list or a graph |
| ⌥⇧⌘↩ | Review changes: the working tree, a commit or a patch |
| ⌥⌘N | New pull request, on this machine |
| ⌃⌘? or ⌥-click, ⇧⌃⌘F, ⌃⌘E | Quick Help, find references, rename |
| ⌥⌘←, ⌥⌘→, ⇧⌥⌘←, ⇧⌥⌘→ | Fold, unfold, fold all functions, unfold all |
| ⌃⇧↑, ⌃⇧↓, ⌥⌘E, ⌃⇧-click | More carets: above, below, next occurrence, anywhere |
| ⌘/, ⌘[, ⌘], ⌥⌘[, ⌥⌘] | Comment, shift left and right, move line up and down |
| ⌘\, ⌥⌘B | Toggle a breakpoint, a bookmark |
| ⌃⇧⌘L | Wrap long lines, or scroll sideways |
| ⌘, | Change theme |

## Make it yours

Nothing about a language is in the code.

- **Languages:** `code/languages.json` names each one's extensions, the programs in a script's
  `#!` line, grammar, query, server, and build, run and test commands. A new language is an entry
  there, a grammar library in `resources/grammars/` and a query in `syntax/queries/`, and then
  `scripts/bundle.sh`. Put entries in `~/.config/ycode/languages.json` to override a language's server or commands (for example,
  `[{"id": "go", "lsp": ["gopls"]}]`).
- **Colours:** a query's captures are Xcode's token classes, plus `@quiet` for what every file has to
  say, such as Go's `if err != nil`. `@module` and `@field` colour a
  name only where its file imports or declares it.
- **Build, run and test:** an `ycode.json` at the top of a project replaces the language's commands. Each is
  a shell command, and one that is left out stays as it was. With breakpoints set, ⌘R still starts the
  language's debugger.

  ```json
  {"build": "just build", "run": "cargo run --release", "test": "cargo nextest run"}
  ```
- **Themes:** put any `.xccolortheme` in `~/.config/ycode/themes`. On macOS the ones in Xcode's own
  folder are found too.
- **Keys:** `~/.config/ycode/keymap.json` adds to or replaces the bindings.

Colouring works for Go, Rust, Python, Java, Swift, TypeScript, TSX, Bazel, Starlark, Blood, C, JSON,
Bash, TOML 1.1, YAML, Helm, Terraform and HCL. [langserve](https://github.com/uhvesta/langserve) is
bundled by default for Go, Rust, Python, Java, Bazel, Starlark, JSON, Bash, TOML, YAML, Helm,
Terraform, HCL and Markdown, falling back to servers on `PATH` (gopls, rust-analyzer, pyright,
jdtls, starpls, bash-language-server, yaml-language-server, vscode-json-language-server,
terraform-ls, helm_ls, tombi) when it is absent, such as on another machine. Other languages use
servers on `PATH`: typescript-language-server, sourcekit-lsp, `blood lsp` and clangd. Without a
server, definitions are found by name in the project's own files. In a chart, what is in `templates/`
beside `Chart.yaml` is Helm: YAML's colours around the template language's own.

![A Helm template beside Terraform, shell, TOML and YAML files](docs/helm.png)

## Inside another app

![The editor in a Rust program](docs/embedded.png)

The editor is also a C library with a Rust crate around it: see [`embed/`](embed/README.md).

## How it fits together

- [`tca-blood-v2`](https://github.com/uhvesta/tca-blood-v2) is the state library, after The Composable
  Architecture: a zero-allocation `Store`, `Copy`-keyed debouncing and cancellation, virtual-time
  `TestStore`/`Probe`, and deterministic state-machine fuzzing (`explore`).
- [`ts-blood`](https://github.com/uhvesta/ts-blood) binds the tree-sitter runtime (MIT) and loads grammars at run time.
- `code/` is code as text and what is known of it: lines and places, words, colours, themes, languages and
  symbols. It has no window, no files and no C, so other apps use it too, as the package `ycode`.
- `syntax/` finds the colours and symbols of code by tree-sitter, for other apps too, as `ycode.syntax`.
- `app/` is the editor. `reduce.blood` holds all behaviour and does no I/O; it queues `Request`s that the
  driver in `main.blood` performs. Views only read `State`.

```bash
blood test app/ code/ syntax/
```

A snapshot runs steps, then writes one frame with no window:

```bash
./build/ycode --snapshot out.png --theme Dusk --do "open:src/cache.rs;at:52:9;build;wait-end" samples/ember
```

## How light it is

On a Linux machine with a software renderer: no measurable CPU at rest, and ready to open a window
2 ms after starting. Reading and preparing languages happens on other threads. `--bench FILE` measures yours.

A keystroke costs about 0.5 ms before drawing in a file of 100 lines, and 6 ms in one of 22,000. A file
that takes over 4 ms to parse is finished on a thread, and its colours follow. A terminal takes in about
85 MB of text a second.

Symbols are remembered in `~/.cache/ycode/symbols`, so opening a project again reads only the files that
changed, and loads only the grammars they need. That takes CPU time, all threads together, from 1.4 s to 0.2 s for
this repository, and from 3 s to 0.3 s for 672 Python files.

What reading a project needed goes back to the system 1.5 seconds later: 34 MB of 85 for this repository.
With 6,300 files and 300,000 symbols, all but 61 MB does, and a letter in Open Quickly takes 2 ms there.

On an Apple silicon Mac, GitHub's runner with macOS 26, a small project takes 35 MB (`footprint`), and 10 ms of CPU in
10 seconds at rest. A key is on its way to the screen in 11 ms, of which drawing is 9.
On a Retina screen of 1728×1117 with a project of 4,500 files it rests at 59 MB: 20 of that is the picture in the window,
20 its own data, and the rest the system's. While it draws it has one or two pictures more, 20 MB each,
which it lets go of a few seconds after things stop moving. A larger window has larger ones.

Memory on that Linux machine is 150 MB, of which at least 87 MB is the software renderer's: LLVM, Vulkan and shared
buffers. A terminal's session takes 1.3 MB, and lives on without the
window. Language servers are separate programs, with their own memory.

## Not there yet

- A tab that only shows a file in passing is dimmed, where Xcode's is italic: the window library has no
  italics. Resting on a name does nothing yet in the embedded editor.
- An input method shows in the text only; in Find and the other fields its text appears once done. On
  Linux input methods work under Wayland and not X11, where the window library has none.
- No debugger for TypeScript, Java or Bazel, and tests can't be debugged.
- On Linux the minimise button is grey, because the window library can't minimise.
