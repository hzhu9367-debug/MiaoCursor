import CoreGraphics
import Foundation

/// Lift the original foot in an arc. The elbow leads on the way out;
/// the pads become visible only when the wrist rolls toward the viewer.
enum CatPaw {
    static func target(from foot: CGPoint, head: CGPoint, side: Double,
                       height h: Double, both: Double, time: Double) -> CGPoint {
        let rise = smooth(0.12,1,h)
        let turn = smooth(0.30,1,h)
        let flex = sin(5.2*time+0.44*side)
        let span = 27.85 - 0.35*both + 0.60*flex
        let reach = mix(foot.x,head.x+side*span,smooth(0.02,0.85,h))
        let arc = side*4.8*4*turn*(1-turn)
        let lift = 4.2+0.85*flex+both*(0.85+1.30*side)
        return CGPoint(x:mix(reach,min(100,max(12,reach+arc)),rise),
                       y:mix(foot.y,head.y+lift,rise))
    }

    // Local coordinates span the four toe lobes and the narrower wrist.
    static let contour: CGPath = {
        let path = CGMutablePath()
        func v(_ x:Double,_ y:Double) -> CGPoint { CGPoint(x:x,y:y) }
        func curve(_ a:Double,_ b:Double,_ c:Double,_ d:Double,_ x:Double,_ y:Double) {
            path.addCurve(to:v(x,y),control1:v(a,b),control2:v(c,d))
        }
        path.move(to:v(-8.0,0.6))
        curve(-8.9,-2.6,-7.9,-5.9,-5.1,-5.65)
        curve(-4.4,-8.3,-1.8,-8.85,-0.22,-7.25)
        curve(1.5,-9.45,4.7,-8.4,5.04,-5.65)
        curve(7.9,-5.8,9.04,-2.55,8.08,0.9)
        curve(7.55,3.2,6.20,4.6,5.0,6.25)
        curve(2.7,8.52,-2.7,8.52,-5.05,6.25)
        curve(-6.8,4.48,-7.5,3.15,-8.0,0.6)
        path.closeSubpath()
        return path
    }()

    static let pad: CGPath = {
        let path = CGMutablePath()
        func v(_ x:Double,_ y:Double) -> CGPoint { CGPoint(x:x,y:y) }
        path.move(to:v(0,-1.4))
        for s in [1.0,-1.0] {
            let a = v(1.87*s,-1.4), b = v(2.02*s,0.09), c = v(3.28*s,1.11)
            let d = v(5.7*s,3.1), e = v(3.6*s,5.86), f = v(1.34*s,4.83)
            if s > 0 {
                path.addCurve(to:c,control1:a,control2:b)
                path.addCurve(to:f,control1:d,control2:e)
                path.addCurve(to:v(-1.34,4.83),control1:v(0.4,4.46),control2:v(-0.4,4.46))
            } else {
                path.addCurve(to:c,control1:e,control2:d)
                path.addCurve(to:v(0,-1.4),control1:b,control2:a)
            }
        }
        path.closeSubpath()
        return path
    }()

    static let toes: [(x:Double,y:Double,rx:Double,ry:Double,angle:Double)] = [
        (-5.25,-1.67,1.32,1.86,-0.44),(-1.94,-4.12,1.44,1.94,-0.23),
        (1.8,-4.36,1.44,1.96,0.18),(5.16,-1.80,1.33,1.87,0.40)
    ]
}
