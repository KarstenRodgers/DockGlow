import Cocoa
import ApplicationServices

enum Edge: String {
    case bottom, left, right
    func inset(_ screen:NSScreen) -> CGFloat {
        let v = screen.visibleFrame, f = screen.frame
        switch self {
        case .bottom:return v.minY-f.minY
        case .left:return v.minX-f.minX
        case .right:return f.maxX-v.maxX
        }
    }
    func point(_ axis: CGFloat, _ distance:CGFloat, _ screen:CGRect) -> CGPoint {
        switch self {
        case .bottom: return CGPoint(x:screen.minX+axis,y:screen.minY+distance)
        case .left: return CGPoint(x:screen.minX+distance,y:screen.maxY-axis)
        case .right: return CGPoint(x:screen.maxX-distance,y:screen.maxY-axis)
        }
    }
}
struct Layout {
    let screen:NSScreen
    let edge:Edge
    var positions:[CGFloat]
    let label:String
    func points(distance:CGFloat,offset:CGFloat) -> [CGPoint] {
        positions.map {edge.point($0+offset,distance,screen.frame)}
    }
}
struct DockPrefs {
    var values:Dict = UserDefaults.standard.persistentDomain(forName:"com.apple.dock") ?? [:]
    var edge:Edge {Edge(rawValue:values["orientation"] as? String ?? "") ?? .bottom}
    var hiding:Bool {values["autohide"] as? Bool ?? false}
    var magnify:Bool {values["magnification"] as? Bool ?? false}
    func tiles(_ key:String) -> [Dict] {values[key] as? [Dict] ?? []}
    func estimate() -> Layout? {
        guard !hiding, let screen = NSScreen.screens.first(where:{edge.inset($0)>25}) else {return nil}
        if magnify && !screen.visibleFrame.contains(NSEvent.mouseLocation) {return nil}
        var ids:[String] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isTerminated {
            if let id = app.bundleIdentifier, !ids.contains(id) { ids.append(id) }
        }
        return estimate(screen,ids)
    }
    func estimate(_ screen:NSScreen, _ ids:[String]) -> Layout? {
        let f = screen.frame
        let apps = tiles("persistent-apps"), others = tiles("persistent-others")
        func identifier(_ tile:Dict) -> String {
            let data = tile["tile-data"] as? Dict
            if let id = data?["bundle-identifier"] as? String {return id}
            if let path = (data?["file-data"] as? Dict)?["_CFURLString"] as? String,
               let url = URL(string:path), url.isFileURL, url.pathExtension == "app",
               let id = Bundle(url:url)?.bundleIdentifier {return id}
            return ""
        }
        let pinned = ["com.apple.finder"] + apps.map(identifier)
        var recent = (values["show-recents"] as? Bool == false) ? [] : tiles("recent-apps").map(identifier)
        recent.removeAll {pinned.contains($0) && !$0.isEmpty}
        let extra = ids.filter {!pinned.contains($0) && !recent.contains($0)}
        let first = pinned + extra
        let count = first.count + recent.count + others.count + 1
        let size = (values["tilesize"] as? NSNumber)?.doubleValue ?? max(16,edge.inset(screen)-26)
        let pitch = size + 4
        let gap = (size*0.48).rounded()
        let length = edge == .bottom ? f.width : f.height
        let span = CGFloat(count-1)*pitch + gap*(recent.isEmpty ? 1 : 2)
        guard span+pitch <= length, count > 1 else {return nil}
        // On this Retina Dock the native centers are snapped down to whole points.
        let start = floor((length-span)/2)
        var points:[CGFloat] = []
        for (i,id) in (first + recent).enumerated() where ids.contains(id) {
            points.append(start + CGFloat(i)*pitch + (i >= first.count ? gap : 0))
        }
        return Layout(screen:screen,edge:edge,positions:points,label:L("Estimated positions"))
    }
}

// Opt-in. Read only the Dock process, and only icon geometry and running status.
private func read(_ obj:AXUIElement, _ key:String) -> CFTypeRef? {
    var ref:CFTypeRef?
    return AXUIElementCopyAttributeValue(obj,key as CFString,&ref) == .success ? ref : nil
}
private func rect(_ x:AnyObject, _ y:AnyObject) -> CGRect? {
    guard CFGetTypeID(x) == AXValueGetTypeID(), CFGetTypeID(y) == AXValueGetTypeID() else {return nil}
    var p = CGPoint.zero, size = CGSize.zero
    guard AXValueGetValue(x as! AXValue,.cgPoint,&p),AXValueGetValue(y as! AXValue,.cgSize,&size) else {return nil}
    return CGRect(origin:p,size:size)
}
func exactLayout(_ prefs:DockPrefs) -> Layout? {
    guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first?.processIdentifier,
          let main = NSScreen.screens.first else {return nil}
    let dock = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(dock,0.15)
    guard let list = (read(dock,"AXChildren") as? [AXUIElement])?.first,
          let icons = read(list,"AXChildren") as? [AXUIElement] else {return nil}
    var frames:[CGRect] = []
    let keys = ["AXSubrole","AXIsApplicationRunning","AXPosition","AXSize"] as CFArray
    for icon in icons {
        var raw:CFArray?
        guard AXUIElementCopyMultipleAttributeValues(icon,keys,[],&raw) == .success,
              let a = raw as? [AnyObject], a.count == 4,
              a[0] as? String == "AXApplicationDockItem", a[1] as? Bool == true,
              var r = rect(a[2],a[3]), r.width > 1 && r.height > 1 else {continue}
        r.origin.y = main.frame.maxY-r.maxY
        frames.append(r)
    }
    let edge = prefs.edge
    guard let anchor = frames.first, let s = NSScreen.screens.first(where:{$0.frame.contains(CGPoint(x:anchor.midX,y:anchor.midY))}) else {return nil}
    let f = s.frame
    let points = frames.compactMap { r -> CGFloat? in
        guard f.contains(CGPoint(x:r.midX,y:r.midY)) else {return nil}
        switch edge {
        case .bottom: guard abs(r.minY-f.minY)<36 else {return nil}
        case .left: guard abs(r.minX-f.minX)<36 else {return nil}
        case .right: guard abs(r.maxX-f.maxX)<36 else {return nil}
        }
        return floor(edge == .bottom ? r.midX-f.minX : f.maxY-r.midY)
    }
    return points.isEmpty ? nil : Layout(screen:s,edge:edge,positions:points,label:L("Accessibility positioning"))
}
