import Cocoa
import ApplicationServices
import ServiceManagement

final class Controller:NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let lights = Lights()
    private var item:NSStatusItem!
    private var prefs = DockPrefs()
    private let settings = UserDefaults.standard
    private var timer:Timer?
    private var status = "正在读取 Dock"
    private var source:Wallpaper?
    private var samples:SampleMap?
    private var loading = false
    private var lastCheck:TimeInterval = -100
    private var lastTick:TimeInterval = -100
    private var paused = false
    private var sleeping = false
    private var precise:Bool {settings.bool(forKey:"precise") && AXIsProcessTrusted()}
    private var always:Bool {settings.bool(forKey:"always")}
    private var distance:CGFloat {settings.double(forKey:"distance")}
    private var offset:CGFloat {settings.double(forKey:"offset")}
    private var size:CGFloat {settings.double(forKey:"size")}
    private var threshold:Double {settings.double(forKey:"threshold")}
    private var wallStatus:String {always ? "始终反白" : (loading ? "正在读取壁纸…" : samples == nil ? "壁纸不可用 · 暂时反白" : source?.kind ?? "")}

    func applicationDidFinishLaunching(_ notification:Notification) {
        settings.register(defaults:["distance":11.0,"size":4.5,"threshold":0.18])
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.image = Self.symbol()
        item.button?.toolTip = "DockGlow · Dock 指示灯"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification,NSWorkspace.didLaunchApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification,NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self,selector:#selector(changed(_:)),name:name,object:nil)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(changed(_:)),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        let t = Timer(timeInterval:0.20,repeats:true) { [weak self] _ in self?.refresh() }
        t.tolerance = 0.045
        RunLoop.main.add(t,forMode:.common)
        timer = t
        refresh(true)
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
    @objc func changed(_ note:Notification) {
        if [NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification].contains(note.name) {sleeping = true}
        if [NSWorkspace.screensDidWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification].contains(note.name) {sleeping = false}
        if note.name == NSWorkspace.activeSpaceDidChangeNotification {lights.show([])}
        lastCheck = -100
        refresh(true)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.55) { [weak self] in self?.refresh(true) }
    }
    func hide(_ message:String) {
        lights.show([])
        status = message
    }
    func refresh(_ force:Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        if paused || sleeping {hide(paused ? "已暂停" : "已休眠");return}
        let fast = prefs.hiding || prefs.magnify
        if !force && now-lastTick < (fast ? 0.15 : 0.75) {return}
        lastTick = now
        let check = force || now-lastCheck >= 3
        if check {prefs = DockPrefs(); lastCheck = now}
        let opts = NSApp.currentSystemPresentationOptions
        if opts.contains(.hideDock) || opts.contains(.fullScreen) || opts.contains(.autoHideDock) && !prefs.hiding {
            hide("Dock 已隐藏");return
        }
        if prefs.values["show-process-indicators"] as? Bool == false {
            hide("请先打开系统的 Dock 运行指示灯");return
        }
        let useAX = precise
        let current = useAX ? exactLayout(prefs) : prefs.estimate()
        guard let layout = current else {
            hide(useAX ? "等待 Dock 显示" : "布局变化或隐藏 · 可启用辅助功能定位");return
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
        lights.show(points,size:size)
        status = "\(layout.label) · \(points.count) / \(layout.positions.count) 个反白"
        item.button?.toolTip = "DockGlow · "+status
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
        _ = line("随壁纸自动反白",#selector(mode(_:)),!always)
        line("始终反白",#selector(mode(_:)),always).tag = 1
        let sensitivity = group("反白范围")
        for (text,value) in [("仅深色",0.08),("标准",0.18),("含中等亮度",0.32)] {
            line(text,#selector(setNumber(_:)),threshold == value,in:sensitivity).representedObject = ["threshold":value]
        }
        let geometry = group("大小和位置")
        func adjust(_ title:String,_ name:String,_ current:Double,_ steps:[Double]) {
            let sub = NSMenu(title:title)
            line(title+"   "+String(format:"%g pt",current),in:geometry).submenu = sub
            for value in steps {
                line(String(format:"%g pt",value),#selector(setNumber(_:)),value == current,in:sub).representedObject = [name:value]
            }
        }
        adjust("直径","size",size,[4,4.5,5,5.5,6,7,8])
        adjust("距屏幕边缘","distance",distance,Array(stride(from:5.0,through:18.0,by:0.5)))
        adjust("沿 Dock 偏移","offset",offset,Array(stride(from:-4.0,through:4.0,by:0.5)))
        geometry.addItem(.separator())
        _ = line("恢复默认位置和大小",#selector(resetGeometry),in:geometry)
        menu.addItem(.separator())
        _ = line("使用辅助功能定位…",#selector(toggleAX),precise)
        _ = line("重新读取壁纸和布局",#selector(reload))
        _ = line("登录时启动",#selector(login),SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        _ = line(paused ? "继续显示" : "暂停显示",#selector(pause))
        _ = line("退出 DockGlow",#selector(quit),key:"q")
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
    @objc func reload() {source = nil;refresh(true)}
    @objc func quit() {NSApp.terminate(nil)}
    @objc func toggleAX() {
        if precise {settings.set(false,forKey:"precise");refresh(true);return}
        if !AXIsProcessTrusted() {
            let alert = NSAlert()
            alert.messageText = "跟踪 Dock 图标的位置"
            alert.informativeText = "窗口最小化、Dock 自动隐藏或图标放大时，可以从 Dock 读取图标的位置和运行状态。macOS 需要你在“隐私与安全性 → 辅助功能”中允许 DockGlow。\n\n你也可以继续用免授权的布局估算。"
            alert.addButton(withTitle:"请求权限")
            alert.addButton(withTitle:"取消")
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
            alert.messageText = "无法修改登录项"
            alert.informativeText = "可以把 DockGlow 放入“应用程序”后重试。\n"+error.localizedDescription
            alert.runModal()
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if CommandLine.arguments.contains("--verify") {verify()}
let controller = Controller()
app.delegate = controller
app.run()
