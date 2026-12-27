//! The ycode editor inside another app.
//!
//! The host owns the window. It passes input to an [`Editor`], calls [`Editor::tick`] about 30
//! times a second, and shows the [`Frame`] whenever there is a new one.
//!
//! ```no_run
//! let mut editor = ycode_embed::Editor::open("/path/to/project", "", "Default (Dark)", 900.0, 600.0)?;
//! editor.show("src/main.rs", 10, 1);
//! if editor.tick() {
//!     let frame = editor.frame().expect("there is a frame");
//!     println!("{} x {} pixels", frame.width, frame.height);
//! }
//! # Ok::<(), String>(())
//! ```

use std::marker::PhantomData;

mod sys {
    unsafe extern "C" {
        pub safe fn ycode_abi() -> u32;
        pub fn ycode_open(
            project: *const u8, project_len: usize, resources: *const u8, resources_len: usize,
            theme: *const u8, theme_len: usize, width: f32, height: f32, why: *mut u8, why_len: usize,
        ) -> u64;
        pub safe fn ycode_close(h: u64);
        pub safe fn ycode_resize(h: u64, width: f32, height: f32) -> u32;
        pub safe fn ycode_mouse(h: u64, kind: u32, x: f32, y: f32, clicks: u32, mods: u32) -> u32;
        pub safe fn ycode_wheel(h: u64, x: f32, y: f32, dx: f32, dy: f32) -> u32;
        pub fn ycode_key(h: u64, chord: *const u8, len: usize) -> u32;
        pub fn ycode_text(h: u64, typed: *const u8, len: usize) -> u32;
        pub fn ycode_paste(h: u64, clip: *const u8, len: usize) -> u32;
        pub fn ycode_command(h: u64, name: *const u8, len: usize) -> u32;
        pub fn ycode_theme(h: u64, name: *const u8, len: usize) -> u32;
        pub fn ycode_show(h: u64, path: *const u8, len: usize, line: u64, column: u64) -> u32;
        pub fn ycode_text_of(h: u64, path: *const u8, len: usize, out: *mut u8, out_len: usize) -> u64;
        pub safe fn ycode_tick(h: u64) -> u32;
        pub safe fn ycode_size(h: u64) -> u64;
        pub fn ycode_pixels(h: u64, out: *mut u8, out_len: usize) -> u64;
        pub fn ycode_event(h: u64, out: *mut u8, out_len: usize) -> u64;
    }
}

/// What the pointer did.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mouse {
    Moved,
    /// Two clicks select a word, three a line.
    Pressed { clicks: u32 },
    Released,
    /// The right button, which opens the menu for what is there.
    RightClicked,
}

/// The keys held during a click.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Mods {
    /// Command, or Control on Linux.
    pub cmd: bool,
    pub shift: bool,
    /// Option, or Alt.
    pub opt: bool,
    pub ctrl: bool,
}

impl Mods {
    fn bits(self) -> u32 {
        u32::from(self.cmd) | u32::from(self.shift) << 1 | u32::from(self.opt) << 2 | u32::from(self.ctrl) << 3
    }
}

/// One picture of the editor: rows of BGRA pixels, 4 bytes each, with no padding.
pub struct Frame<'a> {
    pub width: u32,
    pub height: u32,
    pub bgra: &'a [u8],
}

/// An open editor. It stays on the thread that opened it, so it is neither `Send` nor `Sync`.
pub struct Editor {
    handle: u64,
    pixels: Vec<u8>,
    thread: PhantomData<*const ()>,
}

impl Editor {
    /// Opens `project`. `resources` is where ycode's `resources/` is; empty looks in
    /// `$YCODE_RESOURCES`, `./resources` and `~/.local/share/ycode/resources`.
    pub fn open(project: &str, resources: &str, theme: &str, width: f32, height: f32) -> Result<Self, String> {
        if sys::ycode_abi() != 1 {
            return Err(format!("libycode has interface {}, and this crate knows 1", sys::ycode_abi()));
        }
        let mut why = [0u8; 512];
        // SAFETY: every pointer comes with its length, and the call keeps none of them.
        let handle = unsafe {
            sys::ycode_open(
                project.as_ptr(), project.len(), resources.as_ptr(), resources.len(),
                theme.as_ptr(), theme.len(), width, height, why.as_mut_ptr(), why.len(),
            )
        };
        if handle == 0 {
            let end = why.iter().position(|&b| b == 0).unwrap_or(why.len());
            return Err(String::from_utf8_lossy(&why[..end]).into_owned());
        }
        Ok(Self { handle, pixels: Vec::new(), thread: PhantomData })
    }

    pub fn resize(&mut self, width: f32, height: f32) {
        sys::ycode_resize(self.handle, width, height);
    }

    /// `x` and `y` are points from the editor's top left corner.
    pub fn mouse(&mut self, what: Mouse, x: f32, y: f32, mods: Mods) {
        let (kind, clicks) = match what {
            Mouse::Moved => (0, 0),
            Mouse::Pressed { clicks } => (1, clicks),
            Mouse::Released => (2, 0),
            Mouse::RightClicked => (3, 1),
        };
        sys::ycode_mouse(self.handle, kind, x, y, clicks, mods.bits());
    }

    /// Scrolls by points; `dy` above 0 goes down.
    pub fn wheel(&mut self, x: f32, y: f32, dx: f32, dy: f32) {
        sys::ycode_wheel(self.handle, x, y, dx, dy);
    }

    /// Presses a key written as in `keymap.json`, such as `cmd+shift+o`. False if no command has
    /// it: send what it types with [`Self::text`].
    pub fn key(&mut self, chord: &str) -> bool {
        // SAFETY: the pointer comes with its length, and the call doesn't keep it. So below too.
        unsafe { sys::ycode_key(self.handle, chord.as_ptr(), chord.len()) == 1 }
    }

    pub fn text(&mut self, typed: &str) {
        unsafe { sys::ycode_text(self.handle, typed.as_ptr(), typed.len()) };
    }

    /// Answers a `paste` event with the clipboard's text.
    pub fn paste(&mut self, clip: &str) {
        unsafe { sys::ycode_paste(self.handle, clip.as_ptr(), clip.len()) };
    }

    /// Runs a command by its name in `keymap.json`, such as `save`. False if there is none.
    pub fn command(&mut self, name: &str) -> bool {
        unsafe { sys::ycode_command(self.handle, name.as_ptr(), name.len()) == 1 }
    }

    /// False if there is no theme of that name.
    pub fn theme(&mut self, name: &str) -> bool {
        unsafe { sys::ycode_theme(self.handle, name.as_ptr(), name.len()) == 1 }
    }

    /// Shows a file, by its whole path or its path in the project. Lines and columns count from 1.
    pub fn show(&mut self, path: &str, line: u64, column: u64) {
        unsafe { sys::ycode_show(self.handle, path.as_ptr(), path.len(), line, column) };
    }

    /// An open file's text with its unsaved edits, or `None` if it isn't open.
    pub fn text_of(&mut self, path: &str) -> Option<String> {
        let mut out = Vec::new();
        loop {
            let len = unsafe { sys::ycode_text_of(self.handle, path.as_ptr(), path.len(), out.as_mut_ptr(), out.len()) };
            let len = usize::try_from(len).ok().filter(|&n| n != usize::MAX)?;
            if len <= out.len() {
                out.truncate(len);
                return String::from_utf8(out).ok();
            }
            out.resize(len, 0);
        }
    }

    /// Does the work that is due. True when there is a new frame.
    pub fn tick(&mut self) -> bool {
        sys::ycode_tick(self.handle) == 1
    }

    /// The latest frame, at the resolution the editor draws in (two pixels a point off screen).
    pub fn frame(&mut self) -> Option<Frame<'_>> {
        let size = sys::ycode_size(self.handle);
        let (width, height) = ((size >> 32) as u32, size as u32);
        self.pixels.resize(width as usize * height as usize * 4, 0);
        let got = unsafe { sys::ycode_pixels(self.handle, self.pixels.as_mut_ptr(), self.pixels.len()) };
        (got > 0 && got == self.pixels.len() as u64).then_some(Frame { width, height, bgra: &self.pixels })
    }

    /// The next thing the host should know, as JSON; see `embed/README.md` for the events.
    pub fn event(&mut self) -> Option<String> {
        let mut out = vec![0u8; 1024];
        loop {
            let len = unsafe { sys::ycode_event(self.handle, out.as_mut_ptr(), out.len()) } as usize;
            if len == 0 {
                return None;
            }
            if len <= out.len() {
                out.truncate(len);
                return Some(String::from_utf8_lossy(&out).into_owned());
            }
            out.resize(len, 0);
        }
    }
}

impl Drop for Editor {
    fn drop(&mut self) {
        sys::ycode_close(self.handle);
    }
}
