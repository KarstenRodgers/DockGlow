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
