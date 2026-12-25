import Foundation

// swiftc Sources/Motion.swift Tests/MotionTests.swift -o /tmp/cat-motion-tests && /tmp/cat-motion-tests
@main
struct MotionTests {
    static func main() {
        let cat = CatMotion()
        var checks = 0
        func expect(_ action: CatAction, _ t: Double, _ x: Double = 0, _ y: Double = 0,
                    buttons: Int = 0, scroll: Bool = false, line: UInt = #line) {
            let result = cat.update(at: t, position: CGPoint(x: x, y: y),
                                    buttons: buttons, scrolling: scroll)
            precondition(result == action, "Line \(line): expected \(action), got \(result)")
            checks += 1
        }

        expect(.idle, 0)
        expect(.idle, 6.99, 1)
        expect(.sleep, 7.01, -1)
        expect(.move, 7.02, 2)
        expect(.idle, 7.2, 2)
        expect(.left, 8, buttons: 1)
        expect(.left, 8.01)
        expect(.left, 8.19)
        expect(.idle, 8.3)
        expect(.right, 9, buttons: 2)
        expect(.right, 9.32, buttons: 2)
        expect(.middle, 9.33, buttons: 3)
        expect(.middle, 9.34, buttons: 4)
        expect(.left, 9.35, buttons: 1)
        expect(.left, 9.36, 3, 3, buttons: 1)
        expect(.drag, 9.37, 3, 4, buttons: 1)
        expect(.drag, 9.38, buttons: 1)
        expect(.move, 9.39)
        expect(.scroll, 10, scroll: true)
        expect(.scroll, 10.2)
        expect(.idle, 10.4)
        cat.volumeChanged(at: 11)
        expect(.volume, 11.05)
        expect(.volume, 11.41, 65)
        expect(.idle, 12, 65)
        expect(.sleep, 19, 65)

        cat.reset()
        expect(.idle, 0)
        expect(.move, 0.06, 26, -26)
        expect(.move, 0.12, -26, 26)
        expect(.shake, 0.18, 26, -26)
        expect(.shake, 0.24, -26, 26)
        expect(.dizzy, 0.30, 26, -26)
        expect(.dizzy, 1.25, 26, -26)
        expect(.idle, 1.5, 26, -26)
        expect(.move, 2, -26, 26)
        expect(.move, 2.4, 26, -26)
        expect(.move, 2.8, -26, 26)
        expect(.idle, 2.81, -1000)
        expect(.idle, 2.82, 1000)
        expect(.idle, 2.83, -1000)
        expect(.left, 2.9, -1000, buttons: 1)
        expect(.left, 2.91, 1500, buttons: 1)
        cat.reset()
        cat.volumeChanged(at: 0)
        expect(.volume, 0.1)
        cat.reset()
        expect(.idle, 0.2)

        for rate in [30, 60] {
            cat.reset()
            var sawShake = false
            var sawDizzy = false
            for frame in 0...rate {
                let time = Double(frame) / Double(rate)
                let y = 58 * sin(time * 8 * Double.pi)
                let action = cat.update(at: time, position: CGPoint(x: 200, y: y),
                                        buttons: 0, scrolling: false)
                sawShake = sawShake || action == .shake
                sawDizzy = sawDizzy || action == .dizzy
            }
            precondition(sawShake && sawDizzy, "Failed vertical shake at \(rate) Hz")
            checks += 2
        }
        print("Passed \(checks) motion checks.")
    }
}
