import Cocoa

func verify() {
    let prefs = DockPrefs()
    guard let layout = prefs.estimate() else { print("No visible Dock.");exit(1) }
    print("Actual inferred centers",layout.positions)
    let source = Wallpaper.current(layout.screen)
    print("Wallpaper:",source.kind)
    let s = layout.screen.frame
    let points = layout.points(distance:11,offset:0)
    Task {
        guard let map = await source.load() else {print("No map");exit(2)}
        print("Luminance",points.map {map.luminance(at:$0,on:s)})
        print("Test 1, dark / bright halves, orientation and crop")
        let c = CGContext(data:nil,width:200,height:200,bitsPerComponent:8,bytesPerRow:800,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(gray:0,alpha:1); c.fill(CGRect(x:0,y:0,width:200,height:200))
        c.setFillColor(gray:1,alpha:1); c.fill(CGRect(x:100,y:0,width:100,height:100))
        let demo = SampleMap(c.makeImage()!)!
        let f = CGRect(x:-400,y:0,width:400,height:200)
        precondition(demo.luminance(at:CGPoint(x:-100,y:20),on:f)>0.95)
        precondition(demo.luminance(at:CGPoint(x:-100,y:180),on:f)<0.03)
        precondition(demo.luminance(at:CGPoint(x:-300,y:20),on:f)<0.03)
        print("Test 2, indicator geometry")
        precondition(Edge.bottom.point(80,11,f) == CGPoint(x:-320,y:11))
        precondition(Edge.left.point(80,11,f) == CGPoint(x:-389,y:120))
        precondition(Edge.right.point(80,11,f) == CGPoint(x:-11,y:120))
        print("OK")
        exit(0)
    }
    NSApp.run()
}

func verifyLanguages() {
    precondition(AppLanguage.resolve(.system,preferred:["zh-Hant-TW"]) == .traditional)
    precondition(AppLanguage.resolve(.system,preferred:["zh-Hans-TW"]) == .simplified)
    precondition(AppLanguage.resolve(.system,preferred:["zh-HK"]) == .traditional)
    precondition(AppLanguage.resolve(.system,preferred:["fr-FR"]) == .english)
    precondition(AppLanguage.resolve(.english,preferred:["zh-TW"]) == .english)
    var baseline = Set<String>()
    for language in [AppLanguage.english,.simplified,.traditional] {
        guard let url = Bundle.main.url(forResource:"Localizable",withExtension:"strings",subdirectory:nil,localization:language.rawValue),
              let dict = try? PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil) as? [String:String]
        else {fatalError("Missing translations")}
        let keys = Set(dict.keys)
        if baseline.isEmpty {baseline = keys}
        precondition(keys == baseline && !keys.isEmpty)
        for (key,value) in dict {
            precondition(!value.isEmpty && language.string(key) == value)
            precondition(key.components(separatedBy:"%d").count == value.components(separatedBy:"%d").count)
        }
        print(language.rawValue,language.string("Settings…"),dict.count)
    }
    print("OK")
}

func verifyAlignment() {
    let f = CGRect(x:0,y:0,width:2560,height:1440)
    func center(_ x:CGFloat, _ y:CGFloat, _ edge:Edge = .bottom, _ handoff:Bool = false, _ role:String = "AXApplicationDockItem") -> CGFloat? {
        DockIcon(frame:CGRect(x:x-36.5,y:y-36.5,width:73,height:73),subrole:role,running:true,isHandoff:handoff).center(on:f,edge:edge)
    }
    for thumbnailCount in 0...2 {
        for leadingHandoff in [false,true] {
            let delta = (leadingHandoff ? 56.0 : 0) - CGFloat(thumbnailCount)*38.5
            let measured = [513.5,1052.5,1745.5].compactMap {center($0+delta,50)}
            let expected = [513.5,1052.5,1745.5].map {floor($0+delta)}
            precondition(measured == expected)
            if thumbnailCount == 1 && !leadingHandoff {precondition(measured == [475,1014,1707])}
            if leadingHandoff {precondition(center(410,50,.bottom,true) == nil)}
        }
    }
    precondition(center(1988,50,.bottom,false,"AXMinimizedWindowDockItem") == nil)
    precondition(center(51,920,.left) == 520)
    precondition(center(2508,830,.right) == 610)
    if let screen = NSScreen.screens.first,screen.frame.width >= 1800 {
        let apps = (1...16).map { ["tile-data":["bundle-identifier":"test.\($0)"]] }
        let prefs = DockPrefs(values:["persistent-apps":apps,"persistent-others":[["type":"folder"]],
            "recent-apps":[["tile-data":["bundle-identifier":"test.recent"]]],"tilesize":73])
        let base = floor(screen.frame.width/2 - 766.5)
        for count in [0,1,2,1,0] {
            let layout = prefs.estimate(screen,["com.apple.finder","test.7","test.16"],thumbnails:count)
            let shift = [0.0,38.0,77.0][count]
            precondition(layout?.positions == [base-shift,base+539-shift,base+1232-shift])
        }
        var removed = prefs
        removed.values["persistent-apps"] = Array(apps.dropLast())
        let before = prefs.estimate(screen,["com.apple.finder","test.7"],thumbnails:1)!
        let after = removed.estimate(screen,["com.apple.finder","test.7"],thumbnails:1)!
        precondition(after.positions[0]-before.positions[0] == 38)
        precondition(after.positions[1]-before.positions[1] == 38)
        precondition(!Thumbnails.candidate(CGRect(x:0,y:screen.frame.height-500,width:500,height:500),primary:screen.frame))
    }
    var history = ThumbnailHistory()
    func check(_ time:Double,_ present:Set<Int>,_ visible:Set<Int>,_ expected:Set<Int>) {
        history.update(present:present,visible:visible,now:time)
        precondition(history.minimized == expected)
    }
    check(0,[10,11],[10],[11]) // existing minimized window
    check(0.1,[11],[],[11]) // missing during minimize
    check(0.3,[10,11],[],[10,11])
    check(0.4,[10],[],[10,11])
    check(0.5,[10,11],[11],[10])
    check(0.6,[10,11],[10,11],[])
    check(0.7,[10,11,12],[10,11],[]) // app launch
    check(0.9,[10,11,12],[10,11,12],[])
    check(1,[10,11,12,13],[10,11,12],[]) // new ID already offscreen
    check(history.reviewAt,[10,11,12,13],[10,11,12],[13])
    check(2,[10,11,12],[10,11,12],[13])
    check(2.3,[10,11,12],[10,11,12],[]) // closed
    for n in 3...60 {
        let t = Double(n)
        check(t,[10,11],[11],[10])
        check(t+0.15,[10,11],[],[10,11])
        check(t+0.30,[10,11],[10],[11])
        check(t+0.45,[10,11],[10,11],[])
    }
    history.update(present:[14],visible:[],now:62,previouslyVisible:[14])
    precondition(history.minimized == [14])
    let glide = Glide(from:[CGPoint(x:513,y:11)],to:[CGPoint(x:475,y:11)],start:0,duration:0.18)
    let steps = (0...12).map {glide.sample(Double($0)/60)[0]}
    precondition(steps.first?.x == 513 && steps.last?.x == 475)
    precondition(steps.allSatisfy {$0.y == 11})
    precondition(zip(steps,steps.dropFirst()).allSatisfy {$0.x >= $1.x})
    print("Alignment and interpolation checks passed")
}
