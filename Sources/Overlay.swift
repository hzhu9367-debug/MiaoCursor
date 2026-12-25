import AppKit

/// The mirror/floor switches in v1 moved the drawing almost a whole cursor-width
/// on crossing the threshold. Slide the hotspot across the canvas instead.
struct CursorPlacement {
    let origin: CGPoint
    let anchor: CGPoint
    let scale: Double
    init(mouse: CGPoint, frame: CGRect, side: Double, companion: Bool) {
        scale = side/112
        let edgeX = smooth(1.32,0.02,(frame.maxX - mouse.x)/side)
        let edgeY = smooth(1.26,0.02,(mouse.y - frame.minY)/side)
        let x = mix(Kitten.tip.x,98,edgeX), y = mix(Kitten.tip.y,97,edgeY)
        anchor = CGPoint(x:x,y:y)
        let gap = companion ? 11.0 : 0.0
        origin = CGPoint(x:mouse.x - x*scale + gap*(1-2*edgeX),
                         y:mouse.y - (112-y)*scale - gap*(1-2*edgeY))
    }

    static func bounds(_ p: CGPoint, screens:[CGRect]) -> CGRect {
        var frame = screens.first { $0.contains(p) } ?? screens[0]
        // Treat contiguous displays as one surface along the seam.
        for other in screens {
            if abs(other.minX-frame.maxX) < 0.5 && p.y >= other.minY && p.y < other.maxY {
                frame.size.width += other.width
            }
            if abs(other.maxY-frame.minY) < 0.5 && p.x >= other.minX && p.x < other.maxX {
                frame.origin.y -= other.height
                frame.size.height += other.height
            }
        }
        return frame
    }
}

private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class CatCanvas: NSView {
    private(set) var draws = 0
    var brush = Kitten(.ink)
    var pose = CatPose()
    var anchor = Kitten.tip
    var marker = true, muted = false
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        draws += 1
        c.clear(bounds)
        c.saveGState()
        c.scaleBy(x:bounds.width/112,y:bounds.height/112)
        brush.draw(c,pose:pose,muted:muted)
        if marker { brush.drawMarker(c,at:anchor) }
        c.restoreGState()
    }
}

final class Overlay {
    private let panel = FloatingPanel(contentRect:NSRect(x:0,y:0,width:58,height:58),
        styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    private let canvas = CatCanvas(frame:NSRect(x:0,y:0,width:58,height:58))
    private let visibility = CursorVisibility()
    private let motion = CatMotion()
    private lazy var driver = FrameDriver(view:canvas) { [weak self] in self?.frame() }
    private var rig = CatRig()
    private var global: Any?, local: Any?
    private var screens: [CGRect] = []
    private var lastMouse: CGPoint?, samplePoint: CGPoint?
    private var sampleTime = 0.0
    private var scrollImpulse = 0.0
    private(set) var latestVelocity = CGPoint.zero
    private(set) var scrollTravel = 0.0
    private var isRunning = false
    private(set) var active: CatAction = .idle
    private(set) var hidden = false
    var side = 58.0
    var onHideFailed: (() -> Void)?
    var onAction: ((CatAction) -> Void)?
    private(set) var frames = 0
    private(set) var frameIntervals: [Double] = []
    private let measuring = CommandLine.arguments.contains("--smoke-test")

    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.cursorWindow)) - 1)
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.animationBehavior = .none
        canvas.wantsLayer = true
        canvas.autoresizingMask = [.width,.height]
        panel.contentView = canvas
        panel.isExcludedFromWindowsMenu = true
    }
    func configure(cat:Coat, size:Double, replace:Bool) {
        canvas.brush = Kitten(cat)
        side = size
        panel.setContentSize(NSSize(width:size,height:size))
        guard isRunning else { return }
        if !replace { visibility.restore() }
        if replace && panel.isVisible { _ = visibility.hide() }
        hidden = visibility.isHidden
        lastMouse = nil
        place(NSEvent.mouseLocation)
        canvas.needsDisplay = true
    }
    func start(replace: Bool) {
        guard !isRunning else { return }
        screens = NSScreen.screens.map(\.frame)
        guard !screens.isEmpty else { return }
        isRunning = true
        motion.reset(); rig = CatRig()
        lastMouse = nil; samplePoint = nil; scrollImpulse = 0
        frames = 0; frameIntervals.removeAll(keepingCapacity:true)
        hidden = replace
        place(NSEvent.mouseLocation)
        panel.orderFrontRegardless()
        panel.displayIfNeeded()
        hidden = replace && panel.isVisible && visibility.hide()
        lastMouse = nil
        let mask: NSEvent.EventTypeMask = [.leftMouseDown,.leftMouseUp,.rightMouseDown,.rightMouseUp,
             .otherMouseDown,.otherMouseUp,.mouseMoved,.leftMouseDragged,.rightMouseDragged,
             .otherMouseDragged,.scrollWheel]
        global = NSEvent.addGlobalMonitorForEvents(matching:mask) { [weak self] in self?.observe($0) }
        local = NSEvent.addLocalMonitorForEvents(matching:mask) { [weak self] e in self?.observe(e); return e }
        frame()
        driver.start()
    }
    func stop() {
        isRunning = false
        visibility.restore()
        if let global { NSEvent.removeMonitor(global); self.global = nil }
        if let local { NSEvent.removeMonitor(local); self.local = nil }
        driver.stop()
        latestVelocity = .zero
        hidden = visibility.isHidden
        if !hidden { panel.orderOut(nil) }
        else {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.07) { [weak self] in
                guard let self, !self.isRunning else { return }
                self.visibility.restore()
                self.hidden = self.visibility.isHidden
                if !self.hidden { self.panel.orderOut(nil) }
            }
        }
        active = .idle
    }
    func volume(muted:Bool) {
        guard isRunning else { return }
        canvas.muted = muted
        motion.volumeChanged(at:ProcessInfo.processInfo.systemUptime)
        driver.setActive(true,sleeping:false)
        frame()
    }
    private func place(_ p:CGPoint) {
        guard p != lastMouse else { return }
        let frame = CursorPlacement.bounds(p,screens:screens)
        let layout = CursorPlacement(mouse:p,frame:frame,side:side,companion:!hidden)
        lastMouse = p
        panel.setFrameOrigin(layout.origin)
        if canvas.anchor != layout.anchor || canvas.marker != hidden {
            canvas.anchor = layout.anchor
            canvas.marker = hidden
            canvas.needsDisplay = true
        }
    }
    private func observe(_ event:NSEvent) {
        guard isRunning else { return }
        let p = NSEvent.mouseLocation
        let now = ProcessInfo.processInfo.systemUptime
        // The actual hotspot follows the event immediately. Only the joints lag.
        place(p)
        driver.setActive(true,sleeping:false)
        var buttons = NSEvent.pressedMouseButtons
        var scroll = false
        switch event.type {
        case .leftMouseDown,.rightMouseDown,.otherMouseDown:
            if (0..<3).contains(event.buttonNumber) { buttons |= 1 << event.buttonNumber }
        case .leftMouseUp,.rightMouseUp,.otherMouseUp:
            if (0..<3).contains(event.buttonNumber) { buttons &= ~(1 << event.buttonNumber) }
        case .scrollWheel:
            let delta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                ? event.scrollingDeltaX : event.scrollingDeltaY
            guard abs(delta) > 0.001 else { return }
            scroll = true
            let impulse = delta*(event.hasPreciseScrollingDeltas ? 0.024 : 0.6)
            scrollImpulse = min(1.2,max(-1.2,scrollImpulse+impulse))
        default: return
        }
        // Preserve tap edges that both arrive between display callbacks.
        updateMotion(now,p,buttons,scroll)
    }
    private func updateMotion(_ now:Double, _ p:CGPoint, _ buttons:Int, _ scroll:Bool) {
        let a = motion.update(at:now,position:p,buttons:buttons,scrolling:scroll)
        if active != a { active = a; onAction?(a) }
    }
    private func frame() {
        guard isRunning else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if hidden {
            visibility.refresh(at:now)
            if !visibility.isHidden {
                hidden = false
                lastMouse = nil
                onHideFailed?()
            }
        }
        let p = NSEvent.mouseLocation
        place(p)
        updateMotion(now,p,NSEvent.pressedMouseButtons,false)
        let prev = samplePoint ?? p
        let dt = now-sampleTime
        if measuring && samplePoint != nil && dt > 0 { frameIntervals.append(dt) }
        let dx = p.x-prev.x, dy = prev.y-p.y
        let velocity = hypot(dx,dy) < 300 && dt > 0.001
            ? CGPoint(x:dx/min(dt,0.04),y:dy/min(dt,0.04)) : CGPoint.zero
        samplePoint = p
        sampleTime = now
        latestVelocity = velocity
        scrollTravel += scrollImpulse
        let pose = rig.sample(action:active,at:now,velocity:velocity,scroll:scrollImpulse)
        scrollImpulse = 0
        canvas.pose = pose
        canvas.needsDisplay = true
        frames += 1
        driver.setActive(measuring || !pose.settled,sleeping:active == .sleep)
    }
    var timingReport: String {
        let samples = frameIntervals.dropFirst(3).sorted()
        guard samples.count > 2 else { return "too few samples" }
        let p50 = samples[samples.count/2]*1000, p95 = samples[Int(Double(samples.count-1)*0.95)]*1000
        return String(format:"callbacks=%d draws=%d median=%.2fms p95=%.2fms",frames,canvas.draws,p50,p95)
    }
    var health: String {
        "screens=\(screens.count) visible=\(panel.isVisible) clickThrough=\(panel.ignoresMouseEvents) hideAccepted=\(visibility.isHidden) mouseMonitor=\(global != nil) action=\(active.rawValue) frames=\(frames)"
    }
}
