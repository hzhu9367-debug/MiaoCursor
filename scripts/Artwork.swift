import AppKit
@main
enum Artwork {
    static func png(_ w:Int, _ h:Int, _ path:String, draw:(CGContext)->Void) throws {
        let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,
                    space:CGColorSpace(name:CGColorSpace.sRGB)!, bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x:0,y:CGFloat(h))
        c.scaleBy(x:1,y:-1)
        draw(c)
        let data = NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
        try data.write(to:URL(fileURLWithPath:path))
    }
    static func main() throws {
        let cats = Coat.load(URL(fileURLWithPath:"Resources/Cats"))
        precondition(cats.count >= 3)
        try png(1024,1024,".build/Icon.png") { c in
            c.addPath(CGPath(roundedRect:CGRect(x:82,y:82,width:860,height:860),cornerWidth:200,cornerHeight:200,transform:nil))
            c.clip()
            c.drawLinearGradient(CGGradient(colorsSpace:nil,colors:[NSColor(hex:"FFE7A6").cgColor,NSColor(hex:"F4B51C").cgColor] as CFArray,locations:nil)!,
                                 start:CGPoint(x:0,y:82),end:CGPoint(x:0,y:942),options:[])
            c.translateBy(x:26,y:0); c.scaleBy(x:9.6,y:9.6)
            Kitten(cats[0]).draw(c,action:.move,time:0.078,marker:true)
        }
        try png(1344,6*158,".build/Sheet.png") { c in
            for (i,cat) in cats.prefix(3).enumerated() {
                let brush = Kitten(cat)
                for (k,act) in CatAction.allCases.enumerated() {
                    let col = k%6, row = i*2 + k/6
                    c.saveGState()
                    c.translateBy(x:Double(col)*224,y:Double(row)*158)
                    c.setFillColor(NSColor(hex:i == 2 ? "30303B" : "ECEAE7").cgColor)
                    c.fill(CGRect(x:0,y:0,width:224,height:158))
                    c.saveGState()
                    c.scaleBy(x:1.4,y:1.4)
                    brush.draw(c,action:act,time:0.095)
                    c.restoreGState()
                    c.translateBy(x:162,y:52); c.scaleBy(x:0.52,y:0.52)
                    brush.draw(c,action:act,time:0.09,marker:true)
                    c.restoreGState()
                }
            }
        }
    }
}
