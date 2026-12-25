import Foundation

/// One continuous cycle in the cat's own space. Forward is positive, y is
/// downward. A foot's lift is measured up from the floor, never from the belly.
struct Stride {
    struct Paw {
        let forward, lift, bend: Double
    }

    /// Periodic cubic Hermite segments. For paw heights a flat tangent at zero
    /// lets the toe roll off the floor without going through it at either end.
    private struct Cycle {
        let i: Int
        let t: Double

        init(_ turns: Double) {
            let x = (turns - floor(turns)) * 12
            i = Int(x) % 12
            t = x - floor(x)
        }

        func sample(_ v: [Double], floor: Bool = false, stance: ClosedRange<Int>? = nil) -> Double {
            let a = v[(i+11)%12], b = v[i], c = v[(i+1)%12], d = v[(i+2)%12]
            var m = floor && b == 0 ? 0 : (c-a)*0.5
            var n = floor && c == 0 ? 0 : (d-b)*0.5
            // Ten drawing units per tick throughout support. Match those
            // tangents on the swing side of touchdown and toe-off, too.
            if let stance {
                if stance.contains(i) { m = -10 }
                if stance.contains((i+1)%12) { n = -10 }
            }
            return b + t * (m + t * (3*(c-b)-2*m-n + t*(2*(b-c)+m+n)))
        }
    }

    private let turns, step, gallop: Double
    let shoulder, hip, stretch, arch, head, nod, ear, tailBase, tailTip: Double
    let shift, compression, airborne: Double
    var center: Double { (shoulder+hip)*0.5 }

    init(_ p: CatPose) {
        turns = p.gait / (2 * .pi)
        let active = (1-p.sleep)*(1-p.curl)*(1-p.sit)
        step = p.step * active
        gallop = step * p.sprint
        let walk = step - gallop
        let cycle = Cycle(turns)
        let bounce = (1-cos(p.gait*2))*walk
        let weight = p.pitch * active
        compression = weight*weight
        shift = -1.9*weight

        // 0: long flight. 2–5: forefeet take the load. 6: gathered
        // suspension. 7–10: the hindquarters compress, then drive off.
        let front = cycle.sample([-6,-4,0,3.4,3,0.2,-2.8,-3,-4,-5.5,-7.5,-8])
        let back = cycle.sample([-7,-7.8,-7.5,-6,-4.6,-3.5,-2,-0.2,2.3,2.7,0,-4])
        shoulder = front*gallop - 1.45*bounce - 2.9*weight + 2.5*compression
        hip = back*gallop - 1.25*bounce + 3.4*weight + 2.5*compression
        stretch = cycle.sample([4.1,3.8,2.6,0.9,-1,-3.1,-4.3,-4,-2.8,-0.7,1.6,3.3])*gallop - 1.9*compression
        arch = cycle.sample([0,0.1,0.5,1.4,2.7,4.1,4.6,4,2.5,1.1,0.3,0])*gallop + compression
        // The skull stays relatively level, the ears and tail finish the
        // previous motion as the next pair of feet makes contact.
        head = cycle.sample([-3.8,-2.4,-0.4,1.7,2.8,2.1,0.5,-0.8,-1.5,-2.5,-3.6,-4.4])*gallop
            - 0.96*bounce - 2.5*weight + 1.6*compression
        nod = 0.009*(front-back)*gallop - 0.066*weight
        ear = cycle.sample([-1,-1.4,-0.3,1.3,2.1,1,0,-0.6,-0.4,0,0.2,-0.2])*gallop - weight
        tailBase = (back-front)*0.45*gallop + 1.8*weight
        tailTip = cycle.sample([1,4,5.1,3.7,0,-3,-4.4,-3.3,-1.1,-1.3,-2.3,-1.6])*gallop - 3.5*weight
        airborne = cycle.sample([1,0.54,0,0,0,0,0.38,0,0,0,0,0.55],floor:true)*gallop
    }

    func paw(fore: Bool, side: Double) -> Paw {
        let sign = fore ? 1.0 : -1.0
        let origin = 16*sign
        // Trotting uses diagonal pairs. In a gallop the second paw in
        // each pair arrives slightly later. Blend positions, never angles.
        let phase = (turns - (fore ? 0.04 : 0.46) + (side < 0 ? 0.5 : 0)) * 2 * .pi
        let swing = max(0,-sin(phase))
        let walk = step - gallop
        let tick = Cycle(turns + side * (fore ? 0.036 : -0.033))
        let reach: Double
        let height: Double
        if fore {
            reach = tick.sample([37,37,31,21,11,1,-6,-4,3,12,22,31],stance:2...5)
            height = tick.sample([12,5,0,0,0,0,5,11,15,17,17,15],floor:true)
        } else {
            reach = tick.sample([-38,-33,-24,-12,-2,5,7,3,-7,-17,-27,-35],stance:7...10)
            height = tick.sample([12,15,16,15,12,9,4,0,0,0,0,6],floor:true)
        }
        let forward = origin + walk*9.5*cos(phase) + gallop*(reach-origin)
        let lift = walk*10*swing*swing + gallop*height
        let bend = 4 + 6*walk*swing + gallop*(9 - 0.31*abs(reach-origin))
        return Paw(forward:forward,lift:lift,bend:-sign*bend)
    }
}
