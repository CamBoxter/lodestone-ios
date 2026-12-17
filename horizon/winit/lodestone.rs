//! Lodestone: input from the app's own touch controls, as the keyboard and mouse events the game
//! already understands. Added to winit's iOS backend by horizon/patch.py.

use std::sync::atomic::Ordering;

use objc2_foundation::MainThreadMarker;

use super::app_state::{self, EventWrapper};
use super::window::{WindowId, LODESTONE_GRABBED, LODESTONE_WINDOW};
use super::{DeviceId, KeyEventExtra};
use crate::dpi::PhysicalPosition;
use crate::event::{
    DeviceEvent, DeviceId as RootDeviceId, ElementState, Event, KeyEvent, MouseButton,
    MouseScrollDelta, TouchPhase, WindowEvent,
};
use crate::keyboard::{Key, KeyCode, KeyLocation, PhysicalKey};
use crate::window::WindowId as RootWindowId;

const DEVICE: RootDeviceId = RootDeviceId(DeviceId::dummy());

fn send(event: Event<app_state::HandlePendingUserEvents>) {
    let Some(mtm) = MainThreadMarker::new() else { return };
    app_state::handle_nonuser_event(mtm, EventWrapper::StaticEvent(event));
}

fn to_window(event: WindowEvent) {
    let id = LODESTONE_WINDOW.load(Ordering::Relaxed);
    if id != 0 {
        send(Event::WindowEvent { window_id: RootWindowId(WindowId::from(id)), event });
    }
}

fn state(pressed: bool) -> ElementState {
    if pressed { ElementState::Pressed } else { ElementState::Released }
}

/// Whether the game holds the pointer, as it does while playing (not in a menu).
pub fn playing() -> bool {
    LODESTONE_GRABBED.load(Ordering::Relaxed)
}

/// A key press or release. `logical` is what the key types, as on a keyboard.
pub fn key(code: KeyCode, logical: Key, pressed: bool) {
    let text = match &logical {
        Key::Character(c) if pressed => Some(c.clone()),
        _ => None,
    };
    to_window(WindowEvent::KeyboardInput {
        device_id: DEVICE,
        event: KeyEvent {
            physical_key: PhysicalKey::Code(code),
            logical_key: logical,
            text,
            location: KeyLocation::Standard,
            state: state(pressed),
            repeat: false,
            platform_specific: KeyEventExtra {},
        },
        is_synthetic: false,
    });
}

pub fn mouse_button(button: MouseButton, pressed: bool) {
    to_window(WindowEvent::MouseInput { device_id: DEVICE, state: state(pressed), button });
}

/// Where the pointer is, in the window's pixels.
pub fn cursor(x: f64, y: f64) {
    to_window(WindowEvent::CursorMoved { device_id: DEVICE, position: PhysicalPosition::new(x, y) });
}

/// Turning the camera, as a mouse that moved by (dx, dy).
pub fn look(dx: f64, dy: f64) {
    send(Event::DeviceEvent { device_id: DEVICE, event: DeviceEvent::MouseMotion { delta: (dx, dy) } });
}

pub fn scroll(lines: f32) {
    to_window(WindowEvent::MouseWheel {
        device_id: DEVICE,
        delta: MouseScrollDelta::LineDelta(0.0, lines),
        phase: TouchPhase::Moved,
    });
}
