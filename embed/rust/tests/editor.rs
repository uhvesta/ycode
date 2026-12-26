//! Drives the real library, as an app would. Needs `build/libycode.so` and the grammars.
use std::{fs, path::PathBuf, time::{Duration, Instant}};
use ycode_embed::{Editor, Mods, Mouse};

const RESOURCES: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/../../resources");

/// A new folder for one test, with one file in it.
fn project(name: &str) -> PathBuf {
    let dir = PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join(name);
    let _ = fs::remove_dir_all(&dir);
    fs::create_dir_all(&dir).unwrap();
    fs::write(dir.join("notes.toml"), "title = \"one two\"\ncount = 3\n").unwrap();
    dir
}

fn open(name: &str) -> (Editor, PathBuf) {
    let dir = project(name);
    let mut editor = Editor::open(dir.to_str().unwrap(), RESOURCES, "Default (Dark)", 800.0, 500.0).unwrap();
    editor.show("notes.toml", 1, 1);
    editor.tick();
    (editor, dir)
}

fn events(editor: &mut Editor) -> Vec<String> {
    std::iter::from_fn(|| editor.event()).collect()
}

#[test]
fn typing_saving_and_events() {
    let (mut editor, dir) = open("typing");
    assert!(events(&mut editor).iter().any(|e| e.contains("\"event\":\"active\"") && e.contains("notes.toml")));
    editor.text("# hi");
    assert!(editor.key("enter"));
    assert!(editor.text_of("notes.toml").unwrap().starts_with("# hi\ntitle"));
    assert!(editor.command("save"));
    editor.tick();
    assert!(fs::read_to_string(dir.join("notes.toml")).unwrap().starts_with("# hi\ntitle"));
    assert!(events(&mut editor).iter().any(|e| e.contains("\"event\":\"saved\"")));
    assert!(!editor.key("cmd+shift+f12"));
    assert!(!editor.command("no such command"));
    assert_eq!(editor.text_of("other.toml"), None);
}

#[test]
fn frames_change_when_the_editor_does() {
    let (mut editor, _dir) = open("frames");
    let before = editor.frame().expect("a frame").bgra.to_vec();
    assert!(before.iter().any(|&b| b != before[0]), "the frame is blank");
    while editor.tick() {}
    editor.text("zzzz");
    assert!(editor.tick());
    let frame = editor.frame().unwrap();
    assert_eq!(frame.bgra.len(), frame.width as usize * frame.height as usize * 4);
    assert!(before != frame.bgra);
    editor.resize(400.0, 300.0);
    assert!(editor.tick());
    let small = editor.frame().unwrap();
    assert_eq!(small.width as f32 / small.height as f32, 4.0 / 3.0);
}

#[test]
fn the_pointer_selects_and_copies() {
    let (mut editor, _dir) = open("pointer");
    // Past the navigator (268 points), on the first line: a double click takes the word there.
    let (x, y) = (268.0 + 70.0, 30.0 + 28.0 + 8.0);
    editor.mouse(Mouse::Moved, x, y, Mods::default());
    editor.mouse(Mouse::Pressed { clicks: 2 }, x, y, Mods::default());
    editor.mouse(Mouse::Released, x, y, Mods::default());
    editor.command("copy");
    assert!(editor.key("ctrl+cmd+a"));
    editor.tick();
    let told = events(&mut editor);
    assert!(told.iter().any(|e| e.contains("\"event\":\"copy\"") && e.contains("title")), "{told:?}");
    assert!(told.iter().any(|e| e.contains("\"event\":\"ask\"") && e.contains("\"line\":1") && e.contains("title")), "{told:?}");
}

#[test]
fn a_file_another_program_writes_reloads() {
    let (mut editor, dir) = open("disk");
    fs::write(dir.join("notes.toml"), "title = \"agent\"\n").unwrap();
    let until = Instant::now() + Duration::from_secs(5);
    while editor.text_of("notes.toml").unwrap() != "title = \"agent\"\n" {
        assert!(Instant::now() < until, "it never reloaded");
        editor.tick();
        std::thread::sleep(Duration::from_millis(30));
    }
    assert!(events(&mut editor).iter().all(|e| !e.contains("\"dirty\":true")));
}

#[test]
fn a_project_that_cannot_open_says_why() {
    let Err(why) = Editor::open("/", "/nowhere", "", 100.0, 100.0) else { panic!("it opened") };
    assert!(why.contains("theme"), "{why}");
}

/// Prints how long a changed frame takes; `cargo test -- --nocapture` shows it.
#[test]
fn a_frame_after_a_key_is_quick() {
    let (mut editor, _dir) = open("quick");
    let start = Instant::now();
    for _ in 0..20 {
        editor.text("x");
        editor.tick();
        editor.frame().unwrap();
    }
    let each = start.elapsed() / 20;
    println!("a key, its frame and the copy: {each:?}");
    assert!(each < Duration::from_millis(500));
}

/// Writes the frame that `$YCODE_FRAME` names, as a PPM picture, to look at.
#[test]
fn a_frame_to_look_at() {
    let Some(out) = std::env::var_os("YCODE_FRAME") else { return };
    let project = concat!(env!("CARGO_MANIFEST_DIR"), "/../../samples/ember");
    let mut editor = Editor::open(project, RESOURCES, "Dusk", 1000.0, 620.0).unwrap();
    editor.show("src/cache.rs", 52, 9);
    editor.tick();
    let frame = editor.frame().unwrap();
    let mut ppm = format!("P6\n{} {}\n255\n", frame.width, frame.height).into_bytes();
    ppm.extend(frame.bgra.chunks_exact(4).flat_map(|p| [p[2], p[1], p[0]]));
    fs::write(out, ppm).unwrap();
}
