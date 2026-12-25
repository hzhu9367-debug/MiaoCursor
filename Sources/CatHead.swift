import CoreGraphics
import Foundation

/// Model each side from the crown to the chin. The features turn within
/// the face while the forehead and jaw share one continuous arc.
struct CatHead {
    struct Ear {
        let tip: CGPoint
        let inside: CGPath
        let visibility: Double
    }
    struct Eye {
        let x, y, scale: Double
    }
    let silhouette: CGPath
    let ears: [Ear]
    let eyes: [Eye]
    let noseX, noseY, profile, taper, visibility: Double

    init(_ p: CatPose, _ stride: Stride, run: Double, sway: Double) {
        let yaw = sin(p.face), depth = cos(p.face), t = p.time
        let turn = yaw*yaw
        let side = turn*smooth(-0.62,0.0,depth)
        // Shorten the visible jaw as it turns into profile. Keep the
        // frontal cheeks and let the nape take over on the way out.
        taper = smooth(0.14,0.90,turn)*smooth(-0.60,-0.06,depth)
        profile = side
        visibility = smooth(-0.34,0.04,depth)
        noseX = yaw*(14.55 + 1.90*smooth(0.16,0.78,turn))
        noseY = 7.8 - 3.55*side + p.look.y - 0.60*taper
        let crown = CGPoint(x:-1.75*yaw,y:-16.2+1.2*run)
        let chin = CGPoint(x:(8.3-0.85*taper)*yaw,y:17.45-0.85*turn+0.5*p.sleep-4.4*taper)
        var halves = [[CGPoint]](), auricles = [Ear](), orbits = [Eye]()
        for s in [-1.0,1.0] {
            let u = s*yaw
            let far = smooth(-0.15,1,u)
            let near = smooth(0.0,1,-u)
            let forward = side*far
            let arc = smooth(0.24,0.76,u), nape = taper*near
            func pt(_ x:Double, _ y:Double) -> CGPoint { CGPoint(x:s*x,y:y) }

            // An ear pivots at the base. Keeping the inner triangle in
            // that same frame prevents it sliding off during a flick.
            let beat = t*2.1 + (s < 0 ? 0.7 : 3.7)
            let flick = pow(max(0,cos(beat)),14)*sin(t*23+2*s)*(1-p.sleep)*(1-run)
            let tipX = 17.9-8.0*far-3.7*near-1.8*u*run + 1.55*flick+1.1*p.sleep
            let tipY = -26.4+1.85*far+0.4*near+(2.75-1.76*far)*run+2.3*p.sleep+0.67*stride.ear
                + 0.5*sin(t*2.4+s) + 1.5*flick + 1.1*s*sway
            let inner = 7.0-5.35*far-2.7*near
            let rim = 20.18-5.56*far+0.30*near
            let rootY = -8.4-4.25*far
            let innerY = -15.25+1.1*run
            let temple = mix(21.65-2.85*far-0.48*near-0.87*nape,20.0,arc)
            let cheek = 21.62+0.93*forward-0.70*near
            // In profile the temple-to-chin section is a quarter ellipse.
            // Three 30° cubics share tangents, so there is no separate snout.
            let cx = s*chin.x, rx = temple-cx, ry = chin.y+1.25
            func jaw(_ x:Double, _ y:Double, _ ax:Double, _ ay:Double, _ nx:Double, _ ny:Double) -> CGPoint {
                pt(mix(x,cx+ax*rx,arc)+(nx-x)*nape, mix(y,ay*ry-1.25,arc)+(ny-y)*nape)
            }
            halves.append([
                crown, CGPoint(x:crown.x+s*2.8,y:crown.y),pt(inner-2,innerY-0.6),pt(inner,innerY),
                pt(inner+2.1,innerY-2.1),pt(tipX-3.7,tipY+0.5),pt(tipX-1,tipY),
                pt(tipX+0.8,tipY-0.42),pt(tipX+1.45,tipY+0.5),pt(tipX+1.91,tipY+2.35),
                pt(tipX+2.8+0.8*far,tipY+5.6),pt(rim+0.33-2.8*far,rootY-3.8),pt(rim,rootY),
                pt(rim+0.85+1.44*far,rootY+2.2),pt(temple-(0.14+0.37*far)*(1-arc),-3.7-2*arc),pt(temple,-1.25),
                jaw(temple+0.12+0.3*far,0.85, 1,0.17554, 20.4,0.47),
                jaw(cheek+0.54-0.68*forward,2.8-0.55*forward, 0.9538,0.34798, 19.64,2.37),
                jaw(cheek,4.85, 0.86603,0.5, 19.1,3.98),
                jaw(cheek-1.14+1.41*forward,9.20, 0.77826,0.65202, 17.4,7.75),
                jaw(16.90+4.35*forward,12.43-0.76*forward, 0.65202,0.77826, 13.66,10.2),
                jaw(11.48+5.5*forward,14.9-0.96*forward, 0.5,0.86603, 8,11.1),
                jaw(7.91+5.9*forward,16.53-0.96*forward, 0.34798,0.9538, 4,11.75),
                pt(cx+mix(4.15-1.42*forward,0.17554*rx,arc),chin.y),chin
            ])
            let inset = CGMutablePath()
            inset.move(to:pt(tipX-0.9,tipY+5.4))
            inset.addQuadCurve(to:pt(rim-2.1,rootY-0.12),control:pt(tipX+1.45,tipY+7))
            inset.addQuadCurve(to:pt(inner+2.7,innerY+1.9),control:pt(rim-6,rootY-3.5))
            inset.addQuadCurve(to:pt(tipX-0.9,tipY+5.4),control:pt(tipX-3.6,tipY+6.7))
            auricles.append(Ear(tip:pt(tipX,tipY),inside:inset,visibility:smooth(0.0,0.66,depth-0.79*u)))

            // The eye recedes behind the bridge at a turn. Foreshorten it
            // in its own plane rather than fading a full eye into the fur.
            let az = p.face + s*0.5
            let facing = cos(az)
            let projection = smooth(0.065+0.045*far,0.46+0.16*far,facing)
            let radius = 20.05 - 6.62*near*side - (5.09-1.32*turn)*far
            let offset = 1.68*smooth(0.15,0.58,-u)*(1-smooth(0.61,1,-u))
            let retreat = smooth(0.30,0.55,u)
            let eyeX = (radius+1.40*smooth(0.42,0.84,u))*sin(az)+s*offset-4.0*taper*yaw-s*0.82*retreat
            let eyeY = 2.16+1.45*p.look.y+1.29*u+1.2*p.sleep-0.62*taper
            let width = projection*(0.65+0.35*smooth(0.05,0.85,facing))*(1-0.10*retreat)
            orbits.append(Eye(x:eyeX,y:eyeY,scale:width))
        }
        let outline = CGMutablePath()
        outline.move(to:crown)
        for section in [halves[0],Array(halves[1].reversed())] {
            for i in Swift.stride(from:1,to:section.count,by:3) {
                outline.addCurve(to:section[i+2],control1:section[i],control2:section[i+1])
            }
        }
        outline.closeSubpath()
        silhouette = outline
        ears = auricles
        eyes = orbits
    }
}
