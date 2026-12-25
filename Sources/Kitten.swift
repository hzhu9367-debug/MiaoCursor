import AppKit

/// Artwork in a 112 pt square, y pointing down. The ear tip is the click hotspot.
/// Cat art, menus, previews and icon are all rendered from the same joint positions.
struct Kitten {
    static let tip = CGPoint(x: 14, y: 27)
    let coat: Coat
    let fur, dark, patch, eyes, nose, ear: CGColor
    private let white = NSColor.white.cgColor, ink = NSColor(hex:"16131D").cgColor
    private let orange = NSColor(hex:"ED8D39").cgColor, gold = NSColor(hex:"FFCA50").cgColor
    private let pawPink: CGColor
    private let pink = NSColor(hex:"FF929A").cgColor

    init(_ cat: Coat) {
        coat = cat
        pawPink = NSColor(hex:cat.pattern == .tabby ? "A63944" : "FF929A").cgColor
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
        let raisedMax = max(p.left,p.right), both = min(p.left,p.right)
        let support = smooth(0.05,0.95,raisedMax)
        let yaw = p.body-(0.38*support+0.12*both)*sin(p.body)
        let f = sin(yaw), z = cos(yaw)
        let sway = sin(t*35)*shake
        let x0 = 54 + stride.shift*f + 3*sway
        let y0 = 63 + wave + stride.center + 5*nap + 5*sit
        let stretch = stride.stretch
        let side = abs(f)
        let centerY = y0+1
        let faceAngle = p.face
        let lookX = sin(faceAngle)
        let headX = x0 + f*(20+stretch*0.84)*(1-0.30*ball) + 1.9*lookX + 1.7*sway + 1.4*(p.left-p.right)
        let headY = 48.5 + 6*z + 0.75*wave + stride.head + run*1.4 + 16*nap + 6*ball + 6*grab - talk*3.5 - 1.1*support - 2.2*both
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
        var legs = [CatLeg]()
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
                    if raise > 0 {
                        let lifted = CatPaw.target(from:point(fx,fy),head:point(headX,headY),side:sideSign,
                                                   height:raise,both:both,time:t)
                        fx = lifted.x; fy = lifted.y
                    }
                } else {
                    fx += 4.6*sideSign*both
                    fy += 5.5*both
                    fx = mix(fx,x0+f*(-9)+z*width,sit)
                    fy = mix(fy,84,sit)
                }
                legs.append(CatLeg(root:point(bx,by),foot:point(fx,fy),front:fore,
                                    side:sideSign,facing:f,depth:z*shoulder-f*width,paw:paw,
                                    raised:raise,tuck:tuck,grip:fore ? grab : 0))
            }
        }
        // Keep the tail attached to the hips as the chest turns toward the click.
        let hip = point(x0-sin(p.body)*(16+0.82*stretch+5*support), y0-z*6+1+stride.hip-stride.center)
        let tail = CatTail(p,stride,hip:hip,centerX:x0,tuck:tuck)
        let skull = CatHead(p,stride,run:run,sway:sway)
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
        let joins = CatLeg.joins(torso,second,legs:legs,centerY:centerY)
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
            func tailMarks() {
                if coat.pattern != .solid { fill(tail.tip,patch) }
                if coat.pattern == .tabby { fill(tail.stripe,patch) }
            }
            body(tail.silhouette,fur)
            body(tail.cap,coat.pattern == .solid ? fur : patch)
            if !outline { tailMarks() }
            body(joins,fur)
            func sock(_ l:CatLeg, _ alpha:Double = 1) {
                guard !outline && coat.pattern == .tuxedo else { return }
                opacity(alpha*(1-tuck)*(1-smooth(0.22,0.61,l.raised))) {
                    c.addPath(l.silhouette); c.clip()
                    fill(l.sock,white)
                }
            }
            for l in legs {
                body(l.silhouette,dark)
                sock(l)
            }
            body(torso,fur); body(second,fur)
            func markings() {
                // Tuxedo white belongs to the muzzle, socks and tail tuft.
                // A separate chest oval would peek through the shoulder and back.
                guard coat.pattern == .tabby || coat.pattern == .calico else { return }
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
                default: break
                }
                c.restoreGState()
            }
            if !outline { markings() }
            for l in legs {
                if l.near > 0.001 && !outline {
                    opacity(l.near*(1-tuck)) { fill(l.silhouette,fur) }
                    let accent = coat.pattern == .solid ? white : dark
                    let contrast = coat.pattern == .solid ? 0.15 : 0.45
                    opacity(contrast*l.near*(1-tuck)*(1-l.raised)*(1-grab)*side) {
                        fill(l.crease,accent)
                    }
                    sock(l,l.near)
                }
            }
            if !outline {
                // Project the arm over the chest before drawing the face.
                // The inner edge under the paw stays readable on dark fur.
                for l in legs where l.front && l.raised > 0.20 {
                    let lift = smooth(0.20,0.74,l.raised)
                    c.saveGState()
                    c.addPath(torso); c.addPath(second); c.clip()
                    opacity(lift*(coat.pattern == .solid ? 0.75 : 0.55)) {
                        line(l.silhouette,coat.pattern == .solid ? patch : dark,2.3)
                    }
                    opacity(lift) { fill(l.silhouette,fur) }
                    c.restoreGState()
                }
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
            c.rotate(by:-nap*0.13 + talk*0.12 + sway*0.045 + p.bank*0.13 + f*(stride.nod-0.055*run) + 0.078*(p.right-p.left))
            c.scaleBy(x:1-0.085*lookX*lookX, y:1-0.04*nap-0.04*run)
            body(skull.silhouette,fur)
            if !outline {
                if coat.pattern == .tuxedo {
                    opacity(0.26*smooth(-0.26,-0.83,z)*(1-tuck)) { fill(skull.silhouette,dark) }
                }
                c.saveGState(); c.addPath(skull.silhouette); c.clip()
                if coat.pattern == .calico {
                    fill(oval(skull.ears[0].tip.x-1,-13,16,16),orange)
                    fill(oval(skull.ears[1].tip.x+1,-12,18,18),patch)
                }
                if coat.pattern == .tabby {
                    for i in [-1.0,0,1] {
                        let x = lookX*5.5+i*6.4
                        let top = -16.5+run*1.1+abs(i)*1.65+1.8*max(0,i*lookX)
                        fill(shape(point(x-2.6,top),[[x+0.6,1.1-abs(i)*4,x+2.6,top]]),patch)
                    }
                }
                let faceVis = skull.visibility
                if coat.pattern == .tuxedo {
                    opacity(faceVis) {
                        // Roll the white marking under the shorter profile jaw.
                        let cut = skull.taper, bridge = skull.noseX*(0.91+0.09*cut)
                        let base = (11.4+2.8*cut)*lookX, width = 10.6-3.9*cut
                        let hem = 12.15-3*cut, bend = 15-5*cut, bottom = 20-4.4*cut
                        let bib = shape(point(bridge,-2),[
                            [bridge-3,5,skull.noseX-4,7,base-width,hem],
                            [base-bend,hem+2.85,base-6,bottom,base,bottom],
                            [base+6,bottom,base+bend,hem+2.85,base+width,hem],
                            [skull.noseX+4,7,bridge+3,5,bridge,-2]])
                        fill(bib,white)
                    }
                }
                for pinna in skull.ears {
                    opacity(pinna.visibility) { fill(pinna.inside,ear) }
                }
                for eye in skull.eyes where eye.scale > 0.015 {
                    c.saveGState()
                    c.translateBy(x:eye.x,y:eye.y)
                    c.scaleBy(x:eye.scale,y:0.18+0.82*smooth(0,0.43,eye.scale))
                    let size = 5.93+0.52*max(grab,shake,raisedMax)
                    let open = (1-blink)*(1-flop)
                    if open > 0.015 {
                        c.saveGState(); c.scaleBy(x:1,y:open)
                        fill(oval(0,0,size+0.65,size+1.12),ink)
                        fill(oval(0,0,size,size+0.43),eyes)
                        let pupil = p.look.x*0.81 + lookX*0.67
                        fill(oval(pupil,p.look.y*0.65,4.02,4.99),ink)
                        fill(oval(pupil-1.36,-2.38+p.look.y*0.65,1.34,1.34),white)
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
                    let noseX = skull.noseX, noseY = skull.noseY
                    let snout = 1-0.33*skull.profile
                    c.saveGState()
                    c.translateBy(x:noseX,y:noseY); c.scaleBy(x:snout,y:1)
                    fill(shape(point(-2.18,0.15),[
                        [-2.6,-1.36,2.6,-1.36,2.18,0.15],
                        [1.9,0.97,0.57,2.17,0,2.17],
                        [-0.57,2.17,-1.9,0.97,-2.18,0.15]]),nose)
                    c.restoreGState()
                    if talk > 0.01 {
                        fill(oval(noseX,noseY+5.1,4.5*talk,(3.6+sin(t*17))*talk),ink)
                        fill(oval(noseX,noseY+6,3.4*talk,(2+sin(t*17)*0.6)*talk),pink)
                    }
                }
                c.restoreGState()
            }
            c.restoreGState()
            if !outline {
                let away = smooth(-0.26,-0.83,z)
                opacity(away) { fill(torso,fur); markings() }
                // The tuxedo tuft is already behind the head. Painting it a
                // second time on top would put a white dash on the skull.
                let inFront = coat.pattern == .tuxedo ? 0.0 : away
                opacity(max(inFront,smooth(0.67,0.94,tuck))) {
                    fill(tail.root,fur); fill(tail.silhouette,fur)
                    fill(tail.cap,coat.pattern == .solid ? fur : patch)
                    if tuck > 0.001 {
                        c.saveGState(); c.setAlpha(tuck*tuck)
                        fill(tail.root,dark); fill(tail.silhouette,dark)
                        if coat.pattern == .solid { fill(tail.cap,dark) }
                        c.restoreGState()
                    }
                    tailMarks()
                }
            }
            // The wrist follows the real front foot. Roll the pads toward
            // the viewer as the paw passes the shoulder, not at toe-off.
            for (index,l) in legs.enumerated() where l.front && l.raised > 0.08 {
                let sign = index == 2 ? -1.0 : 1.0
                let lift = smooth(0.08,0.78,l.raised), show = smooth(0.40,0.86,l.raised)
                let flex = sin(5.2*t+0.44*sign)
                let angle = sign*(0.55*(1-show)-0.24*show+0.12*flex*show)
                func atWrist() {
                    c.translateBy(x:l.foot.x,y:l.foot.y)
                    c.rotate(by:angle)
                    c.scaleBy(x:sign*lift,y:lift*(0.68+0.32*show))
                }
                let glove = coat.pattern == .tuxedo
                if !outline {
                    c.saveGState()
                    c.addPath(l.silhouette); c.addPath(torso); c.addPath(second)
                    c.addPath(tail.silhouette); c.clip()
                    atWrist()
                    opacity(show*0.85) { line(CatPaw.contour,coat.pattern == .solid ? patch : dark,2.25) }
                    c.restoreGState()
                }
                c.saveGState()
                atWrist()
                body(CatPaw.contour,glove ? white : fur)
                if !outline {
                    opacity(show) {
                        fill(CatPaw.pad,pawPink)
                        for toe in CatPaw.toes {
                            c.saveGState()
                            c.translateBy(x:toe.x,y:toe.y)
                            c.rotate(by:toe.angle)
                            fill(oval(0,0,toe.rx,toe.ry),pawPink)
                            c.restoreGState()
                        }
                    }
                }
                c.restoreGState()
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
