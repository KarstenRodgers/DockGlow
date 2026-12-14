import AppKit

// Core Graphics doesn't label windows as minimized. In permission-free mode,
// estimate the number of thumbnail tiles from normal offscreen windows.
// Never request window titles or pixels. Accessibility mode bypasses this code.
enum Thumbnails {
    // Keep only IDs and bounds in memory. Track changes with WindowServer's
    // lightweight ID list, not a process enumeration on every mouse click.
    static var observed = Set<Int>()
    static var firstSnapshot = true
    static var previousVisible = Set<Int>()
    static var lastUpdate:TimeInterval = -1
    static var normal:[(id:Int,frame:CGRect)] = []
    static var minimized = Set<Int>()
    static var anticipated:[Int:TimeInterval] = [:]
    static var running:[String] = []
    static var owners = Set<Int>()
    static var refreshAt:TimeInterval = 0
    static var lastCount = 0
    static func visibleIDs() -> Set<Int> {
        Set((NSWindow.windowNumbers(options:[.allApplications,.allSpaces]) ?? []).map(\.intValue))
    }
    static func effectiveCount() -> Int {
        let now = ProcessInfo.processInfo.systemUptime
        anticipated = anticipated.filter { $0.value > now && !minimized.contains($0.key) }
        return minimized.union(anticipated.keys).count
    }
    static func eligible(_ id:Int,visible:Bool,first:Bool,known:Set<Int>) -> Bool {
        first || visible || known.contains(id)
    }
    static func checkVisibility() -> Bool {
        guard !owners.isEmpty, let main = NSScreen.screens.first else {return false}
        let visible = visibleIDs()
        guard !visible.isEmpty else {return false}
        let now = ProcessInfo.processInfo.systemUptime
        if visible != previousVisible && now-lastUpdate >= 0.045 {
            // Confirm the window still exists. Closed windows do not make tiles.
            _ = count(for:owners,primary:main.frame)
        }
        return effectiveCount() != lastCount
    }
    static func clickedMinimize(at cursor:CGPoint) -> Bool {
        guard let main = NSScreen.screens.first else {return false}
        let p = CGPoint(x:cursor.x,y:main.frame.height-cursor.y)
        // Require a hit on the frontmost normal window, away from the Dock.
        guard let w = normal.first(where:{ !minimized.contains($0.id) }), w.frame.contains(p),
              main.visibleFrame.contains(cursor) else {return false}
        let x = p.x-w.frame.minX, y = p.y-w.frame.minY
        guard (27...48).contains(x), (7...36).contains(y) else {return false}
        // Predict the yellow traffic light only until the window server
        // confirms or refutes it. Never add the same thumbnail twice.
        anticipated[w.id] = ProcessInfo.processInfo.systemUptime + 0.72
        return true
    }
    static func reset() {
        normal.removeAll()
        minimized.removeAll()
        anticipated.removeAll()
        refreshAt = 0
        lastCount = 0
    }

    static func count(for owners: Set<Int>, primary: CGRect) -> Int {
        guard !owners.isEmpty,
              let windows = CGWindowListCopyWindowInfo([.optionAll,.excludeDesktopElements],0) as? [Dict]
        else {return 0}
        let visible = visibleIDs()
        previousVisible = visible
        lastUpdate = ProcessInfo.processInfo.systemUptime
        var existing = Set<Int>()
        normal.removeAll(keepingCapacity:true)
        var ids = Set<Int>()
        for w in windows {
            guard let pid = w["kCGWindowOwnerPID"] as? Int, owners.contains(pid),
                  let id = w["kCGWindowNumber"] as? Int,
                  w["kCGWindowLayer"] as? Int == 0,
                  (w["kCGWindowAlpha"] as? NSNumber)?.doubleValue ?? 0 > 0.01,
                  let bounds = w["kCGWindowBounds"] as? Dict,
                  let r = CGRect(dictionaryRepresentation:bounds as CFDictionary),
                  candidate(r,primary:primary) else {continue}
            let on = visible.contains(id) || w["kCGWindowIsOnscreen"] as? Bool == true
            guard eligible(id,visible:on,first:firstSnapshot,known:observed) else {continue}
            existing.insert(id)
            normal.append((id,r))
            if !visible.contains(id) && w["kCGWindowIsOnscreen"] as? Bool != true {ids.insert(id)}
        }
        observed = existing
        firstSnapshot = false
        minimized = ids
        return effectiveCount()
    }

    static func candidate(_ frame:CGRect, primary:CGRect) -> Bool {
        guard frame.width >= 160, frame.height >= 95 else {return false}
        if frame.origin == .zero && frame.width == 960 && frame.height == 720 {return false}
        // AppKit helper windows often sit at the lower-left corner, even on
        // launch. They have no Dock tile. Also exclude off-desktop parking.
        if frame.minX == 0 && frame.maxY == primary.height &&
            frame.width == frame.height && [256,400,500,512].contains(frame.width) {return false}
        return NSScreen.screens.contains { screen in
            let desktop = CGRect(x:screen.frame.minX,y:primary.height-screen.frame.maxY,
                                 width:screen.frame.width,height:screen.frame.height)
            let overlap = frame.intersection(desktop)
            return overlap.width >= 50 && overlap.height >= 30
        }
    }
}
