import CoreGraphics
import Foundation

@main struct HeadTailTests {
    static func head(_ angle:Double, lookY:Double = 0) -> CatHead {
        var p = CatPose()
        p.face = angle
        p.look.y = lookY
        return CatHead(p,Stride(p),run:0,sway:0)
    }

    static func checkProfile() {
        for degree in 0...109 {
            let a = Double(degree)*Double.pi/180
            for look in [-1.0,0,1] {
                let h = head(a,lookY:look)
                // The whole eye, including its dark rim, must fit the cheek.
                for e in h.eyes where e.scale > 0.015 {
                    let rx = 6.58*e.scale, ry = 7.05*(0.18+0.82*smooth(0,0.43,e.scale))
                    for i in 0..<36 {
                        let t = Double(i)*Double.pi/18
                        let edge = CGPoint(x:e.x+rx*cos(t),y:e.y+ry*sin(t))
                        precondition(h.silhouette.contains(edge), "Eye clipped at \(degree)°")
                    }
                }
                let width = 1-0.33*h.profile
                for (x,y) in [(2.22,0.15),(1.7,0.9),(1.0,1.7),(0,2.17)] {
                    let edge = CGPoint(x:h.noseX+x*width,y:h.noseY+y)
                    precondition(h.silhouette.contains(edge), "Nose clipped at \(degree)°")
                }
            }
            guard degree >= 45 else { continue }
            // From the temple down, the outline must keep receding. A second
            // local maximum around nose height would recreate the old bump.
            let path = head(a).silhouette
            var previous = 20.1
            for row in 0...20 {
                let y = Double(row)/2
                var lo = 0.0, hi = 25.0
                for _ in 0..<14 {
                    let x = (lo+hi)/2
                    if path.contains(CGPoint(x:x,y:y)) { lo = x } else { hi = x }
                }
                precondition(lo <= previous+0.01, "Protrusion at \(degree)°, y=\(y)")
                previous = lo
            }
        }
    }

    static func main() {
        checkProfile()
        var lastChin = head(0).silhouette.boundingBoxOfPath.maxY
        for degree in 0...90 {
            let a = Double(degree)*Double.pi/180
            let left = head(-a), right = head(a)
            precondition(abs(left.noseX+right.noseX) < 1e-8)
            precondition(left.silhouette.contains(CGPoint(x:left.noseX,y:left.noseY)))
            let chin = left.silhouette.boundingBoxOfPath.maxY
            precondition(abs(chin-right.silhouette.boundingBoxOfPath.maxY) < 1e-6)
            precondition(chin <= lastChin+0.001 && lastChin-chin < 0.20, "Jaw jumps at \(degree) degrees")
            lastChin = chin
            if degree <= 20 { precondition(left.taper == 0) }
            if degree == 45 { precondition((14...15.6).contains(chin)) }
            for j in 0...1 {
                let eye = left.eyes[j], other = right.eyes[1-j]
                precondition(abs(eye.x+other.x) < 1e-8 && abs(eye.scale-other.scale) < 1e-8)
                guard eye.scale > 0.05 else { continue }
                precondition(left.silhouette.contains(CGPoint(x:eye.x,y:eye.y)))
                let gap = hypot(eye.x-left.noseX,eye.y-left.noseY)
                precondition(gap > 6.58*eye.scale+1.5, "Eye touches the nose at \(degree) degrees")
            }
        }
        let front = head(0).silhouette
        // Keep the jaw tapered under the eyes without shrinking the skull.
        precondition(front.contains(CGPoint(x:20,y:3)))
        precondition(!front.contains(CGPoint(x:22.5,y:5)))
        precondition(!front.contains(CGPoint(x:16,y:14)))
        let profile = head(.pi/2)
        precondition(profile.eyes[0].scale > 0.7 && profile.eyes[1].scale == 0)
        precondition((11.8...12.8).contains(profile.silhouette.boundingBoxOfPath.maxY))
        precondition(!profile.silhouette.contains(CGPoint(x:19.5,y:4)))
        precondition(profile.silhouette.contains(CGPoint(x:13,y:10)))
        for hz in [30,60,120,144] {
            var rig = CatRig(), stopped = 0.0
            for frame in 0...6*hz {
                let t = Double(frame)/Double(hz)
                let v = t < 1 ? -1250.0 : (t < 2 ? 1250 : 0)
                let action:CatAction = t < 2 ? .move : (t < 3 ? .idle : (t < 4 ? .middle : .sleep))
                let p = rig.sample(action:action,at:t,velocity:CGPoint(x:v,y:0))
                let stride = Stride(p)
                let hip = CGPoint(x:54-sin(p.body)*(16+0.82*stride.stretch),
                                  y:64-6*cos(p.body)+stride.hip+5*p.sleep)
                let tail = CatTail(p,stride,hip:hip,centerX:54,tuck:p.sleep)
                precondition(tail.cap.contains(tail.end) && tail.root.contains(hip))
                precondition(tail.cap.boundingBox.width >= 6.99)
                for path in [tail.silhouette,tail.cap] {
                    precondition(CGRect(x:2.4,y:2.4,width:107.2,height:107.2).contains(path.boundingBoxOfPath))
                }
                if frame == 2*hz { stopped = p.stream }
                if frame == 2*hz+hz/10 { precondition(stopped > p.stream && p.stream > p.sprint) }
                if frame == 3*hz { precondition(p.stream < 0.01) }
                if frame == 6*hz { precondition(tail.end.y > 80 && abs(tail.end.x-54) < 10) }
            }
        }
        print("Passed head projection, eye clearance, rounded tail, braking and sleep checks.")
    }
}
