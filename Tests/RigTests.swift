import Foundation

/// Deterministic presentation times and velocities in points per second.
/// No real mouse input, timers or application windows are involved.
private struct Trace {
    let fps: Int
    private var frame = 0
    private var rig = CatRig()
    private(set) var pose: CatPose

    init(_ fps: Int) {
        self.fps = fps
        pose = rig.sample(action: .idle, at: 0, velocity: CGPoint(x: 0, y: 0))
    }

    @discardableResult
    mutating func advance(_ action: CatAction, frames: Int = 1,
                          x: Double = 0, y: Double = 0, wheel: Double = 0) -> CatPose {
        for _ in 0..<frames {
            frame += 1
            pose = rig.sample(action: action, at: Double(frame) / Double(fps),
                              velocity: CGPoint(x: x, y: y), scroll: wheel / Double(fps))
        }
        return pose
    }
}

@main
struct RigTests {
    static func main() {
        for fps in [60, 120] {
            transitions(fps)
            yaw(fps)
            gait(fps)
            launchAndBrake(fps)
            releasePaw(fps)
            scroll(fps)
            sleep(fps)
        }
        groundContact()
        print("Passed rig transitions, yaw wrap, gait, weight transfer, roll and sleep at 60 and 120 Hz.")
        print("Passed stance, suspension and continuous paw trajectories over a full cycle.")
    }

    static func releasePaw(_ fps: Int) {
        for speed in [-900.0,900.0] {
            for action in [CatAction.left,.right,.middle] {
                var trace = Trace(fps)
                trace.advance(.move,frames:fps/2,x:speed)
                let tap = trace.advance(action,frames:Int(ceil(0.22*Double(fps))))
                precondition(abs(sin(tap.face)) < 0.18)
                for _ in 0..<fps/2 {
                    let release = trace.advance(.idle)
                    precondition(abs(sin(release.face)) < 0.18, "Head swung back after tap")
                }
                precondition(max(trace.pose.left,trace.pose.right) < 0.001)
            }
        }
    }

    static func launchAndBrake(_ fps: Int) {
        var trace = Trace(fps)
        trace.advance(.move, frames:fps/15,x:-1350)
        precondition(trace.pose.pitch > 0.5, "Missing hind-leg load at launch")
        trace.advance(.move, frames:fps/12,x:-1350)
        precondition(Stride(trace.pose).stretch > 2, "Short flick did not reach extension")
        trace.advance(.move, frames:fps,x:-1350)
        let start = trace.pose.gait
        trace.advance(.move, frames:fps,x:-1350)
        let cycles = (trace.pose.gait-start)/(2 * Double.pi)
        precondition((2.9...3.1).contains(cycles) && abs(trace.pose.pitch) < 0.01)
        // The motion detector keeps MOVE alive briefly even after speed hits 0.
        trace.advance(.move, frames:fps/15)
        precondition(trace.pose.pitch < -0.5, "Missing fore-leg load when braking")
        trace.advance(.move, frames:fps/20)
        trace.advance(.idle, frames:fps/12)
        precondition(trace.pose.pitch > 0.04 && trace.pose.pitch < 0.3, "Excessive or missing recoil")
        trace.advance(.idle, frames:fps)
        precondition(abs(trace.pose.pitch) < 0.001 && trace.pose.settled)
        let facing = trace.pose.face
        let restart = trace.advance(.move,x:1350)
        precondition(restart.face > facing, "Head turned the wrong way on restart")
    }

    static func groundContact() {
        func sample(_ u:Double) -> Stride {
            var p = CatPose()
            p.gait = u * 2 * .pi
            p.step = 1
            p.sprint = 1
            return Stride(p)
        }
        let long = sample(0), gathered = sample(0.5)
        precondition(long.stretch-gathered.stretch > 7 && gathered.arch > long.arch+3)
        let fore = sample(0.25), hind = sample(0.75)
        precondition(fore.shoulder > fore.hip+5 && hind.hip > hind.shoulder+5)
        precondition(abs(long.head-fore.head) < abs(long.shoulder-fore.shoulder))
        for front in [true, false] {
            for side in [-1.0, 1.0] {
                func paw(_ u:Double) -> Stride.Paw { sample(u).paw(fore:front,side:side) }
                precondition(paw(0).lift > 7 && paw(0.5).lift > 1)
                var contacts = 0
                var prev = paw(0)
                for i in 1...1200 {
                    let next = paw(Double(i)/1200)
                    precondition(next.lift >= 0)
                    precondition(hypot(next.forward-prev.forward,next.lift-prev.lift) < 0.16)
                    if next.lift == 0 && prev.lift == 0 {
                        contacts += 1
                        precondition(abs(next.forward-prev.forward+0.1) < 0.00001, "Sliding paw")
                    }
                    prev = next
                }
                precondition((298...300).contains(contacts))
                precondition(abs(paw(0).forward-prev.forward) < 0.00001 && abs(paw(0).lift-prev.lift) < 0.00001)
            }
        }
    }

    static func transitions(_ fps: Int) {
        var trace = Trace(fps)
        let tap = trace.advance(.left)
        precondition(tap.left > 0 && tap.left < 0.3, "Paw jumped to full extension")
        let raised = trace.advance(.left, frames: fps / 8)
        precondition(raised.left > 0.9 && raised.right == 0)
        let reaching = trace.advance(.drag, x: 120)
        precondition(reaching.left > 0.8 && reaching.drag > 0 && reaching.drag < 0.2)
        let holding = trace.advance(.drag, frames: fps / 4, x: 120)
        precondition(holding.left < 0.05 && holding.drag > 0.95)
        let releasing = trace.advance(.move, x: 120)
        precondition(releasing.drag > 0.8 && releasing.gait > holding.gait)

        // Interrupt before each reaction completes. State must not pop or rewind.
        for action in [CatAction.middle, .right, .load, .volume, .shake, .dizzy, .idle] {
            for _ in 0..<(fps / 12) {
                let old = trace.pose
                let p = trace.advance(action)
                for key in [\CatPose.left, \.right, \.sit, \.meow, \.shake, \.dizzy] {
                    precondition(abs(p[keyPath:key] - old[keyPath:key]) < 0.35,
                                 "Discontinuous \(action) at \(fps) Hz")
                }
                precondition(p.time > old.time && p.tailPhase > old.tailPhase && p.gait >= old.gait)
            }
        }
    }

    static func yaw(_ fps: Int) {
        var trace = Trace(fps)
        let start = trace.advance(.move, frames: fps, x: 60, y: -800)
        for _ in 0..<fps {
            let old = trace.pose
            let p = trace.advance(.move, x: -60, y: -800)
            // Numerical continuity matters here: using a normalized delta would
            // mistakenly pass if the pose snapped from +pi to -pi in one frame.
            for key in [\CatPose.body, \.face, \.tail] {
                precondition(abs(p[keyPath:key] - old[keyPath:key]) < 0.1, "Yaw wrap jumped")
            }
        }
        for key in [\CatPose.body, \.face, \.tail] {
            let initial = start[keyPath:key], final = trace.pose[keyPath:key]
            precondition(sin(initial) > 0.05 && sin(final) < -0.05)
            precondition(cos(final) < -0.95 && abs(final - initial) < 0.25)
        }
    }

    static func gait(_ fps: Int) {
        var trace = Trace(fps)
        let walking = trace.advance(.move, frames: fps, x: 85)
        let slow = trace.advance(.move, frames: fps / 2, x: 85).gait - walking.gait
        let sprinting = trace.advance(.move, frames: fps, x: 1250)
        let fast = trace.advance(.move, frames: fps / 2, x: 1250).gait - sprinting.gait
        precondition(slow > 0 && fast > slow * 1.5 && sprinting.step > walking.step)
        precondition(walking.sprint < 0.05 && sprinting.sprint > 0.9)
        let stop = trace.advance(.idle)
        precondition(!stop.settled && stop.step > 0.8)
        let rest = trace.advance(.idle, frames: fps * 2)
        precondition(rest.settled && rest.step < 0.01 && rest.sprint < 0.01)
        let later = trace.advance(.idle, frames: fps)
        precondition(abs(later.gait - rest.gait) < 0.001 && later.tailPhase > rest.tailPhase)
    }

    static func scroll(_ fps: Int) {
        for sign in [-1.0, 1.0] {
            var trace = Trace(fps)
            for _ in 0..<fps {
                let old = trace.pose
                let p = trace.advance(.scroll, wheel: sign * 12)
                let delta = sign * (p.roll - old.roll)
                precondition(delta >= 0 && delta < 0.5, "Roll jumped or reversed during input")
            }
            precondition(trace.pose.curl > 0.95 && sign * trace.pose.roll > 4 * .pi)
            for _ in 0..<(2 * fps) {
                let old = trace.pose
                let p = trace.advance(.idle)
                precondition(abs(p.roll - old.roll) < 0.55, "Roll reset instead of landing")
            }
            let turns = trace.pose.roll / (2 * .pi)
            precondition(sign * turns >= 1 && abs(turns - turns.rounded()) < 0.001)
            precondition(trace.pose.curl < 0.01 && trace.pose.settled)
        }
    }

    static func sleep(_ fps: Int) {
        var trace = Trace(fps)
        trace.advance(.idle, frames: fps)
        let lyingDown = trace.advance(.sleep, frames: fps / 4)
        precondition(!lyingDown.settled && lyingDown.sleep > 0.1 && lyingDown.sleep < 0.95)
        let asleep = trace.advance(.sleep, frames: fps * 2)
        precondition(asleep.settled && asleep.sleep > 0.99)
        let waking = trace.advance(.move, x: 320)
        precondition(!waking.settled && waking.sleep > 0.8 && waking.sleep < asleep.sleep)
        let awake = trace.advance(.move, frames: fps / 2, x: 320)
        precondition(awake.sleep < 0.01 && awake.step > 0.9)
    }
}
