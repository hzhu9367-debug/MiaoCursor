import AppKit

/// Artwork in a 112 pt square, y pointing down. The ear tip is the click hotspot.
/// Cat art, menus, previews and icon are all rendered from the same joint positions.
struct Kitten {
    static let tip = CGPoint(x: 14, y: 27)
    let coat: Coat
    let fur, dark, patch, eyes, nose, ear: CGColor
    private let white = NSColor.white.cgColor, ink = NSColor(hex:"16131D").cgColor
    private let orange = NSColor(hex:"ED8D39").cgColor, gold = NSColor(hex:"FFCA50").cgColor
    private let pink = NSColor(hex:"FF929A").cgColor

    init(_ cat: Coat) {
        coat = cat
        fur = NSColor(hex:cat.coat).cgColor
        dark = NSColor(hex:cat.shadow).cgColor
        patch = NSColor(hex:cat.mark).cgColor
        eyes = NSColor(hex:cat.eyes).cgColor
        nose = NSColor(hex:cat.nose).cgColor
        ear = NSColor(hex:cat.ear).cgColor
    }
    func draw(_ c: CGContext, action a: CatAction, time t: Double,
              gaze: CGPoint = .zero, marker: Bool = false, muted: Bool = false) {
        draw(c,pose:.still(a,time:t,gaze:gaze),marker:marker,muted:muted)
    }
    func draw(_ c: CGContext, pose p: CatPose, marker: Bool = false, muted: Bool = false) {
        let t = p.time, stride = Stride(p)
        let nap = p.sleep, ball = p.curl, flop = p.dizzy
        let tuck = 1-(1-nap)*(1-ball)
        let grab = p.drag, sit = p.sit, shake = p.shake
        let talk = muted ? 0.0 : p.meow
        let wave = sin(t*3.04)*(1-p.step)
        let run = p.sprint*p.step*(1-tuck)*(1-sit)
        let yaw = p.body, f = sin(yaw), z = cos(yaw)
        let sway = sin(t*35)*shake
        let x0 = 54 + stride.shift*f + 3*sway
        let y0 = 63 + wave + stride.center + 5*nap + 5*sit
        let stretch = stride.stretch
        let side = abs(f)
        let centerY = y0+1
        let faceAngle = p.face
        let lookX = sin(faceAngle), lookZ = cos(faceAngle)
        let headX = x0 + f*(20+stretch*0.84)*(1-0.30*ball) + 1.9*lookX + 1.7*sway
        let headY = 48.5 + 6*z + 0.75*wave + stride.head + run*1.4 + 16*nap + 6*ball + 6*grab - talk*3.5
        let blink = max(nap,max(p.blink,talk*smooth(-0.7,0.25,sin(t*12))))
        func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x:x,y:y) }
        func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> CGPath {
            CGPath(ellipseIn: CGRect(x:x-rx,y:y-ry,width:rx*2,height:ry*2), transform:nil)
        }
        func shape(_ start: CGPoint, _ segments: [[Double]]) -> CGPath {
            let path = CGMutablePath()
            path.move(to:start)
            for s in segments {
                if s.count == 6 {
                    path.addCurve(to:point(s[4],s[5]),control1:point(s[0],s[1]),control2:point(s[2],s[3]))
                } else if s.count == 4 {
                    path.addQuadCurve(to:point(s[2],s[3]),control:point(s[0],s[1]))
                } else { path.addLine(to:point(s[0],s[1])) }
            }
            return path
        }
        func fill(_ p: CGPath, _ color: CGColor) {
            c.setFillColor(color); c.addPath(p); c.fillPath()
        }
        func line(_ p: CGPath, _ color: CGColor, _ width: Double) {
            c.setStrokeColor(color); c.setLineWidth(width); c.addPath(p); c.strokePath()
        }
        func rotate(_ theta: Double, _ x: Double, _ y: Double) {
            c.translateBy(x:x,y:y); c.rotate(by:theta); c.translateBy(x:-x,y:-y)
        }
        func text(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ color: CGColor) {
            let attr: [NSAttributedString.Key:Any] = [
                .font: NSFont.systemFont(ofSize:size,weight:.black),
                .foregroundColor: NSColor(cgColor:color) ?? .black]
            let str = NSAttributedString(string:s,attributes:attr)
            let ct = CTLineCreateWithAttributedString(str)
            c.saveGState()
            c.textMatrix = .identity; c.translateBy(x:x,y:y); c.scaleBy(x:1,y:-1)
            c.textPosition = CGPoint(x:-CTLineGetTypographicBounds(ct,nil,nil,nil)/2,y:0)
            CTLineDraw(ct,c); c.restoreGState()
        }

        c.saveGState()
        c.setLineCap(.round); c.setLineJoin(.round)
        func opacity(_ alpha: Double, _ draw: ()->Void) {
            guard alpha > 0.001 else { return }
            c.saveGState(); c.setAlpha(unit(alpha)); draw(); c.restoreGState()
        }
        // A perspective projection of four separate paws. During support a paw
        // moves back relative to the body. It only lifts on its return stroke.
        struct Leg {
            let curve: CGPath
            let foot: CGPoint
            let pad: CGPath
            let front: Bool
            let near: Double
            let raised: Double
            let width: Double
        }
        var legs = [Leg]()
        for fore in [false,true] {
            for sideSign in [-1.0,1.0] {
                let front = fore ? 1.0 : -1.0
                let paw = stride.paw(fore:fore,side:sideSign)
                let raise = fore ? (sideSign < 0 ? p.left : p.right) : 0
                let shoulder = front*(13+stretch*0.88)*(1-0.28*sit)
                let width = sideSign*8.5
                let bx = x0 + f*shoulder + z*width
                let rootY = centerY - stride.center + (fore ? stride.shoulder : stride.hip)
                let by = rootY + 0.34*(z*shoulder-f*width) + 2.2*front
                let footU = mix(paw.forward-stride.shift,front*9,tuck)
                let footV = width*(1-0.42*tuck)
                var fx = x0+f*footU+z*footV
                var fy = 86-paw.lift+0.35*(z*footU-f*footV)
                fy = mix(fy,y0+7,tuck)
                if fore {
                    let reach = mix(1,0.2,raise)
                    fx = mix(fx,headX+sideSign*5+f*9,grab*reach)
                    fy = mix(fy,headY+25+2*sin(t*10),grab*reach)
                    let toward = unit((headX+30*sideSign-10)/92)
                    fx = mix(fx,10+92*toward,smooth(0,0.61,raise))
                    fy = mix(fy,headY-12+2*sin(13*t),smooth(0.16,1,raise))
                } else {
                    fx = mix(fx,x0+f*(-9)+z*width,sit)
                    fy = mix(fy,84,sit)
                }
                let elbow = paw.bend
                let midX = mix((bx+fx)*0.5 + f*elbow,fx+sideSign*7,raise)
                let midY = mix((by+fy)*0.5 + 2 + elbow*z*0.3,by+6,raise)
                // A folded wrist or hock straightens as the leg reaches.
                // At rest the two controls reproduce the original quadratic.
                let flex = run*(1-raise)*(1-grab)*smooth(2,14,paw.lift)
                let kx = f*(fore ? -5.5 : 8)*flex
                let ky = z*(fore ? -2 : 2.8)*flex
                let c1x = mix(bx,midX,2/3.0) + kx, c1y = mix(by,midY,2/3.0) + ky
                let c2x = mix(fx,midX,2/3.0) - kx, c2y = mix(fy,midY,2/3.0) - ky + 4.2*flex
                let path = shape(point(bx,by),[[c1x,c1y,c2x,c2y,fx,fy]])
                let radius = fore ? 5.2 : 5.85
                legs.append(Leg(curve:path,foot:point(fx,fy),pad:oval(fx,fy,radius,radius),front:fore,
                     near:smooth(-10,8,z*shoulder-f*width),raised:raise,width:radius*2))
            }
        }
        // Tail follows the hips with delayed heading and progressively more flex
        // towards the tip. Build a tapered ribbon around the curved centerline.
        let tx = -sin(p.tail), trail = mix(tx,-f,0.36)
        let hipX = x0-f*(16+0.82*stretch), hipY = y0-z*6+1 + stride.hip-stride.center
        let swing = sin(p.tailPhase)
        let low = max(sit,tuck)
        let stream = max(run,grab)
        let arch = mix(44,25,stream)+12*run
        let trailingX = mix(8,32,stream)*trail
        let wind = (7*swing + 4*cos(p.tailPhase*0.45))*(1-0.68*run) + 4*p.bank
        let tipX = mix(hipX+trailingX+wind,hipX+trail*17,sit)
        let tipY = hipY-arch+7*stream+3*sin(p.tailPhase+0.4) + stride.tailTip - 0.72*run*stride.hip
        func tailX(_ x: Double) -> Double {
            let d = x-56
            if abs(d) < 42 { return x }
            return 56 + (d < 0 ? -1 : 1)*(42 + 8*tanh((abs(d)-42)/8))
        }
        let targetX = mix(tailX(tipX),x0-trail*6,tuck)
        let targetY = mix(tipY,81,low)
        let c1x = hipX + trail*(19-6*run)
        let c1y = hipY + mix(-2-4*run,7,low) + stride.tailBase
        let c2x = mix(tailX(hipX+trail*(32-9*run)+wind*0.2),x0+trail*46,low)
        let c2y = mix(tipY+5+10*run+stride.tailBase,91,low)
        var spine = [CGPoint]()
        for i in 0...16 {
            let u = Double(i)/16, v = 1-u
            let s = sin(.pi*u)
            let whip = (4.2-2.8*run)*s*sin(p.tailPhase-3*u)
            let x = v*v*v*hipX + 3*v*v*u*c1x + 3*v*u*u*c2x + u*u*u*targetX + whip
            let y = v*v*v*hipY + 3*v*v*u*c1y + 3*v*u*u*c2y + u*u*u*targetY
            spine.append(point(min(106,max(6,x)),y))
        }
        func ribbon(from start:Int) -> CGPath {
            let path = CGMutablePath()
            var opposite = [CGPoint]()
            for i in start..<spine.count {
                let a = spine[max(i-1,0)], b = spine[min(i+1,16)]
                let d = max(0.001,hypot(b.x-a.x,b.y-a.y))
                let w = 5.9 - 4.1*pow(Double(i)/16,1.5) + low*1.5
                let m = spine[i], nx = (a.y-b.y)*w/d, ny = (b.x-a.x)*w/d
                let edge = point(m.x+nx,m.y+ny)
                if i == start { path.move(to:edge) } else { path.addLine(to:edge) }
                opposite.append(point(m.x-nx,m.y-ny))
            }
            for vertex in opposite.reversed() { path.addLine(to:vertex) }; path.closeSubpath()
            return path
        }
        let tail = ribbon(from:0), tailTip = ribbon(from:12)
        let rx = 17+side*(12.5+stretch)+3*nap-3*sit
        let ry = 15.7+2*(1-side)+2*nap+2*sit-0.32*stretch+0.7*wave
        // The lumbar curve bows *between* the two girdles. The shoulder
        // can take weight while the pelvis is still sweeping over it.
        let tilt = 0.74*f*(stride.shoulder-stride.hip)
        let bow = stride.arch*(0.4+0.6*side)
        let broad = 0.552285 + 0.10*run
        let torso = CGMutablePath()
        func rib(_ x: Double, _ y: Double, _ curve: Double) -> CGPoint {
            point(x0+rx*x, centerY+tilt*x+ry*y-curve*bow)
        }
        torso.move(to:rib(0,-1,1))
        torso.addCurve(to:rib(1,0,0),control1:rib(broad,-1,1),control2:rib(1,-broad,0))
        torso.addCurve(to:rib(0,1,1.3),control1:rib(1,broad,0),control2:rib(broad,1,1.3))
        torso.addCurve(to:rib(-1,0,0),control1:rib(-broad,1,1.3),control2:rib(-1,broad,0))
        torso.addCurve(to:rib(0,-1,1),control1:rib(-1,-broad,0),control2:rib(-broad,-1,1))
        torso.closeSubpath()
        let haunchX = x0-f*(12+0.82*stretch)
        let haunchY = centerY-0.5-4*z + stride.hip-stride.center - 0.42*bow
        let second = oval(haunchX,haunchY,15+nap*3,ry-1)
        let raisedMax = max(p.left,p.right)
        opacity(nap) { fill(oval(54,86,44*nap,9*nap),gold) }
        let spin = p.roll - (.pi/2 - sin(13*t)*0.10)*flop
        rotate(spin,54,58)
        let compress = 1-ball*0.23-flop*0.05
        c.translateBy(x:54,y:58); c.scaleBy(x:compress,y:compress); c.translateBy(x:-54,y:-58)
        for outline in [true,false] {
            func body(_ path: CGPath, _ color: CGColor) {
                if outline { line(path,white,4.8); fill(path,white) }
                else { fill(path,color) }
            }
            func limb(_ path: CGPath, _ width: Double, _ color: CGColor) {
                line(path,outline ? white : color, width + (outline ? 4.8 : 0))
            }
            func drawTail() {
                body(tail,fur)
                let end = spine[16]
                if !outline && coat.pattern != .solid { fill(tailTip,patch) }
                let r = 1.8+low*1.5
                body(oval(end.x,end.y,r,r),coat.pattern == .solid ? fur : patch)
            }
            drawTail()
            for l in legs {
                limb(l.curve,l.width,dark)
                // In a head-on view the projected wrist can fold back along
                // the stroke. Give each paw a round end even at that cusp.
                body(l.pad,dark)
            }
            body(torso,fur); body(second,fur)
            func markings() {
                guard coat.pattern != .solid else { return }
                c.saveGState()
                c.addPath(torso); c.addPath(second); c.clip()
                switch coat.pattern {
                case .tabby:
                    for n in [-1.0,0,1] {
                        let x = x0-f*(8+stretch*0.6)+n*(7+0.35*stretch)
                        let y = centerY+tilt*(x-x0)/rx-bow
                        fill(shape(point(x-3,y-ry-5),[[x+1,y+10,x+4,y-ry-5]]),patch)
                    }
                case .calico:
                    fill(oval(x0-f*(5+0.35*stretch),centerY-11-bow,11+0.4*stretch,13),patch)
                    fill(oval(haunchX-f*9,haunchY-5.5+4*z,11,11),orange)
                case .tuxedo: fill(oval(x0+f*(14+stretch),centerY+7+stride.shoulder-stride.center,11,10),white)
                default: break
                }
                c.restoreGState()
            }
            if !outline { markings() }
            for l in legs {
                if l.near > 0.001 && !outline {
                    opacity(l.near*(1-tuck)) { line(l.curve,fur,l.width); fill(l.pad,fur) }
                }
                if !outline && coat.pattern == .tuxedo {
                    opacity((1-tuck)*(1-l.raised)) { fill(oval(l.foot.x,l.foot.y,5,4.7),white) }
                }
            }
            if !outline {
                opacity(grab) {
                    let x = headX+f*8, y = min(97,headY+32+2*sin(t*10))
                    c.saveGState(); c.translateBy(x:x,y:y); c.scaleBy(x:grab,y:grab)
                    fill(oval(0,0,10,10),gold)
                    rotate(sin(t*6)*0.55,0,0)
                    for d in [-3.0,2] { line(shape(point(-5+d,5),[[-4+d,-3,4+d,-6]]),orange,1.6) }
                    c.restoreGState()
                }
            }
            // The face rotates around a rounded skull. The far eye and ear
            // recede gradually as the animal turns into profile.
            c.saveGState()
            c.translateBy(x:headX,y:headY)
            c.rotate(by:-nap*0.13 + talk*0.12 + sway*0.045 + p.bank*0.13 + f*(stride.nod-0.055*run))
            c.scaleBy(x:1-0.09*abs(lookX), y:1-0.04*nap-0.04*run)
            let ears = 18.2 - 6.3*abs(lookX)
            let flick = 3.1*pow(max(0,cos(2.1*t)),18)*sin(25*t) + 1.8*sway
            let leftY = -25 + 3.1*run + 2.1*lookX + flick + stride.ear
            let rightY = -25 + 3.1*run - 2.1*lookX + 1.4*cos(4*t) + stride.ear
            let leftX = -ears - lookX*(2+3*run), rightX = ears - lookX*(2+3*run)
            let head = shape(point(-22,-4),[
                [-22,-12,leftX-2,leftY+2,leftX,leftY],
                [leftX+2,leftY-2,-9,-17,-6,-14],
                [-3,-15,3,-15,6,-14],
                [11,-19,rightX-2,rightY-2,rightX,rightY],
                [rightX+2,rightY+1,22,-10,22,-4],
                [30,14,13,20,0,20],[-14,20,-30,13,-22,-4]])
            body(head,fur)
            if !outline {
                c.saveGState(); c.addPath(head); c.clip()
                if coat.pattern == .calico {
                    fill(oval(leftX,-13,16,16),orange); fill(oval(rightX,-12,18,18),patch)
                }
                if coat.pattern == .tabby {
                    for i in [-1.0,0,1] {
                        let x = lookX*8+i*7
                        fill(shape(point(x-3,-18),[[x+1,2-abs(i)*5,x+3,-18]]),patch)
                    }
                }
                let faceVis = smooth(-0.46,0.1,lookZ)
                if coat.pattern == .tuxedo {
                    opacity(faceVis) {
                        fill(shape(point(19*lookX,-2),[[28*lookX-8,10,-20,17],[0,30],[20,17],[28*lookX+8,10,19*lookX,-2]]),white)
                    }
                }
                opacity(smooth(-0.3,0.5,lookZ)) {
                    fill(shape(point(leftX+2,leftY+6),[[-18,-7],[-10,-12]]),ear)
                    fill(shape(point(rightX-2,rightY+6),[[10,-12],[18,-7]]),ear)
                }
                for hand in [-1.0,1.0] {
                    let az = faceAngle + hand*0.49
                    let facing = cos(az)
                    if facing < -0.09 { continue }
                    let x = (21.6 - 2.3*abs(lookX))*sin(az)
                    let y = 2.3 + 1.8*p.look.y + 1.4*hand*lookX + 1.2*nap
                    c.saveGState()
                    c.translateBy(x:x,y:y)
                    c.scaleBy(x:0.38+0.62*smooth(-0.1,0.88,facing),y:1)
                    c.setAlpha(smooth(-0.09,0.22,facing))
                    let size = 5.95+0.55*max(grab,shake,raisedMax)
                    let open = (1-blink)*(1-flop)
                    if open > 0.015 {
                        c.saveGState(); c.scaleBy(x:1,y:open)
                        fill(oval(0,0,size+0.65,size+1.6),ink)
                        fill(oval(0,0,size,size+0.9),eyes)
                        let pupil = p.look.x*1.1 + lookX*0.65
                        fill(oval(pupil,p.look.y*0.7,3.65,5.2),ink)
                        fill(oval(pupil-1.15,-2.7+p.look.y*0.7,1.15,1.15),white)
                        c.restoreGState()
                    }
                    let lidColor = (coat.pattern == .solid || coat.pattern == .tuxedo) ? eyes : ink
                    if blink > 0.01 {
                        line(shape(point(-5,0),[[0,4*blink-9*talk,5,0]]),lidColor,2.6*blink)
                    }
                    if flop > 0.01 {
                        line(shape(point(-3,-3),[[3,3]]),lidColor,2.6*flop)
                        line(shape(point(-3,3),[[3,-3]]),lidColor,2.6*flop)
                    }
                    c.restoreGState()
                }
                opacity(faceVis) {
                    let noseX = 20*lookX, noseY = 8 + p.look.y*1.25
                    fill(shape(point(noseX-2,noseY),[[noseX,noseY-1.4,noseX+2,noseY],[noseX,noseY+2.4]]),nose)
                    if talk > 0.01 {
                        fill(oval(noseX,noseY+5.1,4.5*talk,(3.6+sin(t*17))*talk),ink)
                        fill(oval(noseX,noseY+6,3.4*talk,(2+sin(t*17)*0.6)*talk),pink)
                    }
                }
                c.restoreGState()
            }
            c.restoreGState()
            if !outline {
                opacity(smooth(-0.26,-0.83,z)) { fill(torso,fur); markings() }
                opacity(max(smooth(-0.26,-0.83,z),tuck)) {
                    fill(tail,fur)
                    opacity(tuck) { fill(tail,dark) }
                    let end = spine[16], r = 1.8+low*1.5
                    if coat.pattern != .solid { fill(tailTip,patch) }
                    fill(oval(end.x,end.y,r,r),coat.pattern == .solid ? dark : patch)
                }
            }
            // Only the original forelegs lift. Returning paws remain attached
            // to the shoulder instead of appearing as extra limbs.
            for l in legs where l.front && l.raised > 0.01 {
                let x = l.foot.x, y = l.foot.y, h = l.raised
                if !outline { opacity(smooth(0.38,0.85,h)) { line(l.curve,fur,l.width) } }
                body(oval(x,y,5.2+1.9*h,5.2+2.3*h),fur)
                if !outline {
                    fill(oval(x,y+1.3,3*h,2.5*h),pink)
                    for j in [-1.0,0,1] { fill(oval(x+j*3,y-3+abs(j),h,1.3*h),pink) }
                }
            }
        }
        c.restoreGState()
        if p.meow > 0.005 {
            opacity(p.meow) {
                let scale = (1+0.04*sin(13*t))*p.meow
                c.saveGState(); c.translateBy(x:48,y:14); c.scaleBy(x:scale,y:scale)
                fill(oval(0,0,27,11),white); line(oval(0,0,27,11),ink,2.1)
                fill(shape(point(-10,9),[[-13,15],[-2,10]]),ink)
                text(muted ? "..." : "MEOW!",0,4,11.4,ink); c.restoreGState()
            }
        }
        if nap > 0.01 {
            for i in 0...2 {
                let v = (t*0.45 + Double(i)/3).truncatingRemainder(dividingBy:1)
                opacity(nap*smooth(0,0.12,v)*smooth(1,0.78,v)) {
                    text("z",52+17*v,46-29*v,11+6*v,NSColor(hex:"8C8499").cgColor)
                }
            }
        }
        opacity(sit) {
            for i in 0...2 {
                fill(oval(28+Double(i)*10,15-3*sin(t*7-Double(i)*1.7),3.3,3.3),gold)
            }
        }
        opacity(max(flop,shake)) {
            for sign in [-1.0,1.0] {
                let x = 52+sign*(25+3*wave)
                let y = 15+5*flop+sign*4*sin(10*t)
                fill(shape(point(x-6,y),[[x-1,y-1],[x,y-8],[x+2,y-1],[x+7,y],[x+2,y+2],[x,y+7],[x-2,y+2]]),gold)
            }
        }
        if marker { drawMarker(c,at:Self.tip) }
    }

    func drawMarker(_ c: CGContext, at pt:CGPoint) {
        c.saveGState()
        c.translateBy(x:pt.x,y:pt.y)
        c.setLineJoin(.round)
        let tip = CGMutablePath()
        tip.move(to:.zero); tip.addLine(to:CGPoint(x:9.4,y:5.3))
        tip.addLine(to:CGPoint(x:5.2,y:7)); tip.addLine(to:CGPoint(x:3.1,y:11.1)); tip.closeSubpath()
        c.setStrokeColor(white); c.setLineWidth(5); c.addPath(tip); c.strokePath()
        c.setStrokeColor(ink); c.setLineWidth(2.4); c.addPath(tip); c.strokePath()
        c.setFillColor(gold); c.addPath(tip); c.fillPath()
        c.restoreGState()
    }
}
