import Cocoa
import ImageIO
import AVFoundation

// Top-left origin, sRGB. Average local linear luminance, not the whole wallpaper.
struct SampleMap {
    let width: Int, height: Int
    let pixels: [Float]
    init?(_ image: CGImage) {
        let ratio = min(1, 768.0 / Double(max(image.width, image.height)))
        width = max(1, Int(Double(image.width)*ratio))
        height = max(1, Int(Double(image.height)*ratio))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data:nil, width:width, height:height, bitsPerComponent:8,
                           bytesPerRow:4*width, space:space,
                           bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in:CGRect(x:0,y:0,width:width,height:height))
        let bytes = data.assumingMemoryBound(to:UInt8.self)
        let linear = (0...255).map { value -> Double in
            let v = Double(value)/255
            return v <= 0.04045 ? v/12.92 : pow((v+0.055)/1.055, 2.4)
        }
        var values = [Float]()
        values.reserveCapacity(width*height)
        for i in stride(from:0,to:4*width*height,by:4) {
            let r = linear[Int(bytes[i])], g = linear[Int(bytes[i+1])], b = linear[Int(bytes[i+2])]
            values.append(Float(0.2126*r + 0.7152*g + 0.0722*b))
        }
        withExtendedLifetime(ctx) {}
        pixels = values
    }
    func luminance(at p: CGPoint, on frame: CGRect) -> Double {
        let scale = max(frame.width/Double(width),frame.height/Double(height))
        let ix = Int(floor((p.x-frame.midX)/scale + Double(width)/2))
        let iy = Int(floor((frame.midY-p.y)/scale + Double(height)/2))
        let radius = max(1,Int(10/scale))
        var total = 0.0, n = 0
        for y in (iy-radius)...(iy+radius) where (0..<height).contains(y) {
            for x in (ix-radius)...(ix+radius) where (0..<width).contains(x) {
                total += Double(pixels[y*width+x]); n += 1
            }
        }
        return n == 0 ? 0.0 : total/Double(n)
    }
}

typealias Dict = [String:Any]
struct Wallpaper: Equatable {
    var url: URL?
    var kind: String
    var stamp: Date?
    var dark: Bool
    static func current(_ screen:NSScreen) -> Wallpaper {
        let ws = NSWorkspace.shared
        var url = ws.desktopImageURL(for:screen)
        var kind = "Desktop picture"
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/com.apple.wallpaper")
        // For aerials the workspace can point to DefaultDesktop instead of the chosen asset.
        if url == nil || url?.lastPathComponent == "DefaultDesktop.heic" || url?.pathExtension == "mov" {
            if let data = try? Data(contentsOf:dir.appendingPathComponent("Store/Index.plist")),
               let record = try? PropertyListSerialization.propertyList(from:data,format:nil) as? Dict {
                let sid = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
                let uuid = CGDisplayCreateUUIDFromDisplayID(sid).map { CFUUIDCreateString(nil,$0.takeRetainedValue()) as String } ?? ""
                let display = (record["Displays"] as? Dict)?[uuid] as? Dict
                let group = display ?? record["AllSpacesAndDisplays"] as? Dict ?? [:]
                let entry = (group["Linked"] as? Dict) ?? (group["Desktop"] as? Dict) ?? [:]
                let content = entry["Content"] as? Dict
                if let choice = (content?["Choices"] as? [Dict])?.first,
                   (choice["Provider"] as? String)?.hasSuffix(".aerials") == true,
                   let cfg = choice["Configuration"] as? Data,
                   let dict = try? PropertyListSerialization.propertyList(from:cfg,format:nil) as? Dict,
                   let id = dict["assetID"] as? String, UUID(uuidString:id) != nil {
                    let thumb = dir.appendingPathComponent("aerials/thumbnails/"+id+".png")
                    let movie = dir.appendingPathComponent("aerials/videos/"+id+".mov")
                    if FileManager.default.isReadableFile(atPath:thumb.path) {
                        url = thumb; kind = "Aerial wallpaper preview"
                    } else if FileManager.default.isReadableFile(atPath:movie.path) {
                        url = movie; kind = "First frame of aerial wallpaper"
                    }
                }
            }
        }
        let stamp = try? url?.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
        return Wallpaper(url:url,kind:kind,stamp:stamp,dark:NSApp.effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua)
    }
    func load() async -> SampleMap? {
        guard let url, url.isFileURL else { return nil }
        if url.pathExtension.lowercased() == "mov" {
            let gen = AVAssetImageGenerator(asset:AVURLAsset(url:url))
            gen.maximumSize = CGSize(width:768,height:768)
            gen.appliesPreferredTrackTransform = true
            guard let frame = try? await gen.image(at:.zero) else {return nil}
            return SampleMap(frame.image)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil) else { return nil }
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                         kCGImageSourceThumbnailMaxPixelSize:768,kCGImageSourceCreateThumbnailWithTransform:true]
        let count = CGImageSourceGetCount(source)
        let index = count == 2 && dark && url.pathExtension.lowercased() == "heic" ? 1 : 0
        guard let image = CGImageSourceCreateThumbnailAtIndex(source,index,options as CFDictionary) else {return nil}
        return SampleMap(image)
    }
}
