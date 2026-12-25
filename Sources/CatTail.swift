import CoreGraphics
import Foundation

/// Two cubic arcs share a tangent at the bend. The base belongs to the
/// pelvis, the bend follows the first joint, and the tuft follows last.
struct CatTail {
    let silhouette, tip, stripe, cap, root: CGPath
    let end: CGPoint

    init(_ p: CatPose, _ stride: Stride, hip: CGPoint, centerX: Double, tuck: Double) {
        let x = Double(hip.x), y = Double(hip.y), phase = p.tailPhase
        let rear = -sin(p.body), mid = mix(rear,-sin(p.tail),0.56)
        let trail = mix(mid,-sin(p.tipYaw),0.60)
        let low = max(tuck,p.sit)
        let stream = p.stream
        let quiet = 1-0.65*stream
        // Looking straight at the cat, the foreshortened tail recedes
        // behind the head instead of protruding between the ears.
        let front = smooth(0.685,0.96,cos(p.body))
        let drop = (1-low)*front
        let sway = 4.5*sin(phase-0.56)*quiet
        let curl = 7.3*sin(phase-1.62)*quiet + 2.2*cos(0.47*phase)
        let lift = stride.tailTip - 0.65*stride.hip*stream
        // Ease the entire curve into the available space. Clamping each
        // vertex independently would leave a flat edge on a fast swipe.
        func room(_ value: Double) -> Double {
            let d = value-56
            if abs(d) < 43 { return value }
            return 56 + (d < 0 ? -1 : 1)*(43 + 5*tanh((abs(d)-43)/5))
        }
        // The tip sweeps out around the haunch before it comes to rest.
        let side = mix(mid,rear,low)
        let unfold = smooth(0,0.42,low), settle = smooth(0.23,0.77,low), wrap = smooth(0.61,1,low)
        func fold(_ standing:Double, _ up:Double, _ down:Double, _ rest:Double) -> Double {
            mix(mix(mix(standing,up,unfold),down,settle),rest,wrap)
        }
        let base = CGPoint(x:x+rear*mix(17,13,stream),
                           y:y+mix(-4+0.63*stride.tailBase,1.5,low))
        let bendX = x+mid*mix(25,19.5,stream)+sway+3*p.bank
        let bendY = y-mix(26,12.6,stream)+0.45*lift+0.42*stride.tailBase+13*drop
        let bend = CGPoint(x:room(fold(bendX,x+side*21,x+side*22,x+side*18)),
                           y:fold(bendY,y-12,y+1,80-2*p.sit))
        let dx = fold(mix(0.35*sway,4.6*mid,stream),side*5,side*6,-side*5)
        let dy = fold(-mix(11,5.4,stream)*(1-0.55*drop),-5.5,5,7.5)
        let endX = x+trail*mix(11,36,stream)+curl+4*p.bank
        let endY = y-mix(41,24.5,stream)+2.1*sin(phase-0.9)+lift+mix(33,21.5,stream)*drop
        let restX = centerX+side*mix(-8,9,p.sit)
        let last = CGPoint(x:room(fold(endX,x+side*34,x+side*26,restX)),
                           y:fold(endY,y-24,y+20,82+3*p.sit))
        end = last
        let hookX = mix(last.x+8*trail,mix(bend.x,last.x,0.52),stream)
        let hookY = last.y+mix(-3.7+1.9*sin(phase-1.95),1.65-0.49*stride.tailTip,stream)
        var hook = CGPoint(x:room(fold(hookX,x+side*28,x+side*34,restX+side*10)),
                           y:fold(hookY,y-23,y+15,88+3*p.sit))
        // A projected tuft can double back on itself when the upright
        // and trailing poses blend. Keep its last tangent facing out.
        let vx = last.x-bend.x, vy = last.y-bend.y
        let along = ((last.x-hook.x)*vx+(last.y-hook.y)*vy)/max(1,vx*vx+vy*vy)
        let correction = max(0,0.12-along)
        hook.x -= correction*vx
        hook.y -= correction*vy
        let limit = min(1,0.62*hypot(vx,vy)/max(0.01,hypot(last.x-hook.x,last.y-hook.y)))
        hook.x = mix(last.x,hook.x,limit)
        hook.y = mix(last.y,hook.y,limit)
        let r = 3.5 + 0.72*low, baseRadius = 5.65 + 0.72*low
        cap = CGPath(ellipseIn:CGRect(x:last.x-r,y:last.y-r,width:2*r,height:2*r),transform:nil)
        root = CGPath(ellipseIn:CGRect(x:x-baseRadius,y:y-baseRadius,width:2*baseRadius,height:2*baseRadius),transform:nil)
        // The coat is measured along the arc rather than in screen space.
        var spine = [hip], lengths = [0.0]
        func arc(_ b:CGPoint, _ c:CGPoint, _ d:CGPoint) {
            let a = spine.last!
            for i in 1...12 {
                let u = Double(i)/12, v = 1-u
                let aa = v*v*v, bb = 3*v*v*u, cc = 3*v*u*u, dd = u*u*u
                let q = CGPoint(x:aa*a.x+bb*b.x+cc*c.x+dd*d.x, y:aa*a.y+bb*b.y+cc*c.y+dd*d.y)
                let prev = spine.last!
                lengths.append(lengths.last!+hypot(q.x-prev.x,q.y-prev.y))
                spine.append(q)
            }
        }
        arc(base,CGPoint(x:bend.x-dx,y:bend.y-dy),bend)
        arc(CGPoint(x:bend.x+dx,y:bend.y+dy),hook,last)
        var left = [CGPoint](), right = [CGPoint]()
        let length = max(0.001,lengths.last!)
        for i in spine.indices {
            let a = spine[max(0,i-1)], b = spine[min(i+1,24)]
            let s = lengths[i]/length
            let width = 5.65 - 1.27*smooth(0,0.65,s) - 0.88*smooth(0.78,1,s) + 0.72*low
            let scale = width/max(0.001,hypot(b.x-a.x,b.y-a.y))
            let nx = (a.y-b.y)*scale, ny = (b.x-a.x)*scale
            left.append(CGPoint(x:spine[i].x+nx,y:spine[i].y+ny))
            right.append(CGPoint(x:spine[i].x-nx,y:spine[i].y-ny))
        }
        // End each side in the same round cap, including the coloured tuft.
        func band(_ from:Int, _ to:Int) -> CGPath {
            let path = CGMutablePath()
            path.move(to:left[from])
            for i in from+1...to { path.addLine(to:left[i]) }
            path.addLine(to:right[to])
            for i in (from..<to).reversed() { path.addLine(to:right[i]) }
            path.closeSubpath()
            return path
        }
        silhouette = band(0,24)
        tip = band(19,24)
        stripe = band(13,15)
    }
}
