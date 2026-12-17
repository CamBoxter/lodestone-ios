//! Horizon as a library for Lodestone on iPhone. The app's Swift code calls
//! [`lodestone_horizon_main`] on the main thread with the game's command line, as a launcher
//! would start `horizon-client` on a computer (Horizon's Launch API, docs/api/launch.md).

use std::ffi::{c_char, c_int};

unsafe extern "C" {
    /// Where Apple's C runtime keeps the program's arguments. Rust's `std::env::args`
    /// reads them from here each time on Apple platforms.
    fn _NSGetArgc() -> *mut c_int;
    fn _NSGetArgv() -> *mut *mut *mut c_char;
}

/// Plays Horizon with `argv` (`argv[0]` is the program's name). Returns when the game ends,
/// with its exit code.
///
/// # Safety
/// `argv` must point at `argc` NUL-terminated strings that live until the game ends.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lodestone_horizon_main(argc: c_int, argv: *mut *mut c_char) -> c_int {
    // SAFETY: the caller keeps the strings alive; this only swaps the pointers std reads.
    unsafe {
        *_NSGetArgc() = argc;
        *_NSGetArgv() = argv;
    }
    let ended = std::panic::catch_unwind(|| horizon_guest_stack::run_main(horizon_game::main));
    if ended.is_ok() { 0 } else { 101 }
}

/// Input from the app's touch controls, as keys and a mouse.
#[cfg(target_os = "ios")]
mod input {
    use winit::event::MouseButton;
    use winit::keyboard::{Key, KeyCode, NamedKey};
    use winit::platform::ios::lodestone;

    /// The keys the touch controls press, by the numbers the app uses.
    fn key(code: u32) -> Option<(KeyCode, Key)> {
        let c = |s: &str| Key::Character(s.into());
        Some(match code {
            0 => (KeyCode::KeyW, c("w")),
            1 => (KeyCode::KeyA, c("a")),
            2 => (KeyCode::KeyS, c("s")),
            3 => (KeyCode::KeyD, c("d")),
            4 => (KeyCode::Space, Key::Named(NamedKey::Space)),
            5 => (KeyCode::ShiftLeft, Key::Named(NamedKey::Shift)),
            6 => (KeyCode::ControlLeft, Key::Named(NamedKey::Control)),
            7 => (KeyCode::KeyE, c("e")),
            8 => (KeyCode::Escape, Key::Named(NamedKey::Escape)),
            9 => (KeyCode::KeyQ, c("q")),
            10 => (KeyCode::F5, Key::Named(NamedKey::F5)),
            11 => (KeyCode::KeyT, c("t")),
            12 => (KeyCode::Tab, Key::Named(NamedKey::Tab)),
            13 => (KeyCode::Enter, Key::Named(NamedKey::Enter)),
            14 => (KeyCode::Backspace, Key::Named(NamedKey::Backspace)),
            21..=29 => {
                let n = code - 20;
                let codes = [KeyCode::Digit1, KeyCode::Digit2, KeyCode::Digit3, KeyCode::Digit4, KeyCode::Digit5, KeyCode::Digit6, KeyCode::Digit7, KeyCode::Digit8, KeyCode::Digit9];
                (codes[n as usize - 1], c(&n.to_string()))
            }
            _ => return None,
        })
    }

    #[unsafe(no_mangle)]
    pub extern "C" fn lodestone_input_key(code: u32, pressed: bool) {
        if let Some((code, logical)) = key(code) {
            lodestone::key(code, logical, pressed);
        }
    }

    /// 0 left (attack, break), 1 right (use, place), 2 middle (pick block).
    #[unsafe(no_mangle)]
    pub extern "C" fn lodestone_input_button(button: u32, pressed: bool) {
        let b = match button {
            0 => MouseButton::Left,
            1 => MouseButton::Right,
            _ => MouseButton::Middle,
        };
        lodestone::mouse_button(b, pressed);
    }

    /// Where a menu is touched, in the game window's pixels.
    #[unsafe(no_mangle)]
    pub extern "C" fn lodestone_input_cursor(x: f64, y: f64) {
        lodestone::cursor(x, y);
    }

    #[unsafe(no_mangle)]
    pub extern "C" fn lodestone_input_look(dx: f64, dy: f64) {
        lodestone::look(dx, dy);
    }

    #[unsafe(no_mangle)]
    pub extern "C" fn lodestone_input_scroll(lines: f32) {
        lodestone::scroll(lines);
    }

    /// Whether the game is being played (true) or shows a menu (false).
    #[unsafe(no_mangle)]
    pub extern "C" fn lodestone_input_playing() -> bool {
        lodestone::playing()
    }
}
