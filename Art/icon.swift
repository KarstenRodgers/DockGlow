import Cocoa
let directory = URL(fileURLWithPath:CommandLine.arguments[1])
func color(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat,_ alpha:CGFloat = 1) -> NSColor {
    NSColor(srgbRed:r/255,green:g/255,blue:b/255,alpha:alpha)
}
func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
}
for n in [16,32,128,256,512] {
    for scale in [1,2] {
        let dim = n*scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:dim,pixelsHigh:dim,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        let t = NSAffineTransform()
        t.scale(by:CGFloat(dim)/1024); t.concat()
        let base = box(92,92,840,840,198)
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width:0,height:-13); shadow.shadowBlurRadius = 26
        shadow.shadowColor = color(3,10,36,0.33)
        NSGraphicsContext.saveGraphicsState(); shadow.set()
        color(10,22,50).setFill();base.fill();NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors:[color(7,14,39),color(23,43,90),color(74,128,200)])!.draw(in:base,angle:65)
        color(255,255,255,0.3).setStroke();base.lineWidth = 4;base.stroke()
        let tray = box(157,291,710,442,102)
        NSGradient(colors:[color(255,255,255,0.07),color(195,235,255,0.29)])!.draw(in:tray,angle:85)
        tray.lineWidth = 5;tray.stroke()
        let colors = [(color(88,177,251),color(186,241,255)),(color(75,101,225),color(169,181,249)),(color(93,217,194),color(199,255,243))]
        for i in 0...2 {
            let x = CGFloat(294+i*218)
            let tile = box(x-86,464,172,178,46)
            NSGradient(starting:colors[i].0,ending:colors[i].1)!.draw(in:tile,angle:75)
            if i == 1 { continue }
            shadow.shadowColor = color(138,224,255,1);shadow.shadowOffset = .zero;shadow.shadowBlurRadius = 39
            NSGraphicsContext.saveGraphicsState();shadow.set()
            NSColor.white.setFill();let dot = box(x-36,336,72,72,36);dot.fill();dot.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(n)x\(n)"+(scale == 2 ? "@2x" : "")+".png"
        try rep.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent(file))
    }
}
