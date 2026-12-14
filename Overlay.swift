import Cocoa

final class LightView:NSView {
    var diameter = 4.5 { didSet {needsDisplay = true} }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.clear.setFill()
        bounds.fill(using:.copy)
        let r = NSRect(x:bounds.midX-diameter/2,y:bounds.midY-diameter/2,width:diameter,height:diameter)
        NSColor.white.setFill()
        NSBezierPath(roundedRect:r,xRadius:diameter*0.40,yRadius:diameter*0.40).fill()
    }
}
final class LightPanel:NSPanel {
    let dot = LightView(frame:NSRect(x:0,y:0,width:12,height:12))
    init() {
        super.init(contentRect:dot.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        level = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.dockWindow))+1)
        collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenAuxiliary]
        animationBehavior = .none
        isReleasedWhenClosed = false
        contentView = dot
        dot.setAccessibilityElement(false)
    }
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
}
final class Lights {
    private var windows:[LightPanel] = []
    func show(_ points:[CGPoint], size:CGFloat = 4.5) {
        while windows.count < points.count {windows.append(LightPanel())}
        for (i,panel) in windows.enumerated() {
            if i >= points.count {
                if panel.isVisible {panel.orderOut(nil)}
                continue
            }
            let p = points[i]
            let origin = NSPoint(x:p.x-6,y:p.y-6)
            if panel.frame.origin != origin {panel.setFrameOrigin(origin)}
            if panel.dot.diameter != size {panel.dot.diameter = size}
            if !panel.isVisible {panel.orderFrontRegardless()}
        }
    }
}
