# The editor inside another app

`libycode` is the same editor without a window. The host sends it input, calls `ycode_tick` about 30 times a second and shows the pixels when there is a new frame. It has the navigator, tabs, jump bar, minimap and console, and leaves out the toolbar and window buttons.

```bash
scripts/grammars.sh
```

```bash
mkdir -p build && cd embed && blood build ycode.c --emit cdylib --rt-prefix ycode --emit-header ycode.h -o ../build/libycode.so
```

On macOS, name the output `libycode.dylib`. On Linux, set `BLOOD_CC` as the main README says.

## From Rust

`rust/` is a crate with no dependencies that wraps the C functions:

```rust
let mut editor = ycode_embed::Editor::open(project, resources, "Default (Dark)", 900.0, 600.0)?;
editor.show("src/main.rs", 10, 1);

// On each turn of the host's loop:
if editor.tick() {
    let frame = editor.frame().unwrap(); // BGRA, two pixels a point
    // Upload frame.bgra as a texture: in GPUI, a RenderImage.
}
while let Some(event) = editor.event() { /* JSON, below */ }
```

`YCODE_LIB_DIR` says where the library is when it isn't in this repository's `build/`. `cargo test` in `rust/` drives the real library.

## Input

- **Pointer:** `ycode_mouse` and `ycode_wheel`, in points from the editor's top left corner. The host counts the clicks.
- **Keys:** `ycode_key` with the name that `keymap.json` uses, such as `cmd+shift+o`. It returns 0 if no command has the key; send what it types with `ycode_text`.
- **Commands:** `ycode_command` runs any command by name, for the host's own menus. `toggle_navigator` leaves only the editor.

## Events

| Event | Fields | |
|---|---|---|
| `active` | `path`, `dirty`, `line`, `column` | The open file, its state or the caret changed |
| `saved` | `path` | A file was written |
| `copy` | `text` | Put this on the clipboard |
| `paste` | | Answer with `ycode_paste` |
| `ask` | `path`, `line`, `end_line`, `text` | Ask About Selection (⌃⌘A): hand this code to the app's own LLM session |
| `review` | `text` | Copy Review Comments: the comments on a review, as text for that session |

## With an agent

The editor watches the disk, so a host needs to do nothing when an agent edits the project. Open files reload with their caret kept, and the agent's lines get change bars. A file with unsaved edits isn't touched, and the status bar says it changed.

## Rules

- A handle belongs to the thread that opened it. From another thread, or once closed, its calls return 0.
- If a call fails inside, it returns 0 and `ycode_last_trap_msg()` says why. That editor is lost, and the others go on.
- `ycode_resize` makes a new surface, so call it when a drag ends rather than on each step.
