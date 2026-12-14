import Cocoa
import ApplicationServices
import ServiceManagement

final class Controller:NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let lights = Lights()
    private var item:NSStatusItem!
    private var prefs = DockPrefs()
    private let settings = UserDefaults.standard
    private var settingsWindow:SettingsWindow?
    private var timer:Timer?
    private var status = L("Reading Dock…")
    private var source:Wallpaper?
    private var samples:SampleMap?
    private var loading = false
    private var lastCheck:TimeInterval = -100
    private let tracker = DockTracker()
    private var monitor:Any?
    private var dockWatcher:DispatchSourceFileSystemObject?
    private var dragStartedInDock = false
    private var dragGeneration = 0
    private var watchedMod:Int?
    private var nextFull:TimeInterval = 0
    private var nextEstimate:TimeInterval = 0
    private var trackingUntil:TimeInterval = 0
    private var movingTimer:Timer?
    private var trusted = false
    private var pointer = CGPoint.zero
    private var paused = false
    private var sleeping = false
    private var precise:Bool {settings.bool(forKey:"precise") && trusted}
    private var always:Bool {settings.bool(forKey:"always")}
    private var distance:CGFloat {settings.double(forKey:"distance")}
    private var offset:CGFloat {settings.double(forKey:"offset")}
    private var size:CGFloat {settings.double(forKey:"size")}
    private var threshold:Double {settings.double(forKey:"threshold")}
    private var wallStatus:String {always ? L("Always White") : (loading ? L("Reading wallpaper…") : samples == nil ? L("Wallpaper unavailable · Showing white dots") : source.map { L($0.kind) } ?? "")}

    func applicationDidFinishLaunching(_ notification:Notification) {
        settings.register(defaults:["distance":11.0,"size":4.5,"threshold":0.18])
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.image = Self.symbol()
        item.button?.toolTip = "DockGlow · "+L("Dock indicators")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification,NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification,NSWorkspace.didHideApplicationNotification,NSWorkspace.didUnhideApplicationNotification,NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self,selector:#selector(changed(_:)),name:name,object:nil)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(changed(_:)),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        center.addObserver(self,selector:#selector(activity),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        // Watch the public preferences file for changes to pinned and recent tiles.
        // Opening with O_EVTONLY never writes preferences or reads file contents.
        observeDockPreferences()
        watchedMod = prefs.values["mod-count"] as? Int
        // Compare pointer position only to Dock / minimize regions. No input is logged.
        monitor = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseUp,.leftMouseDown]) { [weak self] event in
            guard let self, !self.paused, !self.sleeping else {return}
            let cursor = NSEvent.mouseLocation
            let overDock = NSScreen.screens.contains { screen in
                guard screen.frame.contains(cursor) else {return false}
                let depth = max(self.prefs.edge.inset(screen),18)
                switch self.prefs.edge {
                case .bottom:return cursor.y-screen.frame.minY <= depth
                case .left:return cursor.x-screen.frame.minX <= depth
                case .right:return screen.frame.maxX-cursor.x <= depth
                }
            }
            if event.type == .leftMouseDown {
                self.dragStartedInDock = overDock
                if overDock && self.precise {self.track(for:0.26)}
                return
            }
            if overDock || self.dragStartedInDock { self.dockDrop() }
            else if !self.precise && Thumbnails.clickedMinimize(at:cursor) {self.refresh()}
            self.dragStartedInDock = false
            self.checkTransition()
        }
        let t = Timer(timeInterval:0.20,repeats:true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.045
        RunLoop.main.add(t,forMode:.common)
        timer = t
        refresh(true)
        // Recheck once the first run-loop turn has settled window bounds.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.20) { [weak self] in
            guard let self, !self.precise, !self.paused, !self.sleeping else {return}
            if Thumbnails.checkVisibility(force:true) {self.refresh()}
        }
        if CommandLine.arguments.contains("--settings") {showSettings()}
        if CommandLine.arguments.contains("--diagnostics") {
            print("DockGlow",Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") ?? "", "Precise:",precise,status)
            fflush(stdout)
        }
    }
    static func symbol() -> NSImage {
        let image = NSImage(size:NSSize(width:22,height:18),flipped:false) { _ in
            NSColor.black.setFill()
            for x in [1.0,8.0,15.0] {
                NSBezierPath(roundedRect:NSRect(x:x,y:7,width:5.5,height:6.5),xRadius:1.65,yRadius:1.65).fill()
                if x != 8 {NSBezierPath(ovalIn:NSRect(x:x+1.55,y:3,width:2.4,height:2.4)).fill()}
            }
            return true
        }
        image.isTemplate = true
        return image
    }
    private func observeDockPreferences() {
        dockWatcher?.cancel()
        let path = NSHomeDirectory()+"/Library/Preferences/com.apple.dock.plist"
        let fd = open(path,O_EVTONLY)
        guard fd >= 0 else {return}
        let watcher = DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,
            eventMask:[.write,.delete,.rename,.revoke],queue:.main)
        watcher.setCancelHandler { Darwin.close(fd) }
        watcher.setEventHandler { [weak self] in
            guard let self else {return}
            let replace = self.dockWatcher?.data.intersection([.delete,.rename,.revoke]).isEmpty == false
            if replace {
                self.dockWatcher?.cancel()
                DispatchQueue.main.asyncAfter(deadline:.now()+0.09) { [weak self] in self?.observeDockPreferences() }
            }
            self.checkDockChange()
        }
        dockWatcher = watcher
        watcher.resume()
    }

    private func checkDockChange() {
        guard !paused && !sleeping else {return}
        let next = DockPrefs()
        let mod = next.values["mod-count"] as? Int
        let changed = mod != watchedMod || next.tiles("persistent-apps").count != prefs.tiles("persistent-apps").count ||
            next.tiles("persistent-others").count != prefs.tiles("persistent-others").count ||
            next.tiles("recent-apps").count != prefs.tiles("recent-apps").count
        if changed {
            watchedMod = mod
            prefs = next
            nextFull = 0
            refresh()
        }
    }

    private func dockDrop() {
        dragGeneration += 1
        let generation = dragGeneration
        if precise {track(for:0.48)}
        checkDockChange()
        if !precise && Thumbnails.checkVisibility(force:true) { refresh() }
        for delay in [0.045,0.13,0.29,0.56,0.95] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
                guard let self, generation == self.dragGeneration else {return}
                self.checkDockChange()
                if !self.paused && !self.sleeping && !self.precise && Thumbnails.checkVisibility(force:true) {
                    self.refresh()
                }
            }
        }
    }
    func applicationWillTerminate(_ notification:Notification) {
        dockWatcher?.cancel()
        if let monitor {NSEvent.removeMonitor(monitor)}
    }
    @objc func changed(_ note:Notification) {
        if [NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification].contains(note.name) {sleeping = true}
        if [NSWorkspace.screensDidWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification].contains(note.name) {sleeping = false}
        if note.name == NSWorkspace.activeSpaceDidChangeNotification {lights.show([])}
        if note.name == NSWorkspace.didLaunchApplicationNotification {
            // Let a newly launched app finish registering its Dock tile.
            DispatchQueue.main.asyncAfter(deadline:.now()+0.20) { [weak self] in self?.refresh(true) }
        } else {refresh(true)}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.55) { [weak self] in self?.refresh(true) }
    }
    @objc private func activity() {
        guard !paused && !sleeping else {return}
        checkTransition()
    }
    private func track(for duration:TimeInterval) {
        trackingUntil = ProcessInfo.processInfo.systemUptime + duration
        guard movingTimer == nil else {return}
        let t = Timer(timeInterval:1.0/40,repeats:true) { [weak self] t in
            guard let self else {t.invalidate();return}
            if self.sleeping || self.paused || !self.precise || ProcessInfo.processInfo.systemUptime >= self.trackingUntil {
                t.invalidate()
                self.movingTimer = nil
                if !self.sleeping && !self.paused {self.refresh()}
                return
            }
            self.refresh()
        }
        movingTimer = t
        RunLoop.main.add(t,forMode:.common)
    }

    private func tick() {
        guard !paused && !sleeping else {return}
        let now = ProcessInfo.processInfo.systemUptime
        if now >= nextFull || now-lastCheck > 8 {refresh();return}
        if precise {
            let cursor = NSEvent.mouseLocation
            let nearDock = (prefs.hiding || prefs.magnify) && cursor != pointer && NSScreen.screens.contains {
                guard $0.frame.contains(cursor) else {return false}
                let border = max(100,prefs.edge.inset($0)+50)
                switch prefs.edge {
                case .bottom:return cursor.y-$0.frame.minY < border
                case .left:return cursor.x-$0.frame.minX < border
                case .right:return $0.frame.maxX-cursor.x < border
                }
            }
            pointer = cursor
            if nearDock {track(for:0.32)}
            if movingTimer == nil && tracker.shifted() {
                track(for:0.32)
                refresh()
            }
        } else if Thumbnails.checkVisibility() || now >= nextEstimate {refresh()}
    }
    private var lastReported:Int?
    private var lastProbe:TimeInterval = -1
    private func checkTransition() {
        guard !paused && !sleeping else {return}
        let now = ProcessInfo.processInfo.systemUptime
        guard now-lastProbe > 0.24 else {return}
        lastProbe = now
        // The Genie animation can finish just after 0.54 s. Watch both
        // edges of the transition, including a late settling frame.
        for delay in [0.03,0.09,0.31,0.49,0.55,0.61,0.76] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
                guard let self, !self.sleeping, !self.paused, self.movingTimer == nil else {return}
                if self.precise {
                    if self.tracker.shifted() { self.track(for:0.36); self.refresh() }
                } else if Thumbnails.checkVisibility() {self.refresh()}
            }
        }
    }

    func hide(_ message:String) {
        lights.show([])
        if status != message {status = message;item.button?.toolTip = "DockGlow · "+message}
    }
    func refresh(_ force:Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        if paused || sleeping {hide(paused ? L("Paused") : L("Sleeping"));return}
        let full = force || now >= nextFull
        let check = force || now-lastCheck >= 8
        if full {
            prefs = DockPrefs()
            watchedMod = prefs.values["mod-count"] as? Int
            let wasTrusted = trusted
            trusted = settings.bool(forKey:"precise") && AXIsProcessTrusted()
            if trusted != wasTrusted && CommandLine.arguments.contains("--diagnostics") {
                print("Precise mode:",trusted)
                fflush(stdout)
            }
            if trusted != wasTrusted {Thumbnails.reset()}
            if force {Thumbnails.refreshAt = 0}
            nextFull = now+4
        }
        if check {lastCheck = now}
        nextEstimate = now+4
        let opts = NSApp.currentSystemPresentationOptions
        if opts.contains(.hideDock) || opts.contains(.fullScreen) || opts.contains(.autoHideDock) && !prefs.hiding {
            hide(L("Dock hidden"));return
        }
        if prefs.values["show-process-indicators"] as? Bool == false {
            hide(L("Enable running indicators in Dock settings"));return
        }
        let useAX = precise
        let current = useAX ? tracker.sample(prefs,full:full) : prefs.estimate()
        guard let layout = current else {
            hide(useAX ? L("Waiting for the Dock") : L("Dock unavailable · Try Accessibility positioning"));return
        }
        if !always && (check || source == nil) {
            let next = Wallpaper.current(layout.screen)
            if source != next {
                source = next
                samples = nil
                loading = true
                Task { @MainActor [weak self] in
                    let map = await next.load()
                    guard let self, self.source == next else {return}
                    self.samples = map
                    self.loading = false
                    self.refresh()
                }
            }
        }
        let f = layout.screen.frame
        let points = layout.points(distance:distance,offset:offset).filter { p in
            f.contains(p) && (always || (!loading && (samples?.luminance(at:p,on:f) ?? 0) < threshold))
        }
        lights.show(points,size:size,measured:useAX)
        if CommandLine.arguments.contains("--diagnostics"), !useAX, lastReported != Thumbnails.lastCount {
            lastReported = Thumbnails.lastCount
            print("Estimated thumbnails:",Thumbnails.lastCount,"Running tiles:",layout.positions.count)
            fflush(stdout)
        }
        let updated = layout.label+" · "+String(format:L("%d of %d white"),points.count,layout.positions.count)
        if status != updated {status = updated;item.button?.toolTip = "DockGlow · "+status}
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        func line(_ title:String, _ action:Selector? = nil, _ on:Bool = false, in target:NSMenu? = nil, key:String = "") -> NSMenuItem {
            let i = NSMenuItem(title:title,action:action,keyEquivalent:key)
            i.target = self
            i.state = on ? .on : .off
            (target ?? menu).addItem(i)
            return i
        }
        func group(_ title:String) -> NSMenu {
            let sub = NSMenu(title:title)
            line(title).submenu = sub
            return sub
        }
        _ = line("DockGlow   ·   "+status)
        if !paused && source != nil {_ = line(wallStatus)}
        menu.addItem(.separator())
        _ = line(L("Automatic"),#selector(mode(_:)),!always)
        line(L("Always White"),#selector(mode(_:)),always).tag = 1
        let sensitivity = group(L("Brightness Threshold"))
        for (text,value) in [(L("Dark Only"),0.08),(L("Standard"),0.18),(L("Include Midtones"),0.32)] {
            line(text,#selector(setNumber(_:)),threshold == value,in:sensitivity).representedObject = ["threshold":value]
        }
        let geometry = group(L("Size and Position"))
        func adjust(_ title:String,_ name:String,_ current:Double,_ steps:[Double]) {
            let sub = NSMenu(title:title)
            line(title+"   "+String(format:"%g pt",current),in:geometry).submenu = sub
            for value in steps {
                line(String(format:"%g pt",value),#selector(setNumber(_:)),value == current,in:sub).representedObject = [name:value]
            }
        }
        adjust(L("Diameter"),"size",size,Array(stride(from:4.0,through:8.0,by:0.5)))
        adjust(L("Distance from Edge"),"distance",distance,Array(stride(from:5.0,through:18.0,by:0.5)))
        adjust(L("Offset Along Dock"),"offset",offset,Array(stride(from:-4.0,through:4.0,by:0.5)))
        geometry.addItem(.separator())
        _ = line(L("Reset Size and Position"),#selector(resetGeometry),in:geometry)
        menu.addItem(.separator())
        _ = line(L("Settings…"),#selector(showSettings),key:",")
        _ = line(L("Use Accessibility for Positioning…"),#selector(toggleAX),precise)
        if !precise {
            _ = line(L("Estimate Minimized Windows"),#selector(toggleThumbnails),!settings.bool(forKey:"ignoreThumbnails"))
        }
        _ = line(L("Refresh Wallpaper and Layout"),#selector(reload))
        _ = line(L("Open at Login"),#selector(login),SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        _ = line(paused ? L("Resume") : L("Pause"),#selector(pause))
        _ = line(L("Quit DockGlow"),#selector(quit),key:"q")
    }
    @objc func showSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindow { [weak self] in self?.refresh(true) }
        }
        NSApp.activate(ignoringOtherApps:true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool {
        showSettings()
        return false
    }
    @objc func mode(_ i:NSMenuItem) {settings.set(i.tag == 1,forKey:"always");refresh(true)}
    @objc func setNumber(_ i:NSMenuItem) {
        if let kv = i.representedObject as? [String:Double] {
            for (key,v) in kv {settings.set(v,forKey:key)}
            refresh(true)
        }
    }
    @objc func resetGeometry() {
        for key in ["size","distance","offset"] {settings.removeObject(forKey:key)}
        refresh(true)
    }
    @objc func pause() {paused.toggle();item.button?.appearsDisabled = paused;refresh(true)}
    @objc func reload() {Thumbnails.reset();source = nil;refresh(true)}
    @objc func quit() {NSApp.terminate(nil)}
    @objc func toggleThumbnails() {
        Thumbnails.reset()
        settings.set(!settings.bool(forKey:"ignoreThumbnails"),forKey:"ignoreThumbnails")
        refresh(true)
    }
    @objc func toggleAX() {
        if precise {settings.set(false,forKey:"precise");refresh(true);return}
        if !AXIsProcessTrusted() {
            let alert = NSAlert()
            alert.messageText = L("Follow Dock icons as they move")
            alert.informativeText = L("DockGlow can read icon positions and running states when the Dock moves, hides, or magnifies. Allow DockGlow in System Settings → Privacy & Security → Accessibility.\n\nYou can also keep using estimated positions without granting access.")
            alert.addButton(withTitle:L("Request Access"))
            alert.addButton(withTitle:L("Cancel"))
            NSApp.activate(ignoringOtherApps:true)
            guard alert.runModal() == .alertFirstButtonReturn else {return}
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key:true] as CFDictionary)
        }
        settings.set(true,forKey:"precise")
        refresh(true)
    }
    @objc func login() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled:try service.unregister()
            case .requiresApproval:SMAppService.openSystemSettingsLoginItems()
            default:try service.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = L("Couldn’t update login items")
            alert.informativeText = L("Move DockGlow to Applications and try again.")+"\n"+error.localizedDescription
            alert.addButton(withTitle:L("Done"))
            alert.runModal()
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if CommandLine.arguments.contains("--verify-alignment") {verifyAlignment();exit(0)}
if CommandLine.arguments.contains("--verify-languages") {verifyLanguages();exit(0)}
if CommandLine.arguments.contains("--verify") {verify()}
let controller = Controller()
app.delegate = controller
app.run()
