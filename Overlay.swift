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
struct Glide {
    let from:[CGPoint]
    let to:[CGPoint]
    let start:TimeInterval
    let duration:TimeInterval
    func sample(_ time:TimeInterval) -> [CGPoint] {
        let f = min(1,max(0,(time-start)/duration))
        let t = 1-pow(1-f,3)
        return zip(from,to).map { p,q in CGPoint(x:p.x+(q.x-p.x)*t,y:p.y+(q.y-p.y)*t) }
    }
}
final class Lights {
    private var windows:[LightPanel] = []
    private var target:[CGPoint] = []
    private var size:CGFloat = 0
    private var motion:Timer?
    private var rendered:[CGPoint] = []
    private var lastMovement:TimeInterval = -1
    func show(_ points:[CGPoint], size:CGFloat = 4.5, measured:Bool = false) {
        guard target != points || size != self.size else {return}
        motion?.invalidate()
        motion = nil
        let now = ProcessInfo.processInfo.systemUptime
        let same = points.count == rendered.count && size == self.size && !points.isEmpty
        let distance = same ? zip(rendered,points).map { hypot($0.x-$1.x,$0.y-$1.y) }.max() ?? 0 : 0
        // Never tween between unrelated icons, monitors or Spaces. When AX
        // supplies intermediate positions, follow those directly, without lag.
        let follow = measured && (distance <= 9 || now-lastMovement < 0.070)
        if distance > 0 {lastMovement = now}
        self.size = size
        target = points
        guard same, !follow, distance > 1, distance <= 180,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            draw(points)
            return
        }
        let glide = Glide(from:rendered,to:points,start:now,duration:measured ? 0.105 : 0.18)
        let t = Timer(timeInterval:1.0/60,repeats:true) { [weak self] timer in
            guard let self else {timer.invalidate();return}
            let tick = ProcessInfo.processInfo.systemUptime
            if tick >= glide.start + glide.duration {
                timer.invalidate()
                self.motion = nil
                self.draw(glide.to)
            } else {self.draw(glide.sample(tick))}
        }
        motion = t
        RunLoop.main.add(t,forMode:.common)
    }
    private func draw(_ points:[CGPoint]) {
        rendered = points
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
