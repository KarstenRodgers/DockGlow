import AppKit

// Treat each snapshot as a reconciliation, even when the visible ID list
// did not change. Missing windows can be mid-animation. New offscreen
// windows can be launching, or already minimized when we first see them.
struct ThumbnailHistory {
    private var initial = true
    private var known = Set<Int>()
    private var pending:[Int:TimeInterval] = [:]
    private var missing:[Int:TimeInterval] = [:]
    private(set) var minimized = Set<Int>()
    private(set) var reviewAt = TimeInterval.infinity

    mutating func update(present:Set<Int>, visible:Set<Int>, now:TimeInterval, previouslyVisible:Set<Int> = []) {
        // A window can become visible before it has usable bounds.
        known.formUnion(present.intersection(previouslyVisible))
        reviewAt = now + 0.8
        pending = pending.filter { present.contains($0.key) && !visible.contains($0.key) }
        // Positive visibility supersedes a stale offscreen or missing frame.
        minimized.subtract(visible)
        for id in known.subtracting(present) {
            let since = missing[id] ?? now
            missing[id] = since
            if now >= since + 0.20 { minimized.remove(id) }
            else if minimized.contains(id) { reviewAt = min(reviewAt,since+0.20) }
            if now >= since + 3 {
                known.remove(id)
                missing.removeValue(forKey:id)
            }
        }
        for id in present {
            missing.removeValue(forKey:id)
            if !initial && !visible.contains(id) && !known.contains(id) {
                let since = pending[id] ?? now
                pending[id] = since
                if now < since + 0.8 {
                    reviewAt = min(reviewAt,since+0.8)
                    continue
                }
            }
            pending.removeValue(forKey:id)
            known.insert(id)
            if !visible.contains(id) { minimized.insert(id) }
        }
        initial = false
    }
}

// Core Graphics doesn't label windows as minimized. In permission-free mode,
// estimate the number of thumbnail tiles from normal offscreen windows.
// Never request window titles or pixels. Accessibility mode bypasses this code.
enum Thumbnails {
    // Keep only IDs and bounds in memory. Track changes with WindowServer's
    // lightweight ID list, not a process enumeration on every mouse click.
    static var history = ThumbnailHistory()
    static var previousVisible = Set<Int>()
    static var lastUpdate:TimeInterval = -1
    static var normal:[(id:Int,frame:CGRect)] = []
    static var minimized:Set<Int> {history.minimized}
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
    static func checkVisibility(force:Bool = false) -> Bool {
        guard !owners.isEmpty, let main = NSScreen.screens.first else {return false}
        let now = ProcessInfo.processInfo.systemUptime
        if force || now >= history.reviewAt || (now-lastUpdate >= 0.045 && visibleIDs() != previousVisible) {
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
        owners.removeAll()
        history = ThumbnailHistory()
        previousVisible.removeAll()
        anticipated.removeAll()
        refreshAt = 0
        lastCount = 0
    }

    static func count(for owners: Set<Int>, primary: CGRect) -> Int {
        let visible = visibleIDs()
        guard let windows = CGWindowListCopyWindowInfo([.optionAll,.excludeDesktopElements],0) as? [Dict]
        else {return effectiveCount()}
        lastUpdate = ProcessInfo.processInfo.systemUptime
        var existing = Set<Int>()
        normal.removeAll(keepingCapacity:true)
        var onscreen = visible
        for w in windows {
            guard let pid = w["kCGWindowOwnerPID"] as? Int, owners.contains(pid),
                  let id = w["kCGWindowNumber"] as? Int,
                  w["kCGWindowLayer"] as? Int == 0,
                  (w["kCGWindowAlpha"] as? NSNumber)?.doubleValue ?? 0 > 0.01,
                  let bounds = w["kCGWindowBounds"] as? Dict,
                  let r = CGRect(dictionaryRepresentation:bounds as CFDictionary),
                  candidate(r,primary:primary) else {continue}
            existing.insert(id)
            if w["kCGWindowIsOnscreen"] as? Bool == true { onscreen.insert(id) }
            if onscreen.contains(id) {normal.append((id,r))}
        }
        let previous = minimized
        history.update(present:existing,visible:onscreen,now:lastUpdate,previouslyVisible:previousVisible)
        previousVisible = visible
        for id in previous.union(minimized) {anticipated.removeValue(forKey:id)}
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
