#!/usr/bin/env python3
"""Changes a Horizon checkout so it builds as a library for iPhone. Run from the checkout's root.

Each change is small and named here, so updating to a newer Horizon shows what still applies.
"""
import pathlib, re, shutil, sys

here = pathlib.Path(__file__).resolve().parent
root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
failed = []

def change(path, old, new, why):
    p = root / path
    text = p.read_text()
    if new in text:
        return
    if old not in text:
        failed.append(f"{path}: {why}")
        return
    p.write_text(text.replace(old, new, 1))
    print(f"patched {path}: {why}")

# Our library joins Horizon's workspace, so Horizon's own [patch] fixes (wgpu-hal) apply to it.
shutil.copytree(here / "lodestone-horizon", root / "crates/lodestone-horizon", dirs_exist_ok=True)
change("Cargo.toml", "members = [", 'members = [\n    "crates/lodestone-horizon",', "add lodestone-horizon to the workspace")

def change_all(path, old, new, why, count):
    """Every `old` in the file, which must appear `count` times."""
    p = root / path
    text = p.read_text()
    if new in text:
        return
    if text.count(old) != count:
        failed.append(f"{path}: {why} (found {text.count(old)}, expected {count})")
        return
    p.write_text(text.replace(old, new))
    print(f"patched {path}: {why}")

# iOS gives the main thread 1 MiB; Horizon needs its guest stack, as under Rosetta 2. Horizon's stack
# switch is x86-64 only: it also runs on iPhones (ARM64), with the same few instructions for ARM.
GUEST = "crates/horizon-guest-stack/src/lib.rs"
X86 = '#[cfg(all(\n    target_arch = "x86_64",\n    any(target_vendor = "apple", all(test, target_os = "linux"))\n))]'
BOTH = '#[cfg(any(\n    all(target_arch = "x86_64", any(target_vendor = "apple", all(test, target_os = "linux"))),\n    all(target_arch = "aarch64", target_os = "ios")\n))]'
change_all(GUEST, X86, BOTH, "the guest stack on iPhone", 6)
change(GUEST, BOTH + "\nunsafe fn call_on_stack(", X86 + "\nunsafe fn call_on_stack(", "keep the x86-64 switch for x86-64")
change(
    GUEST,
    "/// Must run before compiler-child handling or any game initialization.",
    """/// Calls `run` with the stack pointer at `top`, and restores it after (ARM64, for iPhone).
///
/// # Safety
/// As the x86-64 one: `top` is the 16-byte aligned end of writable memory deep enough for `run`,
/// and `run` must not unwind.
#[cfg(all(target_arch = "aarch64", target_os = "ios"))]
unsafe fn call_on_stack(top: usize, run: &mut &mut dyn FnMut()) {
    extern "C" fn enter(run: *mut std::ffi::c_void) {
        // SAFETY: call_on_stack passes its live `run`.
        let run = unsafe { &mut *run.cast::<&mut dyn FnMut()>() };
        run();
    }
    // SAFETY: x20 is callee-saved, so it still holds the old stack pointer when `enter` returns.
    unsafe {
        std::arch::asm!(
            "mov x20, sp",
            "mov sp, {top}",
            "bl {enter}",
            "mov sp, x20",
            top = in(reg) top,
            enter = sym enter,
            in("x0") std::ptr::from_mut(run).cast::<std::ffi::c_void>(),
            out("x20") _,
            clobber_abi("C"),
        );
    }
}

/// Must run before compiler-child handling or any game initialization.""",
    "the stack switch for ARM64",
)

# The clipboard library has no iOS support and brings in Linux's Wayland: the game keeps its own
# clipboard on iPhone, as it does on Android.
change(
    "crates/horizon-client-input/Cargo.toml",
    "[target.'cfg(not(target_os = \"android\"))'.dependencies]\narboard",
    "[target.'cfg(not(any(target_os = \"android\", target_os = \"ios\")))'.dependencies]\narboard",
    "no system clipboard library on iOS",
)
change_all("crates/horizon-client-input/src/clipboard.rs", 'target_os = "android"', 'any(target_os = "android", target_os = "ios")', "the game's own clipboard on iOS", 7)

# Places Horizon takes "not macOS" to mean Vulkan: iOS has only Metal, as macOS.
NO_VK = 'not(any(target_os = "macos", target_os = "ios"))'
change_all("crates/horizon-hdr/src/lib.rs", 'cfg(not(target_os = "macos"))', f"cfg({NO_VK})", "no Vulkan HDR on iOS", 4)
change_all("crates/horizon-hdr/src/lib.rs", '#[cfg(target_os = "macos")]', '#[cfg(any(target_os = "macos", target_os = "ios"))]', "no Vulkan HDR on iOS", 1)
change_all("crates/horizon-client-render/src/gfx/surface_setup.rs", 'cfg(not(target_os = "macos"))', f"cfg({NO_VK})", "no Vulkan device on iOS", 1)
change_all("crates/horizon-client-render/src/gfx/surface_setup.rs", '#[cfg(target_os = "macos")]\n    let opened = None;', '#[cfg(any(target_os = "macos", target_os = "ios"))]\n    let opened = None;', "no Vulkan device on iOS", 1)
change(
    "crates/horizon-client-render/src/gfx.rs",
    '        #[cfg(not(target_os = "macos"))]\n        wgpu::Backend::Vulkan => horizon_hdr::vulkan_multi_draw_limit',
    f'        #[cfg({NO_VK})]\n        wgpu::Backend::Vulkan => horizon_hdr::vulkan_multi_draw_limit',
    "no Vulkan draw limit on iOS",
)

# winit's key extensions aren't on iOS, as on Android: the same fallbacks.
change_all("crates/horizon-client-input/src/keybinds.rs", '#[cfg(not(target_os = "android"))]\npub fn learn_layout', '#[cfg(not(any(target_os = "android", target_os = "ios")))]\npub fn learn_layout', "no layout learning on iOS", 1)
change_all("crates/horizon-client-input/src/keybinds.rs", '#[cfg(target_os = "android")]\npub fn learn_layout', '#[cfg(any(target_os = "android", target_os = "ios"))]\npub fn learn_layout', "no layout learning on iOS", 1)
change_all("crates/horizon-client-input/src/keybinds.rs", '        #[cfg(not(target_os = "android"))]\n        PhysicalKey::Code(_) => {', '        #[cfg(not(any(target_os = "android", target_os = "ios")))]\n        PhysicalKey::Code(_) => {', "no scancodes on iOS", 1)
change_all("crates/horizon-client-input/src/keybinds.rs", '        #[cfg(target_os = "android")]\n        PhysicalKey::Code(_) => 0,', '        #[cfg(any(target_os = "android", target_os = "ios"))]\n        PhysicalKey::Code(_) => 0,', "no scancodes on iOS", 1)

W = "crates/horizon-client/src/game/runtime/window_handler.rs"
change(W, '            #[cfg(not(target_os = "android"))]\n            let layout_key = {', '            #[cfg(not(any(target_os = "android", target_os = "ios")))]\n            let layout_key = {', "the key's own name on iOS, as on Android")
change(W, '            #[cfg(target_os = "android")]\n            let layout_key =', '            #[cfg(any(target_os = "android", target_os = "ios"))]\n            let layout_key =', "the key's own name on iOS, as on Android")

# Two newer pad functions use hidapi, which Horizon already leaves out on iOS.
change("crates/horizon-dualsense/src/xbox/device.rs", "#[cfg(not(windows))]\nfn write_bluetooth(", '#[cfg(not(any(windows, target_os = "ios")))]\nfn write_bluetooth(', "no hidapi on iOS")
change("crates/horizon-dualsense/src/xbox/device.rs", "\nfn log_open(", '\n#[cfg(not(target_os = "ios"))]\nfn log_open(', "no hidapi on iOS")

# iOS gives the main thread 1 MiB; Horizon needs its guest stack, as under Rosetta 2.
change(
    "crates/horizon-guest-stack/src/lib.rs",
    '#[cfg(all(target_vendor = "apple", target_arch = "x86_64"))]\n    {\n        // SAFETY: pthread_main_np',
    '#[cfg(any(all(target_vendor = "apple", target_arch = "x86_64"), target_os = "ios"))]\n    {\n        // SAFETY: pthread_main_np',
    "run the game on a big enough stack on iOS",
)

# winit, the window library: on iOS it starts the whole app (UIApplicationMain). Lodestone's app is
# already running when Play is tapped, so the game's window joins it instead. CI unpacks the exact
# winit Horizon locks into third_party/winit (checked against Cargo.lock's checksum) first.
winit = root / "third_party/winit"
if winit.is_dir():
    change("Cargo.toml", "[patch.crates-io]", '[patch.crates-io]\nwinit = { path = "third_party/winit" }', "use the patched winit")
    ios = "third_party/winit/src/platform_impl/ios"
    change(
        f"{ios}/event_loop.rs",
        """        assert!(
            application.is_none(),
            "\\
                `EventLoop` cannot be `run` after a call to `UIApplicationMain` on iOS\\nNote: \\
             `EventLoop::run_app` calls `UIApplicationMain` on iOS",
        );""",
        """        // Lodestone: inside an app that's already running, the game joins it (below).
        let running = application.is_some();""",
        "allow starting inside a running app",
    )
    change(
        f"{ios}/event_loop.rs",
        """        app_state::will_launch(self.mtm, handler);
""",
        """        app_state::will_launch(self.mtm, handler);

        if running {
            // The app finished launching and is active already, so neither notification comes:
            // do what they would, then keep the main run loop turning for the game.
            app_state::did_finish_launching(self.mtm);
            app_state::handle_nonuser_event(self.mtm, EventWrapper::StaticEvent(Event::Resumed));
            extern "C" {
                fn CFRunLoopRun();
            }
            loop {
                unsafe { CFRunLoopRun() };
            }
        }
""",
        "launch the game in the running app",
    )
    change(
        f"{ios}/window.rs",
        """        let this: Retained<Self> = unsafe { msg_send_id![mtm.alloc(), initWithFrame: frame] };
""",
        """        let this: Retained<Self> = unsafe { msg_send_id![mtm.alloc(), initWithFrame: frame] };

        // Lodestone: an app with scenes (SwiftUI) only shows windows that belong to one.
        unsafe {
            let app: Option<Retained<AnyObject>> = msg_send_id![class!(UIApplication), sharedApplication];
            if let Some(app) = app {
                let scenes: Retained<AnyObject> = msg_send_id![&app, connectedScenes];
                let scene: Option<Retained<AnyObject>> = msg_send_id![&scenes, anyObject];
                if let Some(scene) = scene {
                    let is_window_scene: bool = msg_send![&scene, isKindOfClass: class!(UIWindowScene)];
                    if is_window_scene {
                        let _: () = msg_send![&this, setWindowScene: &*scene];
                    }
                }
            }
        }
""",
        "put the game's window in the app's scene",
    )

if winit.is_dir():
    # Input from the app's touch controls (horizon/winit/lodestone.rs).
    shutil.copy(here / "winit/lodestone.rs", root / f"{ios}/lodestone.rs")
    change(f"{ios}/mod.rs", "mod app_state;\n", "mod app_state;\npub mod lodestone;\n", "add the touch controls' input")
    change(
        "third_party/winit/src/platform/ios.rs",
        "use std::os::raw::c_void;\n",
        "use std::os::raw::c_void;\n\n/// Lodestone: input from the app's touch controls.\npub mod lodestone {\n    pub use crate::platform_impl::lodestone::*;\n}\n",
        "make the input public",
    )
    change(
        f"{ios}/window.rs",
        "impl WinitUIWindow {\n    pub(crate) fn new(",
        """/// Lodestone: the game's window, and whether the game holds the pointer (it's playing).
pub(crate) static LODESTONE_WINDOW: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
pub(crate) static LODESTONE_GRABBED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

impl WinitUIWindow {
    pub(crate) fn new(""",
        "remember the game's window",
    )
    change(
        f"{ios}/window.rs",
        "        this.setRootViewController(Some(view_controller));\n",
        "        this.setRootViewController(Some(view_controller));\n        LODESTONE_WINDOW.store(u64::from(this.id()), std::sync::atomic::Ordering::Relaxed);\n",
        "remember the game's window",
    )
    change(
        f"{ios}/window.rs",
        """    pub fn set_cursor_grab(&self, _: CursorGrabMode) -> Result<(), ExternalError> {
        Err(ExternalError::NotSupported(NotSupportedError::new()))
    }""",
        """    pub fn set_cursor_grab(&self, mode: CursorGrabMode) -> Result<(), ExternalError> {
        // Lodestone: the touch controls look around while the game holds the pointer.
        LODESTONE_GRABBED.store(mode != CursorGrabMode::None, std::sync::atomic::Ordering::Relaxed);
        Ok(())
    }""",
        "know when the game is playing",
    )

if failed:
    print("These changes no longer apply to this Horizon:", *failed, sep="\n  ")
    sys.exit(1)
