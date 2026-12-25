import AppKit
@main
struct OverlayTests {
    static func main() throws {
        var checked = 0
        for frame in [CGRect(x:0,y:0,width:1440,height:900),
                      CGRect(x:-1920,y:28,width:1920,height:1080),
                      CGRect(x:15,y:-900,width:1360,height:900)] {
            for s in [36.0,58.0,96.0] {
                for x in [frame.minX,frame.midX,frame.maxX-1] {
                    for y in [frame.minY,frame.midY,frame.maxY-1] {
                        let m = CGPoint(x:x,y:y)
                        let layout = CursorPlacement(mouse:m,frame:frame,side:s,companion:false)
                        let px = layout.origin.x + layout.anchor.x * layout.scale
                        let py = layout.origin.y + (112-layout.anchor.y) * layout.scale
                        precondition(abs(x-px) < 1e-6 && abs(y-py) < 1e-6)
                        checked += 1
                    }
                }
            }
        }
        // Check every point across the right and bottom thresholds, plus the
        // seam of two adjacent displays. A 1 pt move must never flip the cat.
        let displays = [CGRect(x:0,y:0,width:1440,height:900),CGRect(x:1440,y:0,width:1920,height:1080)]
        for s in [36.0,58.0,96.0] {
            for start in [CGPoint(x:1250,y:100),CGPoint(x:3160,y:500),CGPoint(x:400,y:200)] {
                var last:CGPoint?
                for i in 0...200 {
                    let m = start.x == 400 ? CGPoint(x:start.x,y:start.y-Double(i)) :
                        CGPoint(x:start.x+Double(i),y:start.y)
                    let bounds = CursorPlacement.bounds(m,screens:displays)
                    let placement = CursorPlacement(mouse:m,frame:bounds,side:s,companion:false)
                    if let prev = last {
                        precondition(hypot(placement.origin.x-prev.x,placement.origin.y-prev.y) <= 1.001)
                    }
                    last = placement.origin
                }
            }
        }
        let coats = Coat.load(URL(fileURLWithPath:"Resources/Cats"))
        precondition(coats.count == 3 && Set(coats.map(\.id)).count == 3)
        let example = try JSONDecoder().decode(Coat.self,from:Data(contentsOf:URL(fileURLWithPath:"Resources/Example.txt")))
        precondition(example.pattern == .tuxedo)
        tuxedoTurn(example)
        projectedPaws()
        raisedPaws()
        legShapes()
        print("Hotspot checks", checked, "built-in coats", coats.count, "extra coat", example.id)
    }

    // Exercise the actual two drawing passes. A chest mark used to show
    // through the back, and the white tuft was painted over the skull.
    static func tuxedoTurn(_ coat: Coat) {
        let size = 224
        let c = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:4*size,
                          space:CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x:0,y:CGFloat(size))
        c.scaleBy(x:2,y:-2)
        let rgba = c.data!.assumingMemoryBound(to:UInt8.self)
        let cat = Kitten(coat)
        func render(_ pose:CatPose) {
            c.clear(CGRect(x:0,y:0,width:112,height:112))
            cat.draw(c,pose:pose)
        }
        func clearCoat(_ xs:ClosedRange<Int>, _ ys:ClosedRange<Int>) -> Bool {
            for y in ys { for x in xs {
                let index = 4*(y*size+x)
                if rgba[index+3] > 240 && rgba[index] > 145 && rgba[index+1] > 145 && rgba[index+2] > 145 { return false }
            }}
            return true
        }
        render(CatPose())
        precondition(clearCoat(99...111,130...139), "Stray white triangle at the shoulder")
        for sign in [-1.0,1.0] {
            for degree in 125...180 {
                let yaw = sign*Double(degree)*Double.pi/180
                for step in 0..<12 {
                    var p = CatPose()
                    p.face = yaw; p.body = yaw; p.tail = yaw; p.tipYaw = yaw
                    p.step = 1; p.sprint = step < 6 ? 0 : 1
                    p.stream = 0.18+0.82*p.sprint
                    p.gait = Double(step)*Double.pi/3
                    p.tailPhase = Double(step)*0.6
                    render(p)
                    precondition(clearCoat(96...120,113...134), "White chest visible through back")
                    if degree >= 172 {
                        precondition(clearCoat(89...127,66...105), "Tail tip visible through skull")
                    }
                }
            }
        }
        print("Passed tuxedo shoulder and 1344 rear-view frame checks.")
    }

    static func raisedPaws() {
        precondition(CatPaw.toes.count == 4)
        for toe in CatPaw.toes {
            for i in 0..<32 {
                let a = Double(i)*Double.pi/16
                let x = toe.rx*cos(a), y = toe.ry*sin(a)
                let pt = CGPoint(x:toe.x+x*cos(toe.angle)-y*sin(toe.angle),
                                 y:toe.y+x*sin(toe.angle)+y*cos(toe.angle))
                precondition(CatPaw.contour.contains(pt) && !CatPaw.pad.contains(pt))
            }
        }
        for sign in [-1.0,1.0] {
            let rest = CGPoint(x:54+sign*8.5,y:88)
            let head = CGPoint(x:54,y:53)
            for both in [false,true] {
                for phase in 0..<24 {
                    var previous = rest
                    for frame in 0...100 {
                        let h = Double(frame)/100
                        let tip = CatPaw.target(from:rest,head:head,side:sign,height:h,
                                                both:both ? h : 0,time:Double(phase)/12)
                        precondition(hypot(tip.x-previous.x,tip.y-previous.y) < 1)
                        if frame == 100 {
                            precondition(abs(tip.x-head.x) > 26 && abs(tip.x-head.x) < 30)
                            precondition((2...8).contains(tip.y-head.y))
                        }
                        previous = tip
                    }
                }
            }
        }
        print("Passed raised paw contours, toe clearance and wrist arc checks.")
    }

    static func legShapes() {
        // Keep the flared toe and tapered wrist at typical cursor sizes.
        // A uniform round-capped stroke would fail both comparisons.
        let stride = Stride(CatPose())
        for fore in [true,false] {
            let leg = CatLeg(root:CGPoint(x:0,y:0),foot:CGPoint(x:0,y:22),
                             front:fore,side:1,facing:1,depth:8,
                             paw:stride.paw(fore:fore,side:1),raised:0,tuck:0,grip:0)
            func width(_ y: Double) -> Double {
                let inside = (-140...140).filter {
                    leg.silhouette.contains(CGPoint(x:Double($0)/10,y:y))
                }
                return Double(inside.count)/10
            }
            let wrist = width(fore ? 13.64 : 14.3)
            precondition(width(3) > wrist+5 && width(22) > wrist+1)
        }
    }

    // Looking straight at a galloping cat, the wrist folds over the paw.
    // A path stroke alone can lose its round end right at the reversal.
    static func projectedPaws() {
        let size = 224
        let c = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:4*size,
                          space:CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        let pixels = c.data!.assumingMemoryBound(to:UInt8.self)
        let cat = Kitten(.ink)
        c.translateBy(x:0,y:CGFloat(size))
        c.scaleBy(x:2,y:-2)
        var p = CatPose()
        p.body = 0
        p.face = 0
        p.tail = 0
        p.step = 1
        p.sprint = 1
        for i in 0..<164 {
            p.gait = -0.227 + Double(i-21)*18.8/480
            c.clear(CGRect(x:0,y:0,width:112,height:112))
            cat.draw(c,pose:p)
            for side in [-1.0,1.0] {
                let pad = Stride(p).paw(fore:true,side:side)
                let x = Int(2*(54+8.5*side))
                let y = Int(2*(86-pad.lift+0.35*pad.forward+4))
                precondition(pixels[4*(y*size+x)+3] > 230, "Front paw lost its round end")
            }
        }
    }
}
