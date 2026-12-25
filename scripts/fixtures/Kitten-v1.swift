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
        let walk = a == .move, nap = a == .sleep, tumble = a == .scroll
        let flop = a == .dizzy, grab = a == .drag, sit = a == .load
        let bouncing = a == .shake
        let breath = sin(3.2*t), stride = walk ? sin(17*t) : 0
        let bob = walk ? -3 * abs(stride) : breath * 0.9
        let flail = bouncing ? sin(39*t)*4.3 : 0
        let swipe = sin(min(1,t/0.21) * .pi)
        let blink = (a == .idle || walk) && t.truncatingRemainder(dividingBy: 3.53) > 3.39
        let talk = a == .volume && !muted
        let dx = flail + gaze.x * 1.4, dy = (nap ? 17.0 : (grab ? 6 : bob)) + gaze.y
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
        if tumble {
            rotate(-t*12,52,58)
            c.translateBy(x:12,y:4); c.scaleBy(x:0.8,y:0.8)
        }
        if flop {
            rotate(-.pi/2 + sin(12*t)*0.09,51,62)
            c.translateBy(x:3,y:0)
        }
        if nap {
            fill(oval(54,86,44,9),gold)
        }
        // Outline the complete silhouette in two passes so there are no seams at the joints.
        for outline in [true,false] {
            func body(_ p: CGPath, _ color: CGColor) {
                if outline { line(p,white,5.0); fill(p,white) }
                else { fill(p,color) }
            }
            func limb(_ path: CGPath, _ width: Double, _ color: CGColor) {
                line(path,outline ? white : color, width + (outline ? 5 : 0))
            }
            let tailTip = 81 + 6 * sin(t * (walk ? 7 : 2.9))
            let rump = 65.0 + stride * 3
            let tail = shape(point(rump,67+bob),[[94,68+bob,89,34,tailTip,28-5*breath]])
            if !nap && !tumble {
                if sit {
                    limb(shape(point(62,75),[[68,95,93,78,96,85]]),9,dark)
                } else if grab {
                    limb(shape(point(60,65),[[75,63,91,57+flail,101,53+breath*4]]),8,fur)
                } else {
                    limb(tail,9,fur)
                    limb(shape(point(tailTip,28-5*breath),[[tailTip-2,25-5*breath,tailTip-1,21-5*breath]]),6,fur)
                    if !outline && coat.pattern != .solid {
                        line(shape(point(tailTip,28-5*breath),[[tailTip-2,25-5*breath,tailTip-1,21-5*breath]]),patch,6.8)
                        line(shape(point(tailTip,28-5*breath),[[tailTip+1.6,30-5*breath]]),patch,8.9)
                    }
                }
            }
            if nap || tumble {
                let curl = oval(59,66+breath,32,21)
                body(curl,fur)
                if !outline && coat.pattern == .calico {
                    c.saveGState(); c.addPath(curl); c.clip()
                    fill(oval(69,47,19,19),orange); fill(oval(86,66,10,12),patch)
                    c.restoreGState()
                }
                limb(shape(point(84,65),[[96,87,61,88,51,81]]),11,dark)
            } else {
                let rear = sit ? 62 : rump
                let torso = shape(point(31,63+bob),[[36,48+bob,rear+12,43+bob,rear+13,64+bob],
                    [rear+16,84+bob,30,87+bob,31,63+bob]])
                if !sit {
                    limb(shape(point(57,69+bob),[[56,82,57-stride*8,84-max(0,stride)*6]]),11,dark)
                }
                if !grab {
                    limb(shape(point(40,67+bob),[[41,77,43+stride*8,85-max(0,-stride)*6]]),10.5,dark)
                }
                body(torso,fur)
                if !outline {
                    c.saveGState(); c.addPath(torso); c.clip()
                    switch coat.pattern {
                    case .tabby:
                        for x in [54.0,63,72] {
                            fill(shape(point(x-4,48+bob),[[x+1,72+bob,x+3,48+bob]]),patch)
                        }
                    case .calico:
                        fill(oval(58,56+bob,10,13),patch); fill(oval(74,58+bob,10,10),orange)
                    case .tuxedo: fill(oval(36,72,12,13),white)
                    default: break
                    }
                    c.restoreGState()
                }
                if sit {
                    body(oval(61,76,15,12),fur)
                } else {
                    limb(shape(point(rear+4,65+bob),[[rear+5,78,rear+3+8*stride,83-max(0,-stride)*8]]),12,fur)
                }
                if grab {
                    limb(shape(point(37,68),[[25,78,12,81]]),10,dark)
                    limb(shape(point(39,69),[[30,82,23,86]]),10,fur)
                    if !outline {
                        fill(oval(16,89,10,10),gold)
                        for d in [-3.0,2] { line(shape(point(11+d,94),[[12+d,86,20+d,83]]),orange,1.6) }
                        line(shape(point(16,98),[[26,104,33,91,45,98]]),orange,1.8)
                    }
                } else {
                    limb(shape(point(35,68+bob),[[33,78,30-stride*9,85-max(0,stride)*7]]),11.5,fur)
                    if !outline && coat.pattern == .tuxedo {
                        fill(oval(30-stride*9,85-max(0,stride)*7,5.6,5.1),white)
                    }
                }
            }
            // Head pivots around the neck. Ears flex with gait and mouth motion.
            c.saveGState()
            c.translateBy(x:dx,y:dy)
            if nap { rotate(-0.13,33,60) }
            if talk { rotate(0.16,33,60) }
            if bouncing { rotate(flail*0.045,33,60) }
            let twitch = 1.5 * cos(5*t) + (bouncing ? flail : 0.0)
            let head = shape(point(12,48),[
                [11,40,11,30,14,27], [16,25,25,33,29,37],
                [33,36,37,36,41,37], [46,30,52,24+twitch,54,26+twitch],
                [57,28+twitch,57,42,56,47], [66,62,52,72,34,72],
                [14,72,5,61,12,48]])
            body(head,fur)
            if !outline {
                c.saveGState(); c.addPath(head); c.clip()
                if coat.pattern == .calico {
                    fill(oval(16,37,17,18),orange); fill(oval(50,36,16,22),patch)
                }
                if coat.pattern == .tabby {
                    for i in [-1.0,0,1] {
                        let x = 34+i*7
                        fill(shape(point(x-3,34),[[x+1,55-abs(i)*6,x+3,34]]),patch)
                    }
                }
                if coat.pattern == .tuxedo {
                    fill(shape(point(34,47),[[28,63,12,65],[34,85],[57,65],[40,62,34,47]]),white)
                }
                fill(shape(point(16,33),[[17,44],[24,39]]),ear)
                fill(shape(point(51,32+twitch),[[44,39],[52,43]]),ear)
                c.restoreGState()
                for side in [-1.0,1.0] {
                    let x = 33 + side*11.2
                    if nap || blink || (talk && sin(17*t)>0.15) {
                        let lid = shape(point(x-5,54),[[x,nap ? 59 : 49,x+5,54]])
                        line(lid,(coat.pattern == .solid || coat.pattern == .tuxedo) ? eyes : ink,2.8)
                    } else if flop {
                        line(shape(point(x-3,51),[[x+3,57]]),gold,2.6)
                        line(shape(point(x+3,51),[[x-3,57]]),gold,2.6)
                    } else {
                        let size = grab || a == .shake || a == .middle ? 6.9 : 6.1
                        fill(oval(x,54,size+0.75,size+1.65),ink)
                        fill(oval(x,54,size,size+0.9),eyes)
                        fill(oval(x + gaze.x*1.4-0.55,54+gaze.y,3.7,5),ink)
                        fill(oval(x-1.3+gaze.x,51.4+gaze.y,1.25,1.25),white)
                    }
                }
                fill(shape(point(31,60.3),[[33,59,35,60.3],[33,62.7]]),nose)
                if talk {
                    fill(oval(33,65,4.5,3.7+sin(t*17)),ink)
                    fill(oval(33,66,3.4,2+sin(t*17)*0.6),pink)
                }
            }
            c.restoreGState()
            for side in [-1,1] {
                let raised = a == .middle || (side == -1 && a == .left) || (side == 1 && a == .right)
                guard raised else { continue }
                let x = side == -1 ? 10.0 : 65.0
                let y = 49 - 12 * swipe
                let origin = side == -1 ? 25.0 : 49.0
                limb(shape(point(origin,70),[[x-Double(side)*0.5,70,x,y]]),11,fur)
                body(oval(x,y,7.0,7.5),fur)
                if !outline {
                    fill(oval(x,y+1.3,3,2.5),pink)
                    for j in [-1.0,0,1] { fill(oval(x+j*3,y-3+abs(j),1.0,1.3),pink) }
                }
            }
        }
        c.restoreGState()
        if talk || (muted && a == .volume) {
            let f = 1+0.05*sin(13*t)
            c.saveGState(); c.translateBy(x:47,y:14); c.scaleBy(x:f,y:f)
            fill(oval(0,0,27,11),white); line(oval(0,0,27,11),ink,2.1)
            fill(shape(point(-10,9),[[-13,15],[-2,10]]),ink)
            text(muted ? "..." : "MEOW!",0,4,11.4,ink); c.restoreGState()
        }
        if nap {
            for i in 0...2 {
                let v = (t*0.45 + Double(i)/3).truncatingRemainder(dividingBy:1)
                text("z",52+17*v,46-29*v,11+6*v,NSColor(hex:"8C8499").cgColor)
            }
        }
        if sit {
            for i in 0...2 {
                fill(oval(28+Double(i)*10,15-3*sin(t*7-Double(i)*1.7),3.3,3.3),gold)
            }
        }
        if flop || bouncing {
            for sign in [-1.0,1.0] {
                let x = 52+sign*(25+3*breath)
                let y = (flop ? 20.0 : 15.0) + sign*4*sin(10*t)
                fill(shape(point(x-6,y),[[x-1,y-1],[x,y-8],[x+2,y-1],[x+7,y],[x+2,y+2],[x,y+7],[x-2,y+2]]),gold)
            }
        }
        // The bright pinpoint remains fixed through rolls, jumps and sleep.
        if marker {
            let target = shape(point(14,27),[[23,32],[19.5,34],[17,38],[14,27]])
            line(target,white,5); line(target,ink,2.4); fill(target,gold)
        }
    }

}
