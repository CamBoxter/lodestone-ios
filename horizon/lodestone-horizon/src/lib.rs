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
