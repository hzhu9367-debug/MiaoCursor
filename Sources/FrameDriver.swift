import AppKit
import QuartzCore

/// Main-run-loop animation clock. Mouse positions can still be updated directly
/// on input, including during the first frame after a long rest.
final class FrameDriver {
    private enum Pace {
        case active, idle, sleeping

        var range: CAFrameRateRange {
            switch self {
            case .active:   return CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            case .idle:     return CAFrameRateRange(minimum: 20, maximum: 24, preferred: 24)
            case .sleeping: return CAFrameRateRange(minimum: 8, maximum: 10, preferred: 10)
            }
        }

        var interval: TimeInterval {
            switch self {
            case .active:   return 1.0 / 60
            case .idle:     return 1.0 / 24
            case .sleeping: return 1.0 / 10
            }
        }
    }

    // The run loop retains the display link, which retains its target.
    private final class Target: NSObject {
        weak var driver: FrameDriver?
        @objc func frame(_ sender: AnyObject) { driver?.displayFrame() }
    }

    private weak var view: NSView?
    private let tick: () -> Void
    private var pace = Pace.idle
    private var running = false
    private var link: AnyObject? // CADisplayLink is unavailable on the macOS 13 deployment target.
    private var timer: Timer?
    private var lastFrame: CFTimeInterval = 0
    private var fallback = false

    init(view: NSView, tick: @escaping () -> Void) {
        self.view = view
        self.tick = tick
    }

    func start() {
        guard !running else { return }
        running = true
        if #available(macOS 14, *), let view {
            let target = Target()
            target.driver = self
            let displayLink = view.displayLink(target: target, selector: #selector(Target.frame(_:)))
            link = displayLink
            displayLink.preferredFrameRateRange = pace.range
            lastFrame = CACurrentMediaTime()
            displayLink.add(to: .main, forMode: .common)
        }
        fallback = link == nil
        scheduleTimer()
    }

    func setActive(_ active: Bool, sleeping: Bool) {
        let next: Pace = active ? .active : (sleeping ? .sleeping : .idle)
        guard next != pace else { return }
        pace = next
        guard running else { return }
        if #available(macOS 14, *), let displayLink = link as? CADisplayLink {
            displayLink.preferredFrameRateRange = pace.range
        }
        if fallback { scheduleTimer() }
    }

    func stop() {
        running = false
        if #available(macOS 14, *) { (link as? CADisplayLink)?.invalidate() }
        link = nil
        timer?.invalidate()
        timer = nil
    }

    deinit { stop() }

    private func displayFrame() {
        guard running else { return }
        lastFrame = CACurrentMediaTime()
        if fallback {
            fallback = false
            scheduleTimer()
        }
        tick()
    }

    // NSView display links can go silent during a display or Space transition.
    // Keep one inexpensive watchdog and return to vsync on the first real frame.
    private func scheduleTimer() {
        timer?.invalidate()
        let interval = fallback ? pace.interval : 0.25
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] timer in
            guard let self, self.running, self.timer === timer else { return }
            if !self.fallback {
                guard CACurrentMediaTime() - self.lastFrame >= 0.23 else { return }
                self.fallback = true
                self.scheduleTimer()
            }
            self.tick()
        }
        timer.tolerance = fallback ? interval * 0.04 : 0.025
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
}
