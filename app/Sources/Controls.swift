// Touch controls over the game. Horizon understands a keyboard, a mouse and controllers, so touches
// become those (horizon/winit/lodestone.rs). While playing: the left side walks, the right side
// looks around (tap to use, hold to break), and buttons do the rest. In menus: a touch is a mouse.
import UIKit

enum Keys {
    static let w: UInt32 = 0, a: UInt32 = 1, s: UInt32 = 2, d: UInt32 = 3
    static let jump: UInt32 = 4, sneak: UInt32 = 5, sprint: UInt32 = 6, inventory: UInt32 = 7
    static let pause: UInt32 = 8, drop: UInt32 = 9, view: UInt32 = 10, chat: UInt32 = 11, players: UInt32 = 12
}

enum Mouse {
    static let left: UInt32 = 0, right: UInt32 = 1
}

/// Shows the controls over the game in a window of their own, above the game's.
@MainActor
final class ControlsWindow {
    static var window: UIWindow?

    static func show() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .normal + 1
        w.backgroundColor = .clear
        let vc = UIViewController()
        vc.view = ControlsView()
        w.rootViewController = vc
        w.isHidden = false
        window = w
    }
}

final class ControlsView: UIView {
    private var stick: (touch: UITouch, origin: CGPoint)?
    private var lookTouch: (touch: UITouch, last: CGPoint, start: Date, moved: CGFloat)?
    private var menuTouch: UITouch?
    private var held: Set<UInt32> = []
    private var breaking = false
    private var holdTimer: Timer?
    private var buttons: [UIView] = []
    private var sneaking = false
    private var link: CADisplayLink?
    private let stickView = UIView()
    /// How far the camera turns per point dragged.
    private let sensitivity: CGFloat = 2.2

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        stickView.frame = CGRect(x: 0, y: 0, width: 110, height: 110)
        stickView.layer.cornerRadius = 55
        stickView.layer.borderWidth = 2
        stickView.layer.borderColor = UIColor(white: 1, alpha: 0.35).cgColor
        stickView.isHidden = true
        stickView.isUserInteractionEnabled = false
        addSubview(stickView)
        addButton("arrow.up.circle.fill", size: 76, key: Keys.jump, anchor: (-1, -1), offset: (24, 28))
        addButton("arrow.down.to.line.circle", size: 56, anchor: (-1, -1), offset: (116, 40)) { [weak self] down in
            guard down, let self else { return }
            self.sneaking.toggle()
            lodestone_input_key(Keys.sneak, self.sneaking)
        }
        addButton("hare.fill", size: 50, key: Keys.sprint, anchor: (-1, -1), offset: (40, 120))
        addButton("square.grid.3x3.fill", size: 50, key: Keys.inventory, anchor: (-1, 1), offset: (24, 24))
        addButton("pause.circle.fill", size: 46, key: Keys.pause, anchor: (0, 1), offset: (0, 16))
        addButton("bubble.left.fill", size: 46, key: Keys.chat, anchor: (1, 1), offset: (24, 24))
        addButton("camera.rotate.fill", size: 46, key: Keys.view, anchor: (-1, 1), offset: (90, 24))
        addButton("trash.fill", size: 44, key: Keys.drop, anchor: (-1, 1), offset: (150, 26))
        addButton("chevron.left.circle.fill", size: 44, anchor: (0, -1), offset: (-60, 90)) { down in if down { lodestone_input_scroll(1) } }
        addButton("chevron.right.circle.fill", size: 44, anchor: (0, -1), offset: (60, 90)) { down in if down { lodestone_input_scroll(-1) } }
        link = CADisplayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// A round button. `anchor` is the corner (-1 left/bottom … 1 right/top as x, y), `offset` the
    /// distance from it in points.
    private func addButton(_ symbol: String, size: CGFloat, key: UInt32? = nil, anchor: (CGFloat, CGFloat), offset: (CGFloat, CGFloat), action: ((Bool) -> Void)? = nil) {
        let b = TouchButton(symbol: symbol, size: size)
        b.anchor = anchor
        b.offset = offset
        b.changed = action ?? { down in if let k = key { lodestone_input_key(k, down) } }
        buttons.append(b)
        addSubview(b)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let safe = bounds.inset(by: safeAreaInsets)
        for case let b as TouchButton in buttons {
            let x: CGFloat = b.anchor.0 < 0 ? safe.maxX - b.offset.0 - b.bounds.width / 2
                : b.anchor.0 > 0 ? safe.minX + b.offset.0 + b.bounds.width / 2 : safe.midX + b.offset.0
            let y: CGFloat = b.anchor.1 < 0 ? safe.maxY - b.offset.1 - b.bounds.height / 2 : safe.minY + b.offset.1 + b.bounds.height / 2
            b.center = CGPoint(x: x, y: y)
        }
    }

    @objc private func tick() {
        let playing = lodestone_input_playing()
        for b in buttons where b.isHidden == playing { b.isHidden = !playing }
        if !playing { release() }
    }

    /// Lets go of everything held, as when a menu opens.
    private func release() {
        for k in held { lodestone_input_key(k, false) }
        held.removeAll()
        if breaking { lodestone_input_button(Mouse.left, false); breaking = false }
        stick = nil
        stickView.isHidden = true
    }

    private func pixels(_ p: CGPoint) -> (Double, Double) {
        let s = window?.screen.scale ?? UIScreen.main.scale
        return (Double(p.x * s), Double(p.y * s))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            if !lodestone_input_playing() {
                // Menus: one finger is the mouse.
                guard menuTouch == nil else { continue }
                menuTouch = t
                let (x, y) = pixels(p)
                lodestone_input_cursor(x, y)
                lodestone_input_button(Mouse.left, true)
            } else if p.x < bounds.midX, stick == nil {
                stick = (t, p)
                stickView.center = p
                stickView.isHidden = false
            } else if lookTouch == nil {
                lookTouch = (t, p, Date(), 0)
                holdTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
                    guard let self, let l = self.lookTouch, l.moved < 12 else { return }
                    self.breaking = true
                    lodestone_input_button(Mouse.left, true)
                }
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            if t === menuTouch {
                let (x, y) = pixels(p)
                lodestone_input_cursor(x, y)
            } else if let s = stick, t === s.touch {
                walk(dx: p.x - s.origin.x, dy: p.y - s.origin.y)
            } else if var l = lookTouch, t === l.touch {
                let dx = p.x - l.last.x, dy = p.y - l.last.y
                l.moved += abs(dx) + abs(dy)
                l.last = p
                lookTouch = l
                lodestone_input_look(Double(dx * sensitivity), Double(dy * sensitivity))
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            if t === menuTouch {
                lodestone_input_button(Mouse.left, false)
                menuTouch = nil
            } else if let s = stick, t === s.touch {
                walk(dx: 0, dy: 0)
                stick = nil
                stickView.isHidden = true
            } else if let l = lookTouch, t === l.touch {
                holdTimer?.invalidate()
                if breaking {
                    lodestone_input_button(Mouse.left, false)
                    breaking = false
                } else if l.moved < 12, Date().timeIntervalSince(l.start) < 0.35 {
                    // A tap uses what's in hand, or places a block.
                    lodestone_input_button(Mouse.right, true)
                    lodestone_input_button(Mouse.right, false)
                }
                lookTouch = nil
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    /// The stick: W/A/S/D by direction, sprinting when pushed far forward.
    private func walk(dx: CGFloat, dy: CGFloat) {
        let dead: CGFloat = 14
        var want: Set<UInt32> = []
        if dy < -dead { want.insert(Keys.w) }
        if dy > dead { want.insert(Keys.s) }
        if dx < -dead { want.insert(Keys.a) }
        if dx > dead { want.insert(Keys.d) }
        if dy < -80 { want.insert(Keys.sprint) }
        for k in held.subtracting(want) { lodestone_input_key(k, false) }
        for k in want.subtracting(held) { lodestone_input_key(k, true) }
        held = want
    }
}

/// A round, see-through button that reports press and release.
final class TouchButton: UIView {
    var anchor: (CGFloat, CGFloat) = (0, 0)
    var offset: (CGFloat, CGFloat) = (0, 0)
    var changed: (Bool) -> Void = { _ in }

    init(symbol: String, size: CGFloat) {
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        backgroundColor = UIColor(white: 0, alpha: 0.28)
        layer.cornerRadius = size / 2
        layer.borderWidth = 1.5
        layer.borderColor = UIColor(white: 1, alpha: 0.4).cgColor
        let image = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size * 0.4, weight: .semibold)))
        image.tintColor = UIColor(white: 1, alpha: 0.85)
        image.center = CGPoint(x: size / 2, y: size / 2)
        addSubview(image)
        isMultipleTouchEnabled = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        alpha = 0.6
        changed(true)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        alpha = 1
        changed(false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}
