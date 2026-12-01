// Goldie — a little golden retriever who lives on your Mac desktop.
// Build with ./build.sh (needs Xcode Command Line Tools).

import AppKit
import QuartzCore
import ImageIO
import SwiftUI

// MARK: - Sprite sheet

/// sheet.png (Goldie_v02) is a 4 x 8 grid of 32 x 40 cells.
/// actions.png is a 6-wide grid of 48 x 48 cells (bark, dig, eat, sleep, sniff).
/// In both, her feet sit 8px above the bottom of the cell.
typealias Cell = (sheet: Int, row: Int, col: Int)

enum Anim: Equatable {
    case standFront, standBack, standRight, standLeft
    case sitFront, sitBack, sitRight, sitLeft
    case walkDown, walkUp, walkRight, walkLeft
    case barkFront, barkRight, barkLeft
    case digBack, digFront, digLeft, digRight
    case eatBack, eatFront, eatRight, eatLeft
    case curl, sleepRight, sleepLeft
    case sniffAir, sniffRight, sniffLeft

    var cells: [Cell] {
        func base(_ r: Int, _ cs: [Int]) -> [Cell] { cs.map { (sheet: 0, row: r, col: $0) } }
        func act(_ r: Int, _ cs: [Int]) -> [Cell] { cs.map { (sheet: 1, row: r, col: $0) } }
        switch self {
        case .standFront: return base(0, [0, 1])
        case .standBack:  return base(0, [2, 3])
        case .standRight: return base(1, [0, 1])
        case .standLeft:  return base(1, [2, 3])
        case .sitFront:   return base(2, [0, 1])
        case .sitBack:    return base(2, [2, 3])
        case .sitRight:   return base(3, [0, 1])
        case .sitLeft:    return base(3, [2, 3])
        case .walkDown:   return base(4, [0, 1, 2, 3])
        case .walkUp:     return base(5, [0, 1, 2, 3])
        case .walkRight:  return base(6, [0, 1, 2, 3])
        case .walkLeft:   return base(7, [0, 1, 2, 3])
        case .barkFront:  return act(0, [0, 1])
        case .barkRight:  return act(1, [0, 1])
        case .barkLeft:   return act(2, [0, 1])
        case .digBack:    return act(3, [0, 1, 2, 3, 4, 5])
        case .digFront:   return act(4, [0, 1, 2, 3, 4, 5])
        case .digLeft:    return act(5, [0, 1, 2, 3, 4, 5])
        case .digRight:   return act(6, [0, 1, 2, 3, 4, 5])
        case .eatBack:    return act(7, [0, 1, 2, 3])
        case .eatFront:   return act(8, [0, 1, 2, 3])
        case .eatRight:   return act(9, [0, 1, 2, 3, 4])
        case .eatLeft:    return act(10, [0, 1, 2])
        case .curl:       return act(11, [0])
        case .sleepRight: return act(12, [0, 1, 2, 1])
        case .sleepLeft:  return act(13, [0, 1, 2, 1])
        case .sniffAir:   return act(14, [0, 1, 2, 3, 3, 2, 1, 0])
        case .sniffRight: return act(15, [0, 1, 2, 3])
        case .sniffLeft:  return act(16, [0, 1, 2, 3])
        }
    }
}

@MainActor final class Sprites {
    var cells: [[CGImage]] = []
    var actionCells: [[CGImage]] = []
    var portrait: [NSImage] = []
    var framed: [NSImage] = []
    var realistic: [NSImage] = []
    var icon: NSImage?

    init() {
        guard let res = Bundle.main.resourceURL,
              let sheet = Sprites.cg(res.appendingPathComponent("sheet.png")) else {
            let alert = NSAlert()
            alert.messageText = "Goldie couldn't find her sprites."
            alert.informativeText = "Rebuild with build.sh so the PNGs get copied into Goldie.app."
            alert.runModal()
            exit(1)
        }
        for r in 0..<8 {
            var row: [CGImage] = []
            for c in 0..<4 {
                if let im = sheet.cropping(to: CGRect(x: c * 32, y: r * 40, width: 32, height: 40)) { row.append(im) }
            }
            cells.append(row)
        }
        if let acts = Sprites.cg(res.appendingPathComponent("actions.png")) {
            for r in 0..<(acts.height / 48) {
                var row: [CGImage] = []
                for c in 0..<(acts.width / 48) {
                    if let im = acts.cropping(to: CGRect(x: c * 48, y: r * 48, width: 48, height: 48)) { row.append(im) }
                }
                actionCells.append(row)
            }
        }
        func load(_ names: [String]) -> [NSImage] {
            names.compactMap { NSImage(contentsOf: res.appendingPathComponent($0)) }
        }
        portrait = load(["portrait1.png", "portrait2.png"])
        framed = load(["framed1.png", "framed2.png"])
        realistic = load(["realistic.png"])
        icon = load(["icon.png"]).first ?? portrait.first
    }

    static func cg(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    func image(_ a: Anim, _ i: Int) -> CGImage? {
        let list = a.cells
        let c = list[((i % list.count) + list.count) % list.count]
        let grid = c.sheet == 0 ? cells : actionCells
        guard c.row < grid.count, c.col < grid[c.row].count else {
            return cells.first?.first   // actions.png missing: fall back to standing
        }
        return grid[c.row][c.col]
    }
}

// MARK: - Views

final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class SpriteView: NSView {
    private let sprite = CALayer()
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        sprite.magnificationFilter = .nearest
        sprite.minificationFilter = .nearest
        sprite.contentsGravity = .resize
        layer?.addSublayer(sprite)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        sprite.frame = NSRect(origin: .zero, size: newSize)
        CATransaction.commit()
    }

    var image: CGImage? {
        didSet {
            guard image !== oldValue else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            sprite.contents = image
            CATransaction.commit()
        }
    }
}

struct Bubble {
    var text: String
    var images: [NSImage]
    var until: Double
    var sticky: Bool
}

final class BubbleView: NSView {
    var bubble: Bubble? { didSet { needsDisplay = true } }
    var screenMinX: CGFloat = -10_000
    var screenMaxX: CGFloat = 10_000

    static let ink = NSColor(red: 0.29, green: 0.18, blue: 0.08, alpha: 1)
    static let paper = NSColor(red: 1.0, green: 0.98, blue: 0.92, alpha: 1)
    static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)
    let tail: CGFloat = 8
    let pad: CGFloat = 8

    var attrs: [NSAttributedString.Key: Any] { [.font: BubbleView.font, .foregroundColor: BubbleView.ink] }

    /// Where the bubble body sits, in this view's coordinates.
    func bubbleRect() -> NSRect {
        guard let b = bubble else { return .zero }
        let ts = (b.text as NSString).boundingRect(with: NSSize(width: 170, height: 200),
                                                   options: [.usesLineFragmentOrigin], attributes: attrs).size
        let imgW: CGFloat = b.images.isEmpty ? 0 : 48
        let w = ceil(ts.width) + pad * 2 + (imgW > 0 ? imgW + (b.text.isEmpty ? 0 : 6) : 0)
        let h = max(ceil(ts.height), imgW) + pad * 2
        var x = (bounds.width - w) / 2
        x = max(x, screenMinX + 4)
        x = min(x, screenMaxX - 4 - w)
        return NSRect(x: round(x), y: tail, width: round(w), height: round(h))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let b = bubble else { return }
        let r = bubbleRect()
        let cx = min(max(bounds.midX, r.minX + 12), r.maxX - 12)

        let body = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
        let tailPath = NSBezierPath()
        tailPath.move(to: NSPoint(x: cx - 6, y: r.minY + 1))
        tailPath.line(to: NSPoint(x: cx, y: r.minY - tail + 1))
        tailPath.line(to: NSPoint(x: cx + 6, y: r.minY + 1))
        tailPath.close()

        BubbleView.paper.setFill(); BubbleView.ink.setStroke()
        body.lineWidth = 2; tailPath.lineWidth = 2
        body.fill(); body.stroke()
        tailPath.fill(); tailPath.stroke()
        NSRect(x: cx - 5, y: r.minY, width: 10, height: 3).fill()  // hide seam

        var textX = r.minX + pad
        if !b.images.isEmpty {
            let i = Int(CACurrentMediaTime() / 0.35) % b.images.count
            NSGraphicsContext.current?.imageInterpolation = .none
            b.images[i].draw(in: NSRect(x: r.minX + pad, y: r.minY + (r.height - 48) / 2, width: 48, height: 48))
            textX += 54
        }
        if !b.text.isEmpty {
            let ts = (b.text as NSString).boundingRect(with: NSSize(width: 170, height: 200),
                                                       options: [.usesLineFragmentOrigin], attributes: attrs).size
            (b.text as NSString).draw(with: NSRect(x: textX, y: r.minY + (r.height - ts.height) / 2,
                                                   width: 170, height: ts.height + 2),
                                      options: [.usesLineFragmentOrigin], attributes: attrs)
        }
    }
}

final class RootView: NSView {
    weak var pet: Pet?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { MainActor.assumeIsolated { pet?.mouseDown() } }
    override func mouseDragged(with event: NSEvent) { MainActor.assumeIsolated { pet?.mouseDragged() } }
    override func mouseUp(with event: NSEvent) { MainActor.assumeIsolated { pet?.mouseUp() } }
    override func rightMouseDown(with event: NSEvent) {
        MainActor.assumeIsolated {
            pet?.onRightClick?()
        }
    }
}

// MARK: - World

struct Win {
    let id: CGWindowID
    let pid: pid_t
    let owner: String
    let frame: CGRect   // Cocoa coords (origin bottom-left of primary screen)
    let cg: CGRect      // CoreGraphics coords (origin top-left)
}

struct Surface {
    var top: CGFloat
    var id: CGWindowID?
    var minX: CGFloat
    var maxX: CGFloat
}

enum Mode { case idle, sit, lookBack, walk, chase, petted, happy, sleep, held, bark, dig, eat, sniff, sniffAir }

// MARK: - Goldie

@MainActor final class Pet: NSObject {
    let sprites: Sprites
    let panel: PetPanel
    let root = RootView()
    let spriteView = SpriteView()
    let bubbleView = BubbleView()
    var onRightClick: (() -> Void)?
    var hidden = false

    var scale: CGFloat
    let gravity: CGFloat = 0.9

    // body
    var x: CGFloat = 0, y: CGFloat = 0          // feet, global Cocoa coords
    var vx: CGFloat = 0, vy: CGFloat = 0
    var grounded = false
    var standingOn: CGWindowID?
    var standingOnMinX: CGFloat = 0
    var airPeakY: CGFloat = 0
    var thrown = false
    var facingRight = true
    var faceFront = false

    // mind
    var mode: Mode = .idle { didSet { if mode != oldValue { onDone = nil } } }
    var onDone: (() -> Void)?        // runs when a timed activity (dig, eat, …) finishes
    var napping = false              // a nap she chose (wakes on her own) vs. sleeping because you left
    var sleepStart: Double = 0
    var digStyle = 0                 // 0/1 side, 2 front, 3 back
    var eatStyle = 0
    var lastHungryNag: Double = 0
    var modeUntil: Double = 0
    var walkTarget: CGFloat = 0
    var pendingJump: CGWindowID?
    var chaseUntil: Double = 0
    var chaseNear = false
    var lastChaseEnd: Double = 0
    var stay = false
    var muted = false
    var lastReactionAt: Double = -100
    var lastJumpReactionAt: Double = -100
    var clickTimes: [Double] = []

    // senses
    var windows: [Win] = []
    var dock: CGRect?                // the Dock's area while it's showing (Cocoa coords), nil when hidden
    var onDock = false               // she's standing on top of it
    var dockLanding = false          // she's mid-jump onto it
    var lastMouse = NSPoint.zero
    var lastMouseMove: Double = 0
    var mouseSpeed: CGFloat = 0
    var overTime: Double = 0
    var lastOverAt: Double = 0
    var pasteboardCount = NSPasteboard.general.changeCount

    // dragging
    var pressing = false
    var didDrag = false
    var dragStart = NSPoint.zero
    var grabOffset = NSPoint.zero
    var dragSamples: [(t: Double, p: NSPoint)] = []

    // misc
    var anim: Anim = .standFront
    var animStart: Double = 0
    var tickCount = 0
    var lastTick: Double = 0
    var later: [(t: Double, f: () -> Void)] = []
    var timer: Timer?

    var now: Double { CACurrentMediaTime() }

    init(sprites: Sprites, scale: CGFloat) {
        self.sprites = sprites
        self.scale = scale
        panel = PetPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 240),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        root.pet = self
        root.wantsLayer = true
        root.addSubview(bubbleView)
        root.addSubview(spriteView)
        panel.contentView = root
        applyScale()
    }

    func start() {
        let scr = NSScreen.main ?? NSScreen.screens[0]
        x = scr.visibleFrame.midX
        y = scr.visibleFrame.maxY - 40 * scale
        airPeakY = y
        grounded = false
        refreshWindows()
        layout()
        panel.orderFrontRegardless()
        let t = Timer(timeInterval: 1.0 / 60.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
        lastHungryNag = now - 540      // first "I'm hungry" (if she is) about a minute in
        doLater(1.0) { [weak self] in
            guard let self else { return }
            self.say("woof! hi!", dur: 3)
        }
    }

    // MARK: loop

    @objc func tick() {
        guard !hidden else { return }
        let t = now
        let dt = lastTick == 0 ? 1.0 / 60 : min(0.1, t - lastTick)
        lastTick = t
        tickCount += 1

        if tickCount % (standingOn != nil ? 2 : 4) == 0 { refreshWindows() }
        runLater(t)
        trackMouse(t, dt)
        if tickCount % 60 == 0 { slowChecks(t) }

        if mode != .held {
            if grounded { groundedStep(t) } else { airStep() }
        }
        if let b = bubbleView.bubble, !b.sticky, t > b.until { bubbleView.bubble = nil }
        updateAnim(t)
        layout()
    }

    func doLater(_ s: Double, _ f: @escaping () -> Void) { later.append((now + s, f)) }

    func runLater(_ t: Double) {
        guard !later.isEmpty else { return }
        let due = later.filter { $0.t <= t }
        later.removeAll { $0.t <= t }
        due.forEach { $0.f() }
    }

    // MARK: world model

    func refreshWindows() {
        let mainH = NSScreen.screens.first?.frame.maxY ?? 0
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        var out: [Win] = []
        let dockShowing = DockInfo.isShowing(info)
        for d in info {
            guard (d[kCGWindowLayer as String] as? Int ?? 1) == 0 else { continue }
            let pid = pid_t(d[kCGWindowOwnerPID as String] as? Int ?? 0)
            if pid == me { continue }
            if let a = d[kCGWindowAlpha as String] as? Double, a < 0.1 { continue }
            guard let bd = d[kCGWindowBounds as String] as? NSDictionary,
                  let cg = CGRect(dictionaryRepresentation: bd as CFDictionary),
                  cg.width >= 120, cg.height >= 60 else { continue }
            let id = CGWindowID(d[kCGWindowNumber as String] as? Int ?? 0)
            let owner = d[kCGWindowOwnerName as String] as? String ?? ""
            let cocoa = CGRect(x: cg.minX, y: mainH - cg.maxY, width: cg.width, height: cg.height)
            out.append(Win(id: id, pid: pid, owner: owner, frame: cocoa, cg: cg))
        }
        windows = out
        updateDock(showing: dockShowing)

        // Ride along on the window she's standing on.
        guard grounded, mode != .held, let id = standingOn else { return }
        if let i = windows.firstIndex(where: { $0.id == id }) {
            let w = windows[i]
            x += w.frame.minX - standingOnMinX
            standingOnMinX = w.frame.minX
            if isPlatform(i, x) {
                if w.frame.maxY - y < -60 { fall() } else { y = w.frame.maxY }
            } else {
                fall()
            }
        } else {
            fall()
            if Double.random(in: 0..<1) < 0.5 { say(["whoa!", "hey, where'd it go?", "eep!"].randomElement()!, dur: 1.5) }
        }
    }

    /// Called whenever the window list is refreshed. Tracks whether the Dock is showing and,
    /// when it pops up, sends her over to it (the hop itself happens in groundedStep).
    func updateDock(showing: Bool) {
        if tickCount % 120 == 0 { DockInfo.reloadPrefs() }
        guard showing else {
            if dock != nil {
                dock = nil
                if onDock, grounded, Double.random(in: 0..<1) < 0.5 { say(["whoa!", "hey, where'd it go?"].randomElement()!, dur: 1.4) }
            }
            return
        }
        guard dock == nil else { return }
        // The Dock just appeared: it's on the screen that reserves space for it (Dock always shown),
        // otherwise on the screen where the pointer is (that's where an auto-hiding Dock pops up).
        let host = NSScreen.screens.first(where: { $0.visibleFrame.minY - $0.frame.minY > 4 })
                   ?? screen(containing: NSEvent.mouseLocation)
        guard let d = DockInfo.frame(on: host) else { return }   // Dock on the side: ignore
        dock = d
        // Already right underneath it? groundedStep will hop her up. Otherwise maybe trot over.
        let busy: [Mode] = [.held, .sleep, .eat, .dig, .petted, .chase]
        if grounded, standingOn == nil, !stay, !busy.contains(mode), d.maxY - y > 4,
           host.frame.contains(NSPoint(x: x, y: y + 1)), x < d.minX + 12 || x > d.maxX - 12,
           Double.random(in: 0..<1) < 0.7 {
            walk(to: min(max(x, d.minX + 40), d.maxX - 40))
            if Double.random(in: 0..<1) < 0.5 { say(["ooh, the dock!", "wait for me!"].randomElement()!, dur: 1.6) }
        }
    }

    /// Jump from the floor up onto the Dock.
    func hopOntoDock(_ d: CGRect) {
        let h = d.maxY - y
        grounded = false
        standingOn = nil
        vy = sqrt(2 * gravity * (h + 18 * scale / 3))
        vx = 0
        airPeakY = y
        pendingJump = nil
        dockLanding = true
        mode = .idle
        modeUntil = .infinity
    }

    func screen(for x: CGFloat) -> NSScreen {
        let screens = NSScreen.screens
        if let s = screens.first(where: { x >= $0.frame.minX && x < $0.frame.maxX }) { return s }
        return screens.min(by: { abs($0.frame.midX - x) < abs($1.frame.midX - x) }) ?? NSScreen.main!
    }

    func screen(containing p: NSPoint) -> NSScreen {
        NSScreen.screens.first(where: { NSMouseInRect(p, $0.frame, false) }) ?? screen(for: p.x)
    }

    /// Is the top edge of window i a place she can stand at x? (visible, not under another window, not a maximized window)
    func isPlatform(_ i: Int, _ x: CGFloat) -> Bool {
        let w = windows[i]
        guard x >= w.frame.minX + 6, x <= w.frame.maxX - 6 else { return false }
        let vis = screen(for: x).visibleFrame
        guard w.frame.maxY <= vis.maxY - 8, w.frame.maxY > vis.minY + 20 else { return false }
        let p = CGPoint(x: x, y: w.cg.minY + 4)
        for j in 0..<i where windows[j].cg.contains(p) { return false }
        return true
    }

    func surfaces(at x: CGFloat) -> [Surface] {
        let s = screen(for: x)
        var floorY = s.visibleFrame.minY
        if let d = dock, onDock || !grounded, s.frame.intersects(d), x >= d.minX + 6, x <= d.maxX - 6 {
            floorY = max(floorY, d.maxY)
        }
        var out = [Surface(top: floorY, id: nil, minX: s.frame.minX, maxX: s.frame.maxX)]
        for (i, w) in windows.enumerated() where isPlatform(i, x) {
            out.append(Surface(top: w.frame.maxY, id: w.id, minX: w.frame.minX, maxX: w.frame.maxX))
        }
        return out
    }

    func support(at x: CGFloat, y: CGFloat) -> Surface? {
        surfaces(at: x).filter { abs($0.top - y) <= 2.5 }.max { $0.top < $1.top }
    }

    func landing(at x: CGFloat, from oldY: CGFloat, to newY: CGFloat) -> Surface? {
        surfaces(at: x)
            .filter { ($0.id == nil && $0.top >= newY) || ($0.top <= oldY + 0.5 && $0.top >= newY) }
            .max { $0.top < $1.top }
    }

    var worldMinX: CGFloat { NSScreen.screens.map(\.frame.minX).min() ?? 0 }
    var worldMaxX: CGFloat { NSScreen.screens.map(\.frame.maxX).max() ?? 1000 }

    func clampWalls(bounce: Bool) {
        let half = 12 * scale
        if x < worldMinX + half { x = worldMinX + half; if bounce { vx = -vx * 0.5 } }
        if x > worldMaxX - half { x = worldMaxX - half; if bounce { vx = -vx * 0.5 } }
    }

    // MARK: physics

    func groundedStep(_ t: Double) {
        // The Dock is up and she's on the floor right below it: hop on.
        if let d = dock, !onDock, standingOn == nil, !stay, x >= d.minX + 10, x <= d.maxX - 10,
           y < d.maxY - 1, d.maxY - y < 240, ![.held, .sleep, .eat, .dig, .petted].contains(mode) {
            hopOntoDock(d)
            return
        }
        if let s = support(at: x, y: y) {
            y = s.top
            if s.id != standingOn { standingOn = s.id; standingOnMinX = s.minX }
        } else {
            fall()
            return
        }
        brain(t)
    }

    func fall() {
        grounded = false
        standingOn = nil
        vy = 0
        airPeakY = y
        if mode == .walk || mode == .chase || mode == .sniff { vx = (facingRight ? 1 : -1) * walkSpeed } else { vx = 0 }
    }

    func airStep() {
        vy = max(vy - gravity, -40)
        let oldY = y
        x += vx
        y += vy
        airPeakY = max(airPeakY, y)
        clampWalls(bounce: true)
        if vy <= 0, let s = landing(at: x, from: oldY, to: y) { land(s) }
    }

    func land(_ s: Surface) {
        let drop = airPeakY - s.top
        y = s.top; vx = 0; vy = 0
        grounded = true
        standingOn = s.id
        standingOnMinX = s.minX
        let jumpedTo = pendingJump
        if let d = dock, s.id == nil, abs(s.top - d.maxY) < 1.5 { onDock = true } else { onDock = false }
        if dockLanding {
            dockLanding = false
            if onDock {
                thrown = false
                faceFront = true
                setMode(.sit, Double.random(in: 4...8))
                if Double.random(in: 0..<1) < 0.7 {
                    say(["comfy up here", "*hops on the dock*", "I'll guard your apps", "nice view!"].randomElement()!, dur: 2)
                }
                return
            }
        }
        if mode != .walk && mode != .chase { pendingJump = nil }

        if thrown {
            thrown = false
            say(["wheee!", "again! again!", "zoom!", "I can fly!"].randomElement()!, dur: 2)
            setMode(.happy, 1.4)
        } else if drop > 350 {
            say(["oof!", "*thud*", "ow… I'm ok!"].randomElement()!, dur: 1.6)
            setMode(.sit, 1.8)
        } else if let j = jumpedTo, j == s.id, mode != .walk {
            if Double.random(in: 0..<1) < 0.35 { say(["made it!", "nice view up here", "hup!"].randomElement()!, dur: 1.8) }
            setMode(.idle, Double.random(in: 1...2.5))
        } else if [.walk, .chase, .sniff, .happy, .sit].contains(mode) {
            // keep doing what she was doing
        } else {
            setMode(.idle, Double.random(in: 0.5...1.5))
        }
    }

    func hop(_ strength: CGFloat = 6) {
        guard grounded else { return }
        grounded = false
        standingOn = nil
        vy = strength * max(1, scale / 3)
        vx = 0
        airPeakY = y
    }

    // MARK: behaviour

    func setMode(_ m: Mode, _ dur: Double) {
        if mode == .chase && m != .chase { lastChaseEnd = now }
        mode = m
        modeUntil = now + dur
        onDone = nil
    }

    /// A timed activity; `then` runs when it finishes (unless something interrupts her first).
    func activity(_ m: Mode, _ dur: Double, then: (() -> Void)? = nil) {
        if mode == .chase && m != .chase { lastChaseEnd = now }
        mode = m
        modeUntil = now + dur
        onDone = then
    }

    var walkSpeed: CGFloat {
        switch mode {
        case .chase: return 3.6 * scale / 3
        case .sniff: return 0.6 * scale / 3
        default: return 1.4 * scale / 3
        }
    }

    func brain(_ t: Double) {
        switch mode {
        case .held:
            return
        case .walk, .chase, .sniff:
            stepWalk(t)
        case .sleep:
            if napping {
                if t >= modeUntil { wakeFromNap() }
            } else if idleSeconds() < 1.0 {
                wake()
            }
        case .petted:
            if t - lastOverAt < 0.2, var b = bubbleView.bubble { b.until = t + 1; bubbleView.bubble = b }
            if t - lastOverAt > 1.2 {
                setMode(.happy, 1.2)
                if Double.random(in: 0..<1) < 0.4 { say(["more pets?", "*happy sigh*", "best human"].randomElement()!, dur: 2) }
            }
        default:
            guard t >= modeUntil else { return }
            if let f = onDone {
                onDone = nil
                f()
                if modeUntil > t { return }
            }
            if stay {
                faceFront = true
                setMode(.sit, .infinity)
            } else {
                decide()
            }
        }
    }

    func stepWalk(_ t: Double) {
        chaseNear = false
        if mode == .chase {
            let m = NSEvent.mouseLocation
            walkTarget = m.x
            if t > chaseUntil {
                setMode(.sit, 2.5)
                say(["huff… huff…", "too fast!", "I'll get it next time"].randomElement()!, dur: 2)
                return
            }
            if abs(m.x - x) < 22 * scale / 3 {
                chaseNear = true
                facingRight = m.x >= x
                if t - lastMouseMove > 0.8 {
                    faceFront = true
                    setMode(.sit, 3)
                    if Double.random(in: 0..<1) < 0.5 { say(["got it!", "*sniffs cursor*", "is that a treat?"].randomElement()!, dur: 2) }
                }
                return
            }
        }
        let speed = walkSpeed
        let dx = walkTarget - x
        if abs(dx) <= speed {
            x = walkTarget
            arrived()
            return
        }
        facingRight = dx > 0
        let before = x
        x += dx > 0 ? speed : -speed
        clampWalls(bounce: false)
        if x == before { arrived() }   // bumped into the edge of the world
    }

    func arrived() {
        if mode == .sniff {
            let f = onDone
            setMode(.idle, 1)
            f?()
            return
        }
        if let id = pendingJump, let i = windows.firstIndex(where: { $0.id == id }), isPlatform(i, x) {
            let h = windows[i].frame.maxY - y
            if h > 10 {
                vy = sqrt(2 * gravity * (h + 26 * scale / 3))
                vx = 0
                grounded = false
                standingOn = nil
                airPeakY = y
                mode = .idle
                modeUntil = .infinity
                return
            }
        }
        pendingJump = nil
        faceFront = false
        setMode(.idle, Double.random(in: 1...3))
    }

    func walk(to target: CGFloat) {
        walkTarget = min(max(target, worldMinX + 12 * scale), worldMaxX - 12 * scale)
        faceFront = false
        mode = .walk
        modeUntil = .infinity
    }

    func decide() {
        let r = Double.random(in: 0..<1)
        let cur = support(at: x, y: y)
        if r < 0.28 {
            randomWalk(cur)
        } else if r < 0.40 {
            faceFront = Bool.random()
            setMode(.idle, Double.random(in: 2...5))
        } else if r < 0.53 {
            faceFront = Double.random(in: 0..<1) < 0.4
            setMode(.sit, Double.random(in: 4...10))
            if Double.random(in: 0..<1) < 0.12 { muse() }
        } else if r < 0.58 {
            setMode(.lookBack, Double.random(in: 2...4))
            if Double.random(in: 0..<1) < 0.3 { say(["nice wallpaper", "what's back there?", "*stares at the void*"].randomElement()!, dur: 2.2) }
        } else if r < 0.69 {
            if !goToRandomWindow() { randomWalk(cur) }
        } else if r < 0.79 {
            sniffAround(cur)
        } else if r < 0.84 {
            dig()
        } else if r < 0.87 {
            sniffAir(["*sniff sniff*", "what's that smell?", "something smells good…"].randomElement()!)
        } else if r < 0.90 {
            bark(nil, ["*barks at nothing*", "woof?", "…did you hear that?"].randomElement()!)
        } else if r < 0.93, isNight || Double.random(in: 0..<1) < 0.4 {
            nap(isNight ? "it's late… z z z" : "quick nap… z z z")
        } else if let c = cur, c.id != nil {
            walk(to: Bool.random() ? c.minX - 20 : c.maxX + 20)   // hop down
        } else {
            setMode(.sit, 4)
            muse()
        }
    }

    func randomWalk(_ cur: Surface?) {
        var lo: CGFloat, hi: CGFloat
        if let c = cur, c.id != nil {
            lo = c.minX + 16; hi = c.maxX - 16
        } else {
            let f = screen(for: x).frame
            lo = f.minX + 30; hi = f.maxX - 30
        }
        if hi <= lo { setMode(.idle, 2); return }
        let dist = CGFloat.random(in: 80...450) * (Bool.random() ? 1 : -1)
        walk(to: min(max(x + dist, lo), hi))
    }

    @discardableResult
    func goToWindow(_ i: Int) -> Bool {
        let w = windows[i]
        guard w.frame.maxY > y + 40 else { return false }
        for _ in 0..<8 {
            let lo = w.frame.minX + 24, hi = w.frame.maxX - 24
            guard hi > lo else { return false }
            let tx = CGFloat.random(in: lo...hi)
            if isPlatform(i, tx) {
                pendingJump = w.id
                walk(to: tx)
                return true
            }
        }
        return false
    }

    func goToRandomWindow() -> Bool {
        let candidates = windows.indices.filter { windows[$0].frame.maxY > y + 40 }.shuffled()
        for i in candidates.prefix(4) where goToWindow(i) { return true }
        return false
    }

    // MARK: activities

    var isNight: Bool {
        let h = Calendar.current.component(.hour, from: Date())
        return h >= 23 || h < 6
    }

    var lastFed: Date {
        get { UserDefaults.standard.object(forKey: "lastFed") as? Date ?? Date(timeIntervalSinceNow: -2 * 3600) }
        set { UserDefaults.standard.set(newValue, forKey: "lastFed") }
    }

    /// Hungry 4 hours after her last meal.
    var isHungry: Bool { Date().timeIntervalSince(lastFed) > 4 * 3600 }

    /// Bark toward an x position (or at you, face-on). Quietly at night.
    func bark(_ towardX: CGFloat? = nil, _ line: String? = nil, front: Bool = false, dur: Double = 1.4) {
        guard grounded, mode != .held else { return }
        if front {
            faceFront = true
        } else if let tx = towardX {
            facingRight = tx > x
            faceFront = abs(tx - x) < 30
        } else {
            faceFront = Bool.random()
        }
        let lines = isNight ? ["(whisper woof)", "*quiet boof*"] : ["woof!", "WOOF!", "bork bork!", "arf arf!", "ruff!"]
        say(line ?? lines.randomElement()!, dur: 1.8)
        activity(.bark, dur)
    }

    func dig(_ intro: String? = nil, then: (() -> Void)? = nil) {
        guard grounded, mode != .held else { return }
        digStyle = Int.random(in: 0..<4)
        faceFront = false
        let onWindow = standingOn != nil
        let lines = onWindow ? ["digging for tabs…", "is there treasure in this window?"]
                             : ["dig dig dig!", "something's buried here…", "digging for treasure!"]
        say(intro ?? lines.randomElement()!, dur: 2)
        activity(.dig, Double.random(in: 3.2...4.6), then: then ?? { [weak self] in self?.digResult() })
    }

    func digResult() {
        let finds = ["found a bone! 🦴", "found… a pixel?", "a lost semicolon ;", "buried treasure!! (a sock)",
                     "nothing. hmm.", "found an old cursor!", "a ball!! oh wait, a rock"]
        say(finds.randomElement()!, dur: 2.4)
        faceFront = true
        setMode(.happy, 1.4)
    }

    func sniffAround(_ cur: Surface?) {
        var lo: CGFloat, hi: CGFloat
        if let c = cur, c.id != nil { lo = c.minX + 16; hi = c.maxX - 16 }
        else { let f = screen(for: x).frame; lo = f.minX + 30; hi = f.maxX - 30 }
        guard hi > lo else { setMode(.idle, 2); return }
        let dist = CGFloat.random(in: 60...220) * (Bool.random() ? 1 : -1)
        walkTarget = min(max(x + dist, lo), hi)
        faceFront = false
        if Double.random(in: 0..<1) < 0.6 {
            say(["sniff sniff…", "smells like… cookies?", "*nose to the ground*", "I smell something!"].randomElement()!, dur: 2)
        }
        mode = .sniff
        modeUntil = .infinity
        onDone = { [weak self] in
            guard let self else { return }
            let r = Double.random(in: 0..<1)
            if r < 0.35 { self.dig("found the spot!") }
            else if r < 0.5 { self.bark(nil, "I knew it!") }
            else { self.setMode(.idle, 1.5) }
        }
    }

    func sniffAir(_ line: String? = nil, dur: Double = 2.4, then: (() -> Void)? = nil) {
        guard grounded, mode != .held else { return }
        if let line { say(line, dur: 2) }
        activity(.sniffAir, dur, then: then)
    }

    func feed() {
        if hidden { setHidden(false) }
        guard grounded, mode != .held else {
            doLater(0.8) { [weak self] in self?.feed() }
            return
        }
        napping = false
        let wasHungry = isHungry
        let full = Date().timeIntervalSince(lastFed) < 20 * 60
        lastFed = Date()
        eatStyle = Int.random(in: 0..<4)
        faceFront = false
        pendingJump = nil
        say(full ? "I'm full… but ok!" : (wasHungry ? "FOOD!! thank you!!" : "snack time!"), dur: 1.8)
        activity(.eat, full ? 2.6 : 5.2) { [weak self] in
            guard let self else { return }
            self.say(["*licks bowl*", "thank you!! ♥", "best meal ever", "*happy burp*"].randomElement()!, dur: 2.2)
            self.faceFront = true
            self.setMode(.happy, 1.4)
            self.hop()
            if Double.random(in: 0..<1) < 0.3 {
                self.doLater(3) { [weak self] in
                    guard let self, [.idle, .happy, .sit].contains(self.mode) else { return }
                    self.nap("food coma… z z z")
                }
            }
        }
        doLater(1.9) { [weak self] in
            if self?.mode == .eat { self?.say(["nom nom nom", "*crunch crunch*", "mmm!"].randomElement()!, dur: 2) }
        }
    }

    func nap(_ line: String = "z z z…", dur: Double = Double.random(in: 25...50)) {
        guard grounded, ![.held, .chase, .eat].contains(mode) else { return }
        pendingJump = nil
        sleepStart = now
        activity(.sleep, dur)
        napping = true
        say(line, dur: 0, sticky: true)
    }

    func wakeFromNap() {
        napping = false
        bubbleView.bubble = nil
        setMode(.happy, 1.2)
        say(["*streeetch*", "*yawn* good nap", "what did I miss?"].randomElement()!, dur: 2)
    }

    func toggleNap() {
        if hidden { setHidden(false) }
        if mode == .sleep {
            if napping { wakeFromNap() } else { wake() }
        } else {
            nap("night night… z z z", dur: 120)
        }
    }

    func muse() {
        let hour = Calendar.current.component(.hour, from: Date())
        var lines = ["*wag wag*", "I love it here", "smells like pixels", "is it treat o'clock?", "*yawn*"]
        if hour >= 23 || hour < 5 { lines += ["it's late… bedtime?", "*sleepy blink*"] }
        if hour >= 6 && hour < 10 { lines += ["morning walk?", "good morning!"] }
        if hour >= 12 && hour < 14 { lines += ["lunch? share?"] }
        say(lines.randomElement()!, dur: 2.4)
    }

    // MARK: sleep

    func idleSeconds() -> Double {
        guard let any = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
    }

    func goSleep() {
        napping = false
        sleepStart = now
        mode = .sleep
        modeUntil = .infinity
        say("z z z…", dur: 0, sticky: true)
    }

    func wake() {
        napping = false
        bubbleView.bubble = nil
        setMode(.happy, 1.5)
        say(["you're back!", "*yaaawn*", "oh! hi!"].randomElement()!, dur: 2)
        hop()
    }

    func slowChecks(_ t: Double) {
        if grounded, [.idle, .sit, .lookBack, .walk, .sniff].contains(mode), pendingJump == nil, idleSeconds() > 120 {
            goSleep()
        }
        if isHungry, t - lastHungryNag > 600, [.idle, .sit, .lookBack].contains(mode), canReact(t, gap: 10) {
            lastHungryNag = t
            let h = Calendar.current.component(.hour, from: Date())
            var lines = ["I'm hungry…", "*tummy rumbles*", "is there food in the menu bar?", "snack? pleeease?"]
            if (6..<10).contains(h) { lines.append("breakfast time?") }
            if (12..<14).contains(h) { lines.append("lunch? share?") }
            if (17..<20).contains(h) { lines.append("dinner time?") }
            sniffAir(lines.randomElement()!)
        }
        let c = NSPasteboard.general.changeCount
        if c != pasteboardCount {
            pasteboardCount = c
            if Double.random(in: 0..<1) < 0.25, canReact(t, gap: 5) {
                say(["fetch! 🦴", "ooh, you copied something!", "I'll hold that for you"].randomElement()!, dur: 2.2)
                setMode(.happy, 1)
            }
        }
    }

    func canReact(_ t: Double, gap: Double) -> Bool {
        guard grounded, ![.held, .sleep, .petted, .eat].contains(mode), t - lastReactionAt > gap else { return false }
        lastReactionAt = t
        return true
    }

    // MARK: speech

    func say(_ text: String, dur: Double = 2.2, sticky: Bool = false) {
        guard !muted, !hidden else { return }
        bubbleView.bubble = Bubble(text: text, images: [], until: now + dur, sticky: sticky)
    }

    // MARK: mouse

    func hitRect() -> NSRect {
        NSRect(x: x - 12 * scale, y: y, width: 24 * scale, height: 28 * scale)
    }

    func bubbleGlobalRect() -> NSRect {
        guard bubbleView.bubble != nil else { return .zero }
        return bubbleView.bubbleRect().offsetBy(dx: panel.frame.minX + bubbleView.frame.minX,
                                                dy: panel.frame.minY + bubbleView.frame.minY)
    }

    func trackMouse(_ t: Double, _ dt: Double) {
        let m = NSEvent.mouseLocation
        let d = hypot(m.x - lastMouse.x, m.y - lastMouse.y)
        mouseSpeed = mouseSpeed * 0.8 + d * 0.2
        if d > 0.5 { lastMouseMove = t }
        lastMouse = m

        let over = hitRect().contains(m)
        let wantMouse = over || bubbleGlobalRect().contains(m) || pressing
        if panel.ignoresMouseEvents == wantMouse { panel.ignoresMouseEvents = !wantMouse }

        guard mode != .held, grounded else { overTime = 0; return }

        // petting = resting the cursor on her
        if over { overTime += dt; lastOverAt = t } else { overTime = 0 }
        if over, overTime > 0.5, mode == .sleep, !pressing, bubbleView.bubble?.text != "z z ♥" {
            say("z z ♥", dur: 0, sticky: true)          // sleepy pets don't wake her
        }
        if over, overTime > 0.5, ![.petted, .sleep, .eat].contains(mode), !pressing {
            mode = .petted
            modeUntil = .infinity
            faceFront = true
            pendingJump = nil
            say(["♥", "♥ ♥", "*happy wiggle* ♥"].randomElement()!, dur: 1)
        }

        // a fast cursor nearby is irresistible
        if !stay, ![.chase, .petted, .sleep, .held, .eat].contains(mode), pendingJump == nil, !over,
           t - lastChaseEnd > 8, mouseSpeed > 18,
           abs(m.y - (y + 16 * scale)) < 220, abs(m.x - x) < 420 {
            mode = .chase
            modeUntil = .infinity
            chaseUntil = t + 7
            if Double.random(in: 0..<1) < 0.5 { say(["!", "ooh!", "gonna get it!", "squirrel?!"].randomElement()!, dur: 1.4) }
        }

        // keep an eye on the cursor while resting
        if (mode == .idle || mode == .sit), t - lastMouseMove < 1.5 {
            if abs(m.x - x) < 50 * scale / 3 && m.y > y { faceFront = true }
            else if abs(m.x - x) > 30 { facingRight = m.x > x; faceFront = false }
        }
    }

    func mouseDown() {
        let m = NSEvent.mouseLocation
        if bubbleGlobalRect().contains(m) && !hitRect().contains(m) {
            bubbleView.bubble = nil
            return
        }
        pressing = true
        didDrag = false
        dragStart = m
        grabOffset = NSPoint(x: x - m.x, y: y - m.y)
        dragSamples = [(now, m)]
    }

    func mouseDragged() {
        guard pressing else { return }
        let m = NSEvent.mouseLocation
        if !didDrag, hypot(m.x - dragStart.x, m.y - dragStart.y) > 4 {
            didDrag = true
            mode = .held
            modeUntil = .infinity
            grounded = false
            standingOn = nil
            pendingJump = nil
            vx = 0; vy = 0
            if Double.random(in: 0..<1) < 0.6 { say(["hey!", "wheee", "where are we going?", "up up!"].randomElement()!, dur: 1.5) }
        }
        guard didDrag else { return }
        x = m.x + grabOffset.x
        y = m.y + grabOffset.y
        let t = now
        dragSamples.append((t, m))
        dragSamples.removeAll { t - $0.t > 0.12 }
    }

    func mouseUp() {
        guard pressing else { return }
        pressing = false
        if didDrag {
            vx = 0; vy = 0
            if let first = dragSamples.first, let last = dragSamples.last, last.t - first.t > 0.01 {
                let span = CGFloat(last.t - first.t) * 60
                vx = (last.p.x - first.p.x) / span
                vy = (last.p.y - first.p.y) / span
            }
            vx = min(max(vx, -30), 30)
            vy = min(max(vy, -30), 30)
            thrown = hypot(vx, vy) > 8
            mode = .idle
            modeUntil = .infinity
            grounded = false
            airPeakY = y
        } else {
            clicked()
        }
    }

    func clicked() {
        let t = now
        clickTimes.append(t)
        clickTimes.removeAll { t - $0 > 2 }
        if mode == .sleep {
            if napping {
                napping = false
                bubbleView.bubble = nil
                setMode(.happy, 1.2)
                say(["huh? oh, hi!", "*sleepy blink*", "five more minutes…"].randomElement()!, dur: 2)
            } else {
                wake()
            }
            return
        }
        if mode == .eat {
            say(["*nom* hi! *nom*", "busy eating!", "mine!"].randomElement()!, dur: 1.6)
            return
        }
        if clickTimes.count >= 5 {
            clickTimes.removeAll()
            bark(nil, "ok ok I'm here!!", front: true)
            return
        }
        if Double.random(in: 0..<1) < 0.45 {
            bark(nil, ["woof!", "bork!", "arf!", "ruff ruff!"].randomElement()!, front: true)
            return
        }
        say(["hi!!", "*wags*", "play with me?", "*boop*"].randomElement()!, dur: 2.2)
        faceFront = true
        setMode(.happy, 1.3)
        hop()
    }

    // MARK: system reactions

    @objc func appActivated(_ n: Notification) {
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let name = app.localizedName ?? "that"
        let pid = app.processIdentifier
        doLater(0.35) { [weak self] in self?.reactToApp(name: name, pid: pid) }
    }

    func reactToApp(name: String, pid: pid_t) {
        let t = now
        guard mode != .chase, pendingJump == nil, canReact(t, gap: 6) else { return }
        refreshWindows()
        let line = appLine(name)
        if let i = windows.firstIndex(where: { $0.pid == pid }) {
            let w = windows[i]
            facingRight = w.frame.midX > x
            faceFront = false
            if !stay, t - lastJumpReactionAt > 25, Double.random(in: 0..<1) < 0.4, goToWindow(i) {
                lastJumpReactionAt = t
                say(line, dur: 2.2)
                return
            }
            if Double.random(in: 0..<1) < 0.25 {
                bark(w.frame.midX, line)
                return
            }
        }
        if Double.random(in: 0..<1) < 0.6 { say(line, dur: 2.4) }
        if !stay { setMode(.idle, 2) }
    }

    func appLine(_ name: String) -> String {
        let n = name.lowercased()
        let table: [(String, [String])] = [
            ("music", ["♪ ♫ dance time!", "is this a bop?"]),
            ("spotify", ["♪ ♫ dance time!", "play the dog song"]),
            ("terminal", ["ooh, hacker mode", "type type type"]),
            ("iterm", ["ooh, hacker mode", "type type type"]),
            ("mail", ["mail! is it for me?", "any treats in there?"]),
            ("outlook", ["mail! is it for me?"]),
            ("safari", ["squirrel videos?", "let's surf!"]),
            ("chrome", ["squirrel videos?", "so many tabs…"]),
            ("firefox", ["a fox?! where?"]),
            ("finder", ["sniff sniff…", "so many folders"]),
            ("messages", ["who is it??", "tell them I said woof"]),
            ("discord", ["friends!", "say woof for me"]),
            ("slack", ["work stuff…", "say hi from me"]),
            ("calendar", ["is it walk time?", "put 'pet Goldie' in there"]),
            ("xcode", ["good luck!", "I believe in you"]),
            ("code", ["coding? I'll supervise", "no bugs! (except fun ones)"]),
            ("photoshop", ["draw me!", "paint a squirrel"]),
            ("aseprite", ["draw me next!", "pixel friends!"]),
            ("procreate", ["draw me!"]),
            ("krita", ["draw me!", "art time!"]),
            ("clip studio", ["draw me!", "art time!"]),
            ("blender", ["3D me next?"]),
            ("photos", ["pics!", "any of me?"]),
            ("preview", ["what are we looking at?"]),
            ("notes", ["write about me?"]),
            ("word", ["write about me?"]),
            ("pages", ["write about me?"]),
            ("claude", ["say hi to Claude for me!"]),
            ("system settings", ["don't change me!"]),
            ("facetime", ["can I say hi?"]),
            ("zoom", ["meeting! I'll be quiet", "shh…"]),
            ("teams", ["meeting! I'll be quiet"]),
            ("steam", ["games!! can I play?"]),
            ("minecraft", ["can we tame a wolf?"]),
            ("app store", ["shopping?", "buy me a ball"]),
        ]
        for (k, v) in table where n.contains(k) { return v.randomElement()! }
        return ["!", "what's \(name)?", "ooh, \(name)", "*sniff*"].randomElement()!
    }

    @objc func appTerminated(_ n: Notification) {
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let name = app.localizedName, Double.random(in: 0..<1) < 0.25, canReact(now, gap: 6) else { return }
        say("bye, \(name)!", dur: 1.8)
    }

    @objc func systemWoke(_ n: Notification) {
        doLater(1.5) { [weak self] in
            guard let self else { return }
            if self.mode == .sleep { self.wake() }
            self.say("good morning!", dur: 2.5)
        }
    }

    @objc func screenUnlocked(_ n: Notification) {
        doLater(0.8) { [weak self] in
            guard let self else { return }
            if self.mode == .sleep { self.mode = .idle }
            self.lastReactionAt = self.now
            self.say("you're back!!", dur: 2.8)
            self.setMode(.happy, 1.5)
            self.hop(8)
        }
    }

    @objc func volumeMounted(_ n: Notification) {
        let vol = n.userInfo?[NSWorkspace.localizedVolumeNameUserInfoKey] as? String
        guard canReact(now, gap: 3) else { return }
        bark(nil, vol.map { "a new toy! (\($0))" } ?? "a new toy!", front: true, dur: 1.8)
    }

    @objc func spaceChanged(_ n: Notification) {
        if Double.random(in: 0..<1) < 0.3, canReact(now, gap: 8) {
            sniffAir(["where are we? *sniff*", "new room! *sniff sniff*", "*follows you*"].randomElement()!)
        }
    }

    @objc func screensChanged(_ n: Notification) {
        dock = nil          // displays changed: re-measure the Dock next time it shows
        onDock = false
        let p = NSPoint(x: x, y: y + 1)
        if !NSScreen.screens.contains(where: { NSMouseInRect(p, $0.frame.insetBy(dx: 0, dy: -40), false) }) {
            let s = NSScreen.main ?? NSScreen.screens[0]
            teleport(to: s.visibleFrame.midX, on: s)
        }
    }

    func desktopAdded(_ names: [String]) {
        guard let first = names.first, canReact(now, gap: 3) else { return }
        let line: String
        if names.count > 3 {
            line = "so many new things!"
        } else if first.hasPrefix("Screenshot") || first.hasPrefix("Screen Shot") {
            line = ["📸 say cheese!", "did you get my good side?"].randomElement()!
        } else if first.hasPrefix("Screen Recording") {
            line = "am I on camera?"
        } else {
            // sniff it out first, then announce it
            let name = short(first)
            sniffAir("sniff sniff… \(name)?", dur: 2.2) { [weak self] in
                self?.bark(nil, ["a new file! woof!", "\(name)! I found it!", "new thing!! woof!"].randomElement()!, front: true)
            }
            return
        }
        if names.count > 3 {
            bark(nil, line, front: true)
        } else {
            say(line, dur: 2.6)
            faceFront = true
            setMode(.happy, 1.2)
            hop()
        }
    }

    func desktopRemoved(_ names: [String]) {
        guard let first = names.first, Double.random(in: 0..<1) < 0.6, canReact(now, gap: 3) else { return }
        let name = short(first)
        dig(names.count > 3 ? "where did everything go? I'll dig!" : "where'd \(name) go? I'll find it!") { [weak self] in
            guard let self else { return }
            self.say(["…it's gone. sorry.", "not here either…", "maybe it's in the Trash?"].randomElement()!, dur: 2.4)
            self.faceFront = true
            self.setMode(.sit, 2.5)
        }
    }

    func short(_ s: String) -> String { s.count > 18 ? String(s.prefix(16)) + "…" : s }

    // MARK: commands

    func comeHere() {
        let m = NSEvent.mouseLocation
        stay = false
        bubbleView.bubble = nil
        let target = screen(containing: m)
        if target.frame != screen(for: x).frame || mode == .sleep || !grounded {
            teleport(to: m.x, on: target)
            say("coming!", dur: 1.5)
            return
        }
        pendingJump = nil
        mode = .chase
        modeUntil = .infinity
        chaseUntil = now + 10
        say("coming!", dur: 1.5)
    }

    func teleport(to px: CGFloat, on s: NSScreen) {
        x = min(max(px, s.frame.minX + 12 * scale), s.frame.maxX - 12 * scale)
        y = s.visibleFrame.maxY - 30 * scale
        vx = 0; vy = 0
        grounded = false
        standingOn = nil
        pendingJump = nil
        airPeakY = y - 400   // a gentle landing, no "oof"
        mode = .idle
        modeUntil = .infinity
    }

    func toggleStay() {
        stay.toggle()
        pendingJump = nil
        if stay {
            faceFront = true
            if mode == .walk || mode == .chase { mode = .idle }
            setMode(.sit, .infinity)
            say("sitting!", dur: 1.5)
        } else {
            setMode(.happy, 1)
            say("free!", dur: 1.5)
        }
    }

    func setHidden(_ h: Bool) {
        guard h != hidden else { return }
        hidden = h
        if h {
            bubbleView.bubble = nil
            panel.ignoresMouseEvents = true
            panel.orderOut(nil)
        } else {
            lastTick = 0
            let m = NSEvent.mouseLocation
            teleport(to: m.x, on: screen(containing: m))
            layout()
            panel.orderFrontRegardless()
            doLater(0.6) { [weak self] in self?.say("I'm back!", dur: 1.8) }
        }
    }

    var statusText: String {
        if hidden { return "Off duty" }
        if stay && mode == .sit { return "Staying put" }
        if !grounded && mode != .held { return "Wheee!" }
        if isHungry && [.idle, .sit, .lookBack].contains(mode) { return "Hungry… feed me?" }
        switch mode {
        case .idle: return "Hanging out"
        case .sit: return "Sitting nicely"
        case .lookBack: return "Admiring your wallpaper"
        case .walk: return pendingJump != nil ? "Climbing a window" : "Out for a walk"
        case .chase: return "Chasing your cursor!"
        case .petted: return "Getting pets ♥"
        case .happy: return "Wagging"
        case .sleep: return napping ? "Napping… z z z" : "Asleep… z z z"
        case .held: return "Being carried"
        case .bark: return "Barking!"
        case .dig: return "Digging for treasure"
        case .eat: return "Eating ♥"
        case .sniff: return "Sniffing around"
        case .sniffAir: return "Sniffing the air"
        }
    }

    func setScale(_ s: CGFloat) {
        scale = s
        applyScale()
        UserDefaults.standard.set(Double(s), forKey: "scale")
    }

    // MARK: drawing

    var panelWidth: CGFloat { max(48 * scale, 260) }

    func applyScale() {
        let W = panelWidth
        spriteView.frame = NSRect(x: round((W - 32 * scale) / 2), y: 0, width: 32 * scale, height: 40 * scale)
        bubbleView.frame = NSRect(x: 0, y: 37 * scale, width: W, height: 120)
    }

    /// Cells come in two sizes (32x40 and 48x48); both keep her feet 8px up and centred.
    func placeSprite(_ img: CGImage) {
        let w = CGFloat(img.width) * scale, h = CGFloat(img.height) * scale
        let f = NSRect(x: round((panelWidth - w) / 2), y: 0, width: w, height: h)
        if spriteView.frame != f { spriteView.frame = f }
    }

    func updateAnim(_ t: Double) {
        var a: Anim
        var ft = 0.5
        var frozen: Int? = nil
        let side = facingRight
        if mode == .held {
            a = .walkDown; ft = 0.09
        } else if !grounded {
            a = side ? .walkRight : .walkLeft; frozen = 1
        } else {
            switch mode {
            case .walk:
                a = side ? .walkRight : .walkLeft; ft = 0.13
            case .chase:
                if chaseNear { a = side ? .standRight : .standLeft; ft = 0.15 }
                else { a = side ? .walkRight : .walkLeft; ft = 0.075 }
            case .idle:
                a = faceFront ? .standFront : (side ? .standRight : .standLeft); ft = 0.45
            case .happy:
                a = faceFront ? .standFront : (side ? .standRight : .standLeft); ft = 0.12
            case .sit:
                a = faceFront ? .sitFront : (side ? .sitRight : .sitLeft); ft = 0.6
            case .lookBack:
                a = .standBack; ft = 0.5
            case .petted:
                a = .sitFront; ft = 0.22
            case .sleep:
                if t - sleepStart < 1.4 { a = .curl; frozen = 0 }
                else { a = side ? .sleepRight : .sleepLeft; ft = 0.9 }
            case .held:
                a = .walkDown
            case .bark:
                a = faceFront ? .barkFront : (side ? .barkRight : .barkLeft); ft = 0.18
            case .dig:
                switch digStyle {
                case 2: a = .digFront
                case 3: a = .digBack
                default: a = side ? .digRight : .digLeft
                }
                ft = 0.1
            case .eat:
                switch eatStyle {
                case 2: a = .eatFront
                case 3: a = .eatBack
                default: a = side ? .eatRight : .eatLeft
                }
                ft = 0.28
            case .sniff:
                a = side ? .sniffRight : .sniffLeft; ft = 0.2
            case .sniffAir:
                a = .sniffAir; ft = 0.22
            }
        }
        if a != anim { anim = a; animStart = t }
        let idx = frozen ?? Int((t - animStart) / ft)
        if let img = sprites.image(a, idx) {
            spriteView.image = img
            placeSprite(img)
        }
    }

    func layout() {
        let W = panelWidth
        let H = 37 * scale + 120
        let f = NSRect(x: round(x - W / 2), y: round(y - 8 * scale), width: W, height: H)
        if panel.frame != f { panel.setFrame(f, display: false) }
        let scr = screen(for: x).frame
        bubbleView.screenMinX = scr.minX - f.minX
        bubbleView.screenMaxX = scr.maxX - f.minX
        if let b = bubbleView.bubble, b.images.count > 1 { bubbleView.needsDisplay = true }
    }
}

// MARK: - Dock

/// macOS doesn't publish the Dock's position. What we can see:
/// - the Dock's own window (layer 20) covers the whole screen and is on screen only while the Dock is showing,
///   so it's a reliable "is it visible right now?" signal (an auto-hiding Dock removes it when it slides away);
/// - when the Dock is always shown, the screen's visibleFrame starts just above it;
/// - otherwise its height is about the icon size + 15pt, and its width roughly one icon per item.
@MainActor enum DockInfo {
    static let domain = "com.apple.dock" as CFString

    static func pref(_ key: String) -> Any? { CFPreferencesCopyAppValue(key as CFString, domain) }

    static func reloadPrefs() { CFPreferencesAppSynchronize(domain) }

    static func isShowing(_ info: [[String: Any]]) -> Bool {
        let level = Int(CGWindowLevelForKey(.dockWindow))
        return info.contains {
            ($0[kCGWindowOwnerName as String] as? String) == "Dock" && ($0[kCGWindowLayer as String] as? Int) == level
        }
    }

    /// The Dock's rectangle on screen `s` (Cocoa coordinates), or nil if it lives on the left/right edge.
    static func frame(on s: NSScreen) -> CGRect? {
        guard (pref("orientation") as? String ?? "bottom") == "bottom" else { return nil }
        let tile = CGFloat((pref("tilesize") as? NSNumber)?.doubleValue ?? 48)
        let reserved = s.visibleFrame.minY - s.frame.minY
        let height = reserved > 4 ? reserved : tile + 15

        let pinned = pref("persistent-apps") as? [[String: Any]] ?? []
        let pinnedIDs = Set(pinned.compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String })
        let others = (pref("persistent-others") as? [Any])?.count ?? 0
        let unpinnedRunning = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder"
                && !pinnedIDs.contains($0.bundleIdentifier ?? "")
        }.count
        let recents = (pref("show-recents") as? Bool ?? true) ? 2 : 0
        let items = 1 + pinned.count + unpinnedRunning + recents + others + 1      // Finder … Trash
        let width = min(CGFloat(items) * tile + 48, s.frame.width - 8)
        return CGRect(x: s.frame.midX - width / 2, y: s.frame.minY, width: width, height: height)
    }
}

// MARK: - Desktop watcher

@MainActor final class FolderWatcher {
    let path: String
    var source: DispatchSourceFileSystemObject?
    var known = Set<String>()
    var onAdd: (([String]) -> Void)?
    var onRemove: (([String]) -> Void)?

    init(path: String) { self.path = path }

    func start() {
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        known = list()
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete, .extend], queue: .main)
        src.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.scan() } }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    func stop() { source?.cancel(); source = nil }

    func list() -> Set<String> {
        Set(((try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []).filter { !$0.hasPrefix(".") })
    }

    func scan() {
        let current = list()
        let added = current.subtracting(known)
        let removed = known.subtracting(current)
        known = current
        if !added.isEmpty { onAdd?(added.sorted()) }
        if !removed.isEmpty { onRemove?(removed.sorted()) }
    }
}

// MARK: - Menu-bar popup (styled like the Wi-Fi / Control Center menus)

extension Color {
    static let goldie = Color(red: 0.86, green: 0.62, blue: 0.27)
}

struct SizeOption {
    let label: String
    let scale: Int
    let paw: CGFloat
}

@MainActor final class MenuModel: ObservableObject {
    weak var app: AppDelegate?
    let icon: NSImage?
    init(icon: NSImage?) { self.icon = icon }

    @Published var hovered: String?

    func refresh() { objectWillChange.send() }

    func hover(_ id: String, _ inside: Bool) {
        if inside { if hovered != id { hovered = id } }
        else if hovered == id { hovered = nil }
    }

    var pet: Pet? { app?.pet }
    var status: String { pet?.statusText ?? "" }
    var visible: Bool { !(pet?.hidden ?? true) }
    var stay: Bool { pet?.stay ?? false }
    var scale: Int { Int(pet?.scale ?? 3) }
    var bubbles: Bool { !(pet?.muted ?? false) }
    var watching: Bool { app?.watcher != nil }
    var hungry: Bool { pet?.isHungry ?? false }
    var sleeping: Bool { pet?.mode == .sleep }
    var feedSubtitle: String {
        if hungry { return "She's hungry!" }
        guard let fed = pet?.lastFed else { return "" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return "Fed " + f.localizedString(for: fed, relativeTo: Date())
    }

    func setVisible(_ v: Bool) { pet?.setHidden(!v); refresh() }
    func call() { if !visible { pet?.setHidden(false) }; pet?.comeHere(); app?.closeMenu() }
    func feed() { pet?.feed(); app?.closeMenu() }
    func toggleNap() { pet?.toggleNap(); refresh() }
    func toggleStay() { if visible { pet?.toggleStay() }; refresh() }
    func setScale(_ s: Int) { pet?.setScale(CGFloat(s)); refresh() }
    func setBubbles(_ on: Bool) { app?.setBubbles(on); refresh() }
    func setWatching(_ on: Bool) { app?.setWatching(on); refresh() }
    func quit() { NSApp.terminate(nil) }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.secondary)
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 3)
    }
}

struct MenuDivider: View {
    var body: some View {
        Rectangle().fill(Color.primary.opacity(0.1)).frame(height: 1)
            .padding(.horizontal, 14).padding(.vertical, 5)
    }
}

struct IconCircle: View {
    let symbol: String
    let active: Bool
    var body: some View {
        ZStack {
            Circle().fill(active ? Color.goldie : Color.primary.opacity(0.1))
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(active ? .white : .primary.opacity(0.75))
        }
        .frame(width: 26, height: 26)
    }
}

struct HoverRow<Content: View>: View {
    let id: String
    @ObservedObject var model: MenuModel
    let action: () -> Void
    @ViewBuilder let content: () -> Content
    var hover: Bool { model.hovered == id }
    var body: some View {
        HStack(spacing: 10) { content() }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(hover ? Color.primary.opacity(0.09) : Color.clear))
            .contentShape(Rectangle())
            .onHover { model.hover(id, $0) }
            .onTapGesture { action() }
            .padding(.horizontal, 8)
    }
}

struct ActionRow: View {
    @ObservedObject var model: MenuModel
    let symbol: String
    let title: String
    var subtitle: String? = nil
    var active = false
    let action: () -> Void
    var body: some View {
        HoverRow(id: title, model: model, action: action) {
            IconCircle(symbol: symbol, active: active)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 13))
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).foregroundColor(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct SwitchRow: View {
    @ObservedObject var model: MenuModel
    let symbol: String
    let title: String
    let isOn: Bool
    let set: (Bool) -> Void
    var body: some View {
        HoverRow(id: title, model: model, action: { set(!isOn) }) {
            IconCircle(symbol: symbol, active: isOn)
            Text(title).font(.system(size: 13))
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(get: { isOn }, set: { set($0) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .tint(Color.goldie)
        }
    }
}

struct SizePicker: View {
    @ObservedObject var model: MenuModel
    let current: Int
    let pick: (Int) -> Void
    let sizes = [SizeOption(label: "S", scale: 2, paw: 8), SizeOption(label: "M", scale: 3, paw: 10),
                 SizeOption(label: "L", scale: 4, paw: 12), SizeOption(label: "XL", scale: 5, paw: 14)]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(sizes, id: \.scale) { s in
                SizeDot(model: model, label: s.label, paw: s.paw, selected: s.scale == current) { pick(s.scale) }
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 2)
    }
}

struct SizeDot: View {
    @ObservedObject var model: MenuModel
    let label: String
    let paw: CGFloat
    let selected: Bool
    let action: () -> Void
    var hover: Bool { model.hovered == "size-" + label }
    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().fill(selected ? Color.goldie : Color.primary.opacity(hover ? 0.16 : 0.1))
                Image(systemName: "pawprint.fill")
                    .font(.system(size: paw, weight: .semibold))
                    .foregroundColor(selected ? .white : .primary.opacity(0.7))
            }
            .frame(width: 34, height: 34)
            Text(label).font(.system(size: 10, weight: .medium)).foregroundColor(.secondary)
        }
        .contentShape(Rectangle())
        .onHover { model.hover("size-" + label, $0) }
        .onTapGesture { action() }
    }
}

struct GoldieMenu: View {
    @ObservedObject var model: MenuModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header — like "Wi-Fi  [switch]"
            HStack(spacing: 10) {
                if let icon = model.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 30, height: 30)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Goldie").font(.system(size: 13, weight: .semibold))
                    Text(model.status).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(get: { model.visible }, set: { model.setVisible($0) }))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .labelsHidden()
                    .tint(Color.goldie)
            }
            .padding(.horizontal, 14)
            .padding(.top, 11)
            .padding(.bottom, 4)

            MenuDivider()
            SectionLabel(text: "Goldie")
            ActionRow(model: model, symbol: "pawprint.fill", title: "Call Goldie", subtitle: "She'll run to your cursor") { model.call() }
            ActionRow(model: model, symbol: "hand.raised.fill", title: model.stay ? "Staying" : "Stay",
                      subtitle: model.stay ? "Click to let her roam" : "Sit and don't wander", active: model.stay) { model.toggleStay() }
            ActionRow(model: model, symbol: "fork.knife", title: "Feed Goldie",
                      subtitle: model.feedSubtitle, active: model.hungry) { model.feed() }
            ActionRow(model: model, symbol: "moon.zzz.fill", title: model.sleeping ? "Wake Up" : "Nap Time",
                      subtitle: model.sleeping ? "Shh… she's sleeping" : "Tuck her in for a snooze",
                      active: model.sleeping) { model.toggleNap() }

            MenuDivider()
            SectionLabel(text: "Size")
            SizePicker(model: model, current: model.scale) { model.setScale($0) }

            MenuDivider()
            SectionLabel(text: "Options")
            SwitchRow(model: model, symbol: "bubble.left.fill", title: "Speech Bubbles", isOn: model.bubbles) { model.setBubbles($0) }
            SwitchRow(model: model, symbol: "folder.fill", title: "Notice Desktop Files", isOn: model.watching) { model.setWatching($0) }

            MenuDivider()
            HoverRow(id: "quit", model: model, action: { model.quit() }) {
                Text("Quit Goldie").font(.system(size: 13)).padding(.vertical, 2)
                Spacer(minLength: 0)
            }
        }
        .padding(.bottom, 7)
        .frame(width: 290)
    }
}

final class MenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor final class MenuController: NSObject {
    let panel: MenuPanel
    let effect = NSVisualEffectView()
    let host: NSHostingView<GoldieMenu>
    let model: MenuModel
    var monitors: [Any] = []
    var refreshTimer: Timer?
    var ignoreWindow: NSWindow?
    var isOpen: Bool { panel.isVisible }

    init(model: MenuModel) {
        self.model = model
        host = NSHostingView(rootView: GoldieMenu(model: model))
        panel = MenuPanel(contentRect: NSRect(x: 0, y: 0, width: 290, height: 300),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        effect.material = .menu
        effect.state = .active
        effect.blendingMode = .behindWindow
        effect.maskImage = MenuController.roundedMask(radius: 12)
        effect.addSubview(host)
        panel.contentView = effect
    }

    static func roundedMask(radius r: CGFloat) -> NSImage {
        let edge = 2 * r + 1
        let img = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        img.resizingMode = .stretch
        return img
    }

    /// Opens with its top-left corner at `topLeft` (kept on screen).
    func open(topLeft: NSPoint) {
        model.refresh()
        let size = host.fittingSize
        let vis = (NSScreen.screens.first { NSMouseInRect(topLeft, $0.frame, false) } ?? NSScreen.main!).visibleFrame
        var origin = NSPoint(x: topLeft.x, y: topLeft.y - size.height)
        origin.x = min(max(origin.x, vis.minX + 6), vis.maxX - size.width - 6)
        origin.y = max(origin.y, vis.minY + 6)
        effect.frame = NSRect(origin: .zero, size: size)
        host.frame = effect.bounds
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.invalidateShadow()

        closeMonitors()
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { [weak self] e in
            let isKey = e.type == .keyDown
            let isEsc = isKey && e.keyCode == 53
            let win = e.window.map { ObjectIdentifier($0) }
            let swallow: Bool = MainActor.assumeIsolated {
                guard let self else { return false }
                if isKey {
                    if isEsc { self.close(); return true }
                    return false
                }
                if win != ObjectIdentifier(self.panel),
                   win != self.ignoreWindow.map({ ObjectIdentifier($0) }) { self.close() }
                return false
            }
            return swallow ? nil : e
        }) { monitors.append(m) }

        refreshTimer?.invalidate()
        let t = Timer(timeInterval: 0.5, target: self, selector: #selector(tickRefresh), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        refreshTimer = t
    }

    @objc func tickRefresh() {
        model.refresh()
        let size = host.fittingSize
        if abs(size.height - panel.frame.height) > 0.5 {
            let top = panel.frame.maxY
            effect.frame = NSRect(origin: .zero, size: size)
            host.frame = effect.bounds
            panel.setFrame(NSRect(x: panel.frame.minX, y: top - size.height, width: size.width, height: size.height), display: true)
        }
    }

    func close() {
        guard panel.isVisible else { return }
        model.hovered = nil
        panel.orderOut(nil)
        closeMonitors()
        refreshTimer?.invalidate()
        refreshTimer = nil
        onClose?()
    }

    var onClose: (() -> Void)?

    func closeMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
    }
}

// MARK: - App

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var pet: Pet!
    var statusItem: NSStatusItem!
    var watcher: FolderWatcher?
    var menu: MenuController!
    let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        let sprites = Sprites()
        let saved = defaults.double(forKey: "scale")
        pet = Pet(sprites: sprites, scale: saved > 0 ? CGFloat(saved) : 3)
        pet.muted = defaults.bool(forKey: "muted")

        let icon = sprites.icon
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let p = icon {
            statusItem.button?.image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { r in
                NSGraphicsContext.current?.imageInterpolation = .high
                // fit the picture inside the square, keeping its shape
                let k = min(r.width / max(p.size.width, 1), r.height / max(p.size.height, 1))
                let w = p.size.width * k, h = p.size.height * k
                p.draw(in: NSRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
                return true
            }
        } else {
            statusItem.button?.title = "🐕"
        }
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusClicked)
        _ = statusItem.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])

        let model = MenuModel(icon: icon)
        model.app = self
        menu = MenuController(model: model)
        menu.ignoreWindow = statusItem.button?.window
        menu.onClose = { [weak self] in self?.statusItem.button?.highlight(false) }

        pet.onRightClick = { [weak self] in
            guard let self else { return }
            let m = NSEvent.mouseLocation
            self.menu.ignoreWindow = self.statusItem.button?.window
            self.menu.open(topLeft: NSPoint(x: m.x + 4, y: m.y - 4))
        }

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(pet!, selector: #selector(Pet.appActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        ws.addObserver(pet!, selector: #selector(Pet.appTerminated(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        ws.addObserver(pet!, selector: #selector(Pet.systemWoke(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(pet!, selector: #selector(Pet.volumeMounted(_:)), name: NSWorkspace.didMountNotification, object: nil)
        ws.addObserver(pet!, selector: #selector(Pet.spaceChanged(_:)), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(pet!, selector: #selector(Pet.screenUnlocked(_:)),
                                                            name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
        NotificationCenter.default.addObserver(pet!, selector: #selector(Pet.screensChanged(_:)),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)

        if defaults.object(forKey: "watchDesktop") as? Bool ?? true { startWatcher() }
        pet.start()
    }

    @objc func statusClicked() {
        if menu.isOpen { menu.close(); return }
        guard let button = statusItem.button, let win = button.window else { return }
        let r = win.convertToScreen(button.convert(button.bounds, to: nil))
        menu.ignoreWindow = win
        button.highlight(true)
        menu.open(topLeft: NSPoint(x: r.minX, y: r.minY - 5))
    }

    func closeMenu() { menu.close() }

    func startWatcher() {
        let path = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop").path
        let w = FolderWatcher(path: path)
        w.onAdd = { [weak self] names in self?.pet.desktopAdded(names) }
        w.onRemove = { [weak self] names in self?.pet.desktopRemoved(names) }
        w.start()
        watcher = w
    }

    func setBubbles(_ on: Bool) {
        pet.muted = !on
        if !on { pet.bubbleView.bubble = nil }
        defaults.set(pet.muted, forKey: "muted")
    }

    func setWatching(_ on: Bool) {
        if on, watcher == nil { startWatcher() }
        if !on, let w = watcher { w.stop(); watcher = nil }
        defaults.set(watcher != nil, forKey: "watchDesktop")
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
