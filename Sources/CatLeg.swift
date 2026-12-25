import CoreGraphics
import Foundation

/// A single closed outline, from the shoulder or haunch down to the sole.
/// Coordinates along the leg drive the muscle shape. The paw has its own
/// orientation, so it can roll forward without rotating the ground plane.
struct CatLeg {
    let silhouette: CGPath
    let sock: CGPath
    let crease: CGPath
    let foot: CGPoint
    let front: Bool
    let near, raised: Double

    init(root: CGPoint, foot: CGPoint, front: Bool, side: Double, facing: Double,
         depth: Double, paw: Stride.Paw, raised: Double, tuck: Double, grip: Double) {
        self.foot = foot
        self.front = front
        self.raised = raised
        self.near = smooth(-10,8,depth)

        let dx = Double(foot.x-root.x), dy = Double(foot.y-root.y)
        let length = hypot(dx,dy)
        let angle = atan2(-dx,dy)
        let cosine = cos(angle), sine = sin(angle)
        // Fade directional asymmetry as the leg foreshortens or lifts to tap.
        let visible = smooth(3,14,length)
        let free = (1-raised)*(1-tuck)*(1-grip)
        let active = visible*free
        let forward = facing*active
        let spread = (1-abs(facing))*side*active
        let lift = smooth(0,12,paw.lift)
        let plant = (1-smooth(0,6,paw.lift))*active
        let reach = smooth(13,31,length)
        let bend = paw.bend*forward
        let shoulder = mix(5.8,front ? 10.4 : 11.3,active) - 1.6*active*abs(sine)
        let knee = (front ? 0.21 : 0.36)*bend - 0.5*spread + raised*side*3
        let wrist = (front ? -1.6 : -2.2)*forward*(1-0.55*reach) - 0.28*spread
        let ankle = mix(5.3,front ? 5.7 : 6.05,active)
        let waistY = length * (front ? 0.62 : 0.65)
        let rootY = length*0.09
        func leg(_ u: Double, _ v: Double) -> CGPoint {
            var x = root.x+cosine*u-sine*v, y = root.y+sine*u+cosine*v
            if raised > 0 {
                // A waving paw travels around the cheek, leaving the eye clear.
                let t = unit(v/max(1,length))
                let sweep = 4*t*(1-t)*raised
                x += side*6.0*sweep
                y += 1.6*sweep
                x = min(108,max(4,x))
            }
            return CGPoint(x:x,y:y)
        }

        // A planted pad spreads sideways. A free paw curls at the wrist,
        // then points along the leg at full extension.
        let level = smooth(0.04,0.86,cosine)
        let toeAngle = angle*(1-level*(0.61*plant+0.16*active*(1-lift))) + forward*lift*0.12
        let ca = cos(toeAngle), sa = sin(toeAngle)
        let protrude = 0.98*forward*(1-0.66*reach) + 0.32*spread
        let width = mix(5.2,front ? 5.9 : 6.15,active) + 0.75*plant
        let height = 5.25 + active*0.55 - 0.57*plant
        func pad(_ u: Double, _ v: Double) -> CGPoint {
            let x = u*width+protrude, y = v*height
            return CGPoint(x:foot.x+ca*x-sa*y,y:foot.y+sa*x+ca*y)
        }
        let outer = CGMutablePath()
        let seam = CGMutablePath()
        let toes = CGMutablePath()
        let top = leg(0,rootY-shoulder*0.56)
        outer.move(to:top)

        // Build the two flanks separately. A foreleg has a concave wrist
        // above the leading toes. A hind leg carries a deep, forward thigh
        // and a hock that turns back before the heel.
        for s in [1.0,-1.0] {
            let leading = (1+s*forward)*0.5
            let upper = leg(s*shoulder,rootY)
            let topControl = leg(s*shoulder*0.66,rootY-shoulder*0.56)
            let upperControl = leg(s*shoulder-0.16*knee,rootY-shoulder*0.29)
            let waistX = wrist+s*ankle
            let waist = leg(waistX,waistY)
            let belly = leg(s*shoulder+0.32*knee,length*(front ? 0.32 : 0.39))
            let slope = s*(front ? 1.25 : 1.95)*(1-leading) + 0.7*forward
            let taper = leg(waistX+slope,waistY-length*0.15)
            let wristControl = leg(waistX-slope,waistY+length*0.15)
            let toeControl = pad(s,-0.64-leading*0.21)
            let toe = pad(s,0.02)
            let round = pad(s,0.70)
            let sole = pad(s*0.56,1)
            if s > 0 {
                outer.addCurve(to:upper,control1:topControl,control2:upperControl)
                outer.addCurve(to:waist,control1:belly,control2:taper)
                outer.addCurve(to:toe,control1:wristControl,control2:toeControl)
                outer.addCurve(to:pad(0,1),control1:round,control2:sole)
            } else {
                outer.addCurve(to:toe,control1:sole,control2:round)
                outer.addCurve(to:waist,control1:toeControl,control2:wristControl)
                outer.addCurve(to:upper,control1:taper,control2:belly)
                outer.addCurve(to:top,control1:upperControl,control2:topControl)
            }
        }
        outer.closeSubpath()
        // The sock is clipped to the same toe contour, including at contact.
        toes.move(to:pad(-1.55,-0.45))
        toes.addCurve(to:pad(1.55,-0.52),control1:pad(-0.62,-1.1),control2:pad(0.42,-0.16))
        toes.addLine(to:pad(1.55,1.5))
        toes.addLine(to:pad(-1.55,1.5))
        toes.closeSubpath()
        let edge = (front ? -1.0 : 1.0)*facing
        let start = leg(knee*0.16+edge*shoulder*0.94,length*0.29)
        let tip = leg(wrist+edge*ankle*0.97,waistY+length*0.12)
        let bow = wrist*0.5+edge*shoulder*0.78
        seam.move(to:start)
        seam.addQuadCurve(to:tip,control:leg(bow+1.1*edge,length*0.45))
        seam.addQuadCurve(to:start,control:leg(bow-0.6*edge,length*0.45))
        seam.closeSubpath()
        silhouette = outer
        sock = toes
        crease = seam
    }
}

extension CatLeg {
    /// Build tiny fillets at the concave joins under the chest and belly.
    /// Sampling the outside contour keeps a hidden leg from bridging the
    /// gap between two visible ones when the cat changes direction.
    static func joins(_ body: CGPath, _ rump: CGPath, legs: [CatLeg], centerY: Double) -> CGPath {
        let joins = CGMutablePath()
        // All six contours run clockwise on the flipped drawing surface.
        // Combining them once avoids five successive boolean operations.
        let contour = CGMutablePath()
        contour.addPath(body)
        contour.addPath(rump)
        for leg in legs { contour.addPath(leg.silhouette) }
        let flat = contour.normalized(using:.winding).flattened(threshold:0.09)
        var points = [CGPoint]()
        flat.applyWithBlock { e in
            switch e.pointee.type {
            case .moveToPoint, .addLineToPoint:
                points.append(e.pointee.points[0])
            case .closeSubpath:
                if points.count > 2 && points.first == points.last { points.removeLast() }
                Self.roundJoins(points,into:joins,centerY:centerY)
                points.removeAll(keepingCapacity:true)
            default: break
            }
        }
        return joins
    }

    private static func roundJoins(_ pts: [CGPoint], into joins: CGMutablePath, centerY: Double) {
        let count = pts.count
        guard count >= 3 else { return }
        // When the paws overlap, a tiny enclosed gap can flash white for
        // one frame. Fill just these pinholes, leaving open arches alone.
        if count < 32 {
            var area = 0.0
            for i in pts.indices {
                let a = pts[i], b = pts[(i+1)%count]
                area += a.x*b.y-a.y*b.x
            }
            if area < 0 && area > -24 {
                let hole = CGMutablePath()
                hole.addLines(between:pts)
                hole.closeSubpath()
                joins.addPath(hole)
                joins.addPath(hole.copy(strokingWithWidth:1.2,lineCap:.round,lineJoin:.round,miterLimit:1))
                return
            }
        }
        func along(_ start: Int, _ step: Int, _ distance: Double) -> CGPoint {
            var i = start, left = distance
            for _ in 0..<min(count,9) {
                let j = (i+count+step)%count
                let a = pts[i], b = pts[j]
                let length = hypot(b.x-a.x,b.y-a.y)
                if left <= length {
                    let t = left/length
                    return CGPoint(x:mix(a.x,b.x,t),y:mix(a.y,b.y,t))
                }
                left -= length
                i = j
            }
            return pts[i]
        }
        for i in pts.indices {
            let p = pts[i]
            guard p.y > centerY-3 else { continue }
            let a = pts[(i+count-1)%count], b = pts[(i+1)%count]
            let ux = a.x-p.x, uy = a.y-p.y, vx = b.x-p.x, vy = b.y-p.y
            let cross = ux*vy-uy*vx
            if cross <= 0 { continue }
            let turn = atan2(cross,-ux*vx-uy*vy)
            let radius = 4.7*smooth(0.13,1.32,turn)*smooth(centerY-3,centerY+5,p.y)
            if radius < 0.04 { continue }
            let from = along(i,-1,radius), to = along(i,1,radius)
            joins.move(to:from)
            joins.addQuadCurve(to:to,control:p)
            // Overlap both neighbours inside their painted areas. Ending
            // exactly on the border leaves a light antialiasing seam.
            let ax = (from.y-p.y)*0.45, ay = (p.x-from.x)*0.45
            let bx = (p.y-to.y)*0.45, by = (to.x-p.x)*0.45
            joins.addLine(to:CGPoint(x:to.x+bx,y:to.y+by))
            joins.addLine(to:CGPoint(x:p.x+ax+bx,y:p.y+ay+by))
            joins.addLine(to:CGPoint(x:from.x+ax,y:from.y+ay))
            joins.closeSubpath()
        }
    }
}
