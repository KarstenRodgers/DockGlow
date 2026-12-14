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
        let now = ProcessInfo.processInfo.systemUptime
        let enabled = values["minimize-to-application"] as? Bool != true &&
            !UserDefaults.standard.bool(forKey:"ignoreThumbnails")
        let rebuild = now >= Thumbnails.refreshAt
        if rebuild {
            Thumbnails.refreshAt = now+7
            var ids:[String] = []
            var owners = Set<Int>()
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isTerminated {
                if !app.isHidden {owners.insert(Int(app.processIdentifier))}
                if let id = app.bundleIdentifier, !ids.contains(id) {ids.append(id)}
            }
            Thumbnails.owners = owners
            Thumbnails.running = ids
        }
        var count = 0
        if enabled {
            if rebuild {count = Thumbnails.count(for:Thumbnails.owners,primary:NSScreen.screens.first?.frame ?? screen.frame)}
            else {count = Thumbnails.effectiveCount()}
        } else {
            Thumbnails.normal.removeAll()
            Thumbnails.anticipated.removeAll()
            Thumbnails.minimized.removeAll()
        }
        Thumbnails.lastCount = count
        return estimate(screen,Thumbnails.running,thumbnails:count)
    }
    func estimate(_ screen:NSScreen, _ ids:[String], thumbnails:Int = 0) -> Layout? {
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
        let count = first.count + recent.count + others.count + 1 + max(0,thumbnails)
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
// Measure running icons independently. A Handoff tile, suggested app, or
// minimized window can move every icon without changing the app list.
struct DockIcon {
    let frame:CGRect
    let subrole:String
    let running:Bool
    let isHandoff:Bool
    func center(on f:CGRect, edge:Edge) -> CGFloat? {
        let r = frame
        guard subrole == "AXApplicationDockItem", running, !isHandoff,
              r.width > 1, r.height > 1, f.contains(CGPoint(x:r.midX,y:r.midY)) else {return nil}
        switch edge {
        case .bottom: guard abs(r.minY-f.minY)<36 else {return nil}
        case .left: guard abs(r.minX-f.minX)<36 else {return nil}
        case .right: guard abs(r.maxX-f.maxX)<36 else {return nil}
        }
        return floor(edge == .bottom ? r.midX-f.minX : f.maxY-r.midY)
    }
}

final class DockTracker {
    private var anchor:AXUIElement?
    private var previous = CGPoint.zero
    private var moving:[AXUIElement] = []

    func reset() {
        anchor = nil
        moving.removeAll()
    }

    // Probe one cached element instead of repeatedly enumerating the Dock.
    func shifted() -> Bool {
        guard let anchor else {return false}
        guard let v = read(anchor,"AXPosition"),CFGetTypeID(v) == AXValueGetTypeID() else {
            reset()
            return true
        }
        var point = CGPoint.zero
        guard AXValueGetValue(v as! AXValue,.cgPoint,&point) else {return true}
        return point != previous
    }

    // During a transition, use only the running icons and their live frames.
    func sample(_ prefs:DockPrefs,full:Bool) -> Layout? {
        guard let main = NSScreen.screens.first else {return nil}
        let items:[AXUIElement]
        let rebuild = full || moving.isEmpty
        if rebuild {
            reset()
            guard let list = dockItems() else {return nil}
            items = list
        } else {items = moving}
        var icons:[DockIcon] = []
        let keys = (rebuild ? ["AXPosition","AXSize","AXSubrole","AXIsApplicationRunning","AXIdentifier"] : ["AXPosition","AXSize"]) as CFArray
        for item in items {
            var raw:CFArray?
            guard AXUIElementCopyMultipleAttributeValues(item,keys,[],&raw) == .success,
                  let a = raw as? [AnyObject], a.count >= 2,
                  var r = rect(a[0],a[1]),r.width > 1,r.height > 1 else {continue}
            if rebuild {
                guard a.count == 5, a[2] as? String == "AXApplicationDockItem",
                      a[3] as? Bool == true,
                      !(a[4] as? String ?? "").lowercased().contains("handoff") else {continue}
                moving.append(item)
            }
            if item === moving.first {anchor = item; previous = r.origin}
            r.origin.y = main.frame.maxY-r.maxY
            icons.append(DockIcon(frame:r,subrole:"AXApplicationDockItem",running:true,isHandoff:false))
        }
        let edge = prefs.edge
        return NSScreen.screens.compactMap { screen -> Layout? in
            let points = Set(icons.compactMap { $0.center(on:screen.frame,edge:edge) }).sorted()
            return points.isEmpty ? nil : Layout(screen:screen,edge:edge,positions:points,label:L("Accessibility positioning"))
        }.max { $0.positions.count < $1.positions.count }
    }
}

private func dockItems() -> [AXUIElement]? {
    guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.dock").first?.processIdentifier else {return nil}
    let dock = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(dock,0.15)
    guard let children = read(dock,"AXChildren") as? [AXUIElement],
          let list = children.first(where:{read($0,"AXRole") as? String == "AXList"}) ?? children.first,
          let items = read(list,"AXChildren") as? [AXUIElement] else {return nil}
    return items
}
