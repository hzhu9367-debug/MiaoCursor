import Foundation

private let circle = Double.pi * 2
func unit(_ x: Double) -> Double { min(1,max(0,x)) }
func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a+(b-a)*t }
func smooth(_ a: Double, _ b: Double, _ value: Double) -> Double {
    let u = unit((value-a)/(b-a))
    return u*u*(3-2*u)
}
func angleDelta(_ a: Double, _ b: Double) -> Double {
    atan2(sin(b-a),cos(b-a))
}

struct CatPose {
    // All angles are continuous. Zero yaw faces the viewer, +pi/2 faces right.
    var time = 0.0, gait = 0.0, tailPhase = 0.0
    var body = -1.10, face = -0.12, tail = -1.1
    var stream = 0.0, tipYaw = -1.1
    var step = 0.0, sprint = 0.0, bank = 0.0, pitch = 0.0
    var left = 0.0, right = 0.0, drag = 0.0, sit = 0.0, sleep = 0.0
    var meow = 0.0, dizzy = 0.0, shake = 0.0
    var curl = 0.0, roll = 0.0, blink = 0.0, look = CGPoint(x:0,y:0)
    var settled: Bool = false

    /// A single representative pose for static option thumbnails and the icon.
    static func still(_ action: CatAction, time t: Double, gaze: CGPoint) -> CatPose {
        var p = CatPose()
        p.time = t; p.tailPhase = t*2.6; p.gait = 15*t; p.look = gaze
        switch action {
        case .move: p.step = 1; p.face = -0.77; p.body = -1.32; p.tail = p.body; p.tipYaw = p.tail; p.stream = 0.18
        case .left: p.left = 1
        case .right: p.right = 1
        case .middle: p.left = 1; p.right = 1
        case .drag: p.drag = 1; p.stream = 0.76
        case .load: p.sit = 1
        case .volume: p.meow = 1
        case .shake: p.shake = 1
        case .sleep: p.sleep = 1
        case .dizzy: p.dizzy = 1
        case .scroll: p.curl = 1; p.roll = -t*10
        case .idle: break
        }
        return p
    }
}

/// Analytic damped response. Velocity survives target changes, including reversals
/// halfway through an action. A long frame cannot make this integrator unstable.
private struct Joint {
    var value: Double = 0
    var speed: Double = 0
    mutating func follow(_ target: Double, _ rate:Double, _ dt:Double, angle:Bool = false) -> Double {
        let diff = angle ? -angleDelta(value,target) : value-target
        let q = speed + rate*diff
        let decay = exp(-rate*dt)
        value += (diff + q*dt)*decay - diff
        speed = (speed - q*rate*dt)*decay
        return value
    }
}

/// Speed changes shift the load onto the hind or fore legs. Integrate an
/// underdamped oscillator exactly, applying each impulse at mid-frame.
private struct WeightTransfer {
    private var displacement = 0.0, velocity = 0.0, effort = 0.0

    private mutating func coast(_ dt: Double) {
        let decay = exp(-13*dt), c = cos(23*dt), s = sin(23*dt)
        let b = (velocity + 13*displacement)/23
        let next = decay*(displacement*c + b*s)
        velocity = 23*decay*(b*c - displacement*s) - 13*next
        displacement = next
    }

    mutating func update(speed: Double, dt: Double) -> Double {
        guard dt > 0 else { return tanh(displacement) }
        let next = smooth(35,1050,speed)
        coast(dt*0.5)
        velocity += 60*(next-effort)
        effort = next
        coast(dt*0.5)
        return tanh(displacement)
    }
}

struct CatRig {
    private var pose = CatPose()
    private var last: Double?
    private var previous: CatAction = .idle
    private var changedAt = 0.0, lastMotion = -Double.infinity
    private var direction = -1.1, restingSide = -1.0
    private var vx = 0.0, vy = 0.0
    private var torso = Joint(value:-1.1), head = Joint(value:-0.12), tail = Joint(value:-1.1)
    private var walk = Joint(), run = Joint(), bank = Joint()
    private var tip = Joint(value:-1.1), stream = Joint()
    private var load = WeightTransfer()
    private var cadence = 0.0
    private var left = Joint(), right = Joint(), drag = Joint(), sit = Joint(), sleep = Joint()
    private var meow = Joint(), dizzy = Joint(), shake = Joint(), curl = Joint(), spin = Joint()
    private var rollGoal = 0.0
    private var blinkAt = 2.65, blinkNumber = 0
    private var scrollSign = -1.0

    mutating func sample(action a:CatAction, at now:Double, velocity:CGPoint, scroll:Double = 0) -> CatPose {
        let wall = max(0,now-(last ?? now))
        let dt = min(a == previous && (a == .idle || a == .sleep) ? 0.14 : 0.042,wall)
        last = now
        if previous != a {
            changedAt = now
            if previous == .scroll {
                // A roll comes to rest feet-down, with no abrupt reset to zero.
                let turns = (rollGoal + scrollSign*0.82)/circle
                rollGoal = turns.rounded()*circle
            }
            previous = a
        }
        pose.time += dt
        let t = pose.time
        if t > blinkAt + 0.20 {
            blinkNumber += 1
            blinkAt += [3.9, 2.92, 0.34, 4.8, 3.11][blinkNumber % 5]
        }
        pose.blink = smooth(0,0.062,t-blinkAt) * (1-smooth(0.074,0.181,t-blinkAt))
        let alpha = 1-exp(-dt*28)
        vx += (max(-2200,min(2200,velocity.x))-vx)*alpha
        vy += (max(-2200,min(2200,velocity.y))-vy)*alpha
        let speed = hypot(vx,vy)
        let moving = a == .move || a == .drag
        if moving && speed > 12 {
            let dir = atan2(vx,vy)
            if now-lastMotion > 0.45 {
                direction = dir
                // Rephase only with planted feet. A short swipe should start
                // with the hind push, not spend its first half gathering.
                if pose.step < 0.0005 {
                    pose.gait = (ceil(pose.gait/circle-0.66)+0.66)*circle
                }
            } else {
                direction += angleDelta(direction,dir)*(1-exp(-dt*min(48,10+speed/10)))
            }
            if abs(sin(direction)) > 0.28 { restingSide = sin(direction) < 0 ? -1 : 1 }
            lastMotion = now
        }
        let stride = moving ? (0.20+0.8*smooth(0,265,speed))*smooth(1,22,speed) : 0
        let fast = smooth(355,1040,speed)
        pose.step = walk.follow(stride, stride > pose.step ? 31 : 22,dt)
        pose.sprint = run.follow(moving ? fast : 0,fast > pose.sprint ? 25 : 19,dt)
        // Most of the extra speed comes from a longer stride. At full speed
        // one cycle lasts about a third of a second, including both suspensions.
        let rhythm = (5 + 8.7*smooth(5,400,speed) + 5.1*pose.sprint)*smooth(0,0.2,pose.step)
        pose.gait += (cadence + rhythm)*0.5*dt
        cadence = rhythm
        pose.tailPhase += dt*(2.4 + 2.5*pose.step)
        let pressing = a == .left || a == .right || a == .middle
        // A tap ends the previous run. Releasing the button must not send
        // the face back toward a movement that ended before the tap.
        if pressing { lastMotion = -.infinity }
        let returnToRest = smooth(0.17,0.60,now-lastMotion)
        let relax = moving || a == .idle ? returnToRest : 1
        let restYaw = restingSide*(pressing ? 0.72 : 1.1)
        let desiredBody = direction + angleDelta(direction,restYaw)*relax
        let desiredHead = direction + angleDelta(direction,restingSide*0.12)*relax
        pose.body = torso.follow(desiredBody, moving ? 18 : 15,dt,angle:true)
        pose.face = head.follow(desiredHead, moving ? 34 : 27,dt,angle:true)
        pose.tail = tail.follow(pose.body,14,dt,angle:true)
        // The distal tail follows the turn after the pelvis. It uncoils
        // quickly when accelerating and takes longer to rise after a stop.
        pose.tipYaw = tip.follow(pose.tail,18,dt,angle:true)
        let extensionGoal = max(a == .drag ? 0.76 : 0, pose.step*(0.18+0.82*pose.sprint))
        pose.stream = stream.follow(extensionGoal,extensionGoal > pose.stream ? 21 : 11,dt)
        let turn = min(1,max(-1,angleDelta(pose.body,pose.face)))
        pose.bank = bank.follow(turn*pose.step,25,dt)
        pose.pitch = load.update(speed:moving ? speed : 0, dt:dt)
        let look = 1-exp(-dt*32)
        pose.look.x += (tanh(vx/260)-pose.look.x)*look
        pose.look.y += (tanh(vy/360)-pose.look.y)*look

        pose.left = left.follow(a == .left || a == .middle ? 1 : 0,pressing ? 46 : 27,dt)
        pose.right = right.follow(a == .right || a == .middle ? 1 : 0,pressing ? 46 : 27,dt)
        pose.drag = drag.follow(a == .drag ? 1 : 0,26,dt)
        pose.sleep = sleep.follow(a == .sleep ? 1 : 0,a == .sleep ? 8 : 21,dt)
        pose.sit = sit.follow(a == .load ? 1 : 0,14,dt)
        pose.meow = meow.follow(a == .volume ? 1 : 0,26,dt)
        pose.dizzy = dizzy.follow(a == .dizzy ? 1 : 0,15,dt)
        pose.shake = shake.follow(a == .shake ? 1 : 0,30,dt)
        if a == .scroll {
            scrollSign = scroll < 0 ? -1 : (scroll > 0 ? 1 : scrollSign)
            rollGoal += min(0.55,max(-0.55,scroll)) + scrollSign*dt*3.8
        }
        pose.roll = spin.follow(rollGoal,a == .scroll ? 23 : 16,dt)
        let rolling = a == .scroll || abs(rollGoal-pose.roll) > 0.14
        pose.curl = curl.follow(rolling ? 1 : 0,rolling ? 26 : 16,dt)
        pose.settled = (a == .sleep && now-changedAt > 1.0) ||
            (a == .idle && now-changedAt > 0.70 && now-lastMotion > 0.88 &&
             pose.curl < 0.008 && abs(angleDelta(pose.body,restYaw)) < 0.05)
        return pose
    }
}
