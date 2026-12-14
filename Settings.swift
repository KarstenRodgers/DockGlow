import SwiftUI
import AppKit

struct SettingsView: View {
    @AppStorage("language") private var language = AppLanguage.system.rawValue
    @AppStorage("always") private var always = false
    @AppStorage("threshold") private var threshold = 0.18
    @AppStorage("size") private var size = 4.5
    @AppStorage("distance") private var distance = 11.0
    @AppStorage("offset") private var offset = 0.0
    var changed: () -> Void
    var close: () -> Void

    private static let icon = Bundle.main.url(forResource:"AppIcon",withExtension:"icns")
        .flatMap { NSImage(contentsOf:$0) } ?? NSApp.applicationIconImage!

    private var active: AppLanguage {
        AppLanguage.resolve(AppLanguage(rawValue:language) ?? .system, preferred:Locale.preferredLanguages)
    }

    private func adjustment(_ key:String, _ value:Binding<Double>, _ range:ClosedRange<Double>) -> some View {
        HStack(spacing:12) {
            Text(active.string(key)).frame(width:150,alignment:.leading)
            Slider(value:value, in:range, step:0.5)
                .accessibilityLabel(active.string(key))
            Text(String(format:"%g pt",value.wrappedValue))
                .monospacedDigit().frame(width:54,alignment:.trailing)
        }
    }

    var body: some View {
        let lang = active
        VStack(spacing:0) {
            HStack(spacing:10) {
                Image(nsImage:Self.icon).resizable().frame(width:60,height:60)
                VStack(alignment:.leading,spacing:3) {
                    Text("DockGlow").font(.title2.weight(.semibold))
                    Text(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "")
                        .foregroundStyle(.secondary).font(.callout)
                }
                Spacer()
                IndicatorPreview(always:always,threshold:threshold,diameter:size,distance:distance,offset:offset)
                    .accessibilityLabel(lang.string("Preview"))
            }
            .padding(.horizontal,22).padding(.top,12)
            Form {
                Section {
                    Picker(selection:$language) {
                        Text(lang.string("System Default")).tag("system")
                        Text("English").tag("en")
                        Text("简体中文").tag("zh-Hans")
                        Text("繁體中文").tag("zh-Hant")
                    } label: {
                        Label(lang.string("Language"),systemImage:"globe")
                    }
                    .pickerStyle(.menu)
                }
                Section(lang.string("Appearance")) {
                    Picker(lang.string("Mode"),selection:$always) {
                        Text(lang.string("Automatic")).tag(false)
                        Text(lang.string("Always White")).tag(true)
                    }.pickerStyle(.segmented)
                    Picker(lang.string("Brightness Threshold"),selection:$threshold) {
                        Text(lang.string("Dark Only")).tag(0.08)
                        Text(lang.string("Standard")).tag(0.18)
                        Text(lang.string("Include Midtones")).tag(0.32)
                    }.disabled(always)
                }
                Section(lang.string("Size and Position")) {
                    adjustment("Diameter",$size,4...8)
                    adjustment("Distance from Edge",$distance,5...18)
                    adjustment("Offset Along Dock",$offset,-4...4)
                    HStack {
                        Spacer()
                        Button(lang.string("Reset Size and Position")) {
                            size = 4.5; distance = 11; offset = 0
                        }
                        .disabled(size == 4.5 && distance == 11 && offset == 0)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            HStack {
                Text(lang.string("Changes take effect immediately.")).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(lang.string("Done"),action:close).keyboardShortcut(.defaultAction)
            }.padding(.horizontal,24).padding(.bottom,18)
        }
        .frame(width:500,height:550)
        .background(Color(nsColor:.windowBackgroundColor))
        .environment(\.locale,Locale(identifier:lang.rawValue))
        .onChange(of:language) { _,_ in changed() }
        .onChange(of:always) { _,_ in changed() }
        .onChange(of:[threshold,size,distance,offset]) { _,_ in changed() }
    }
}

// Synthetic preview. No wallpaper or screen access is needed for this view.
private struct IndicatorPreview:View {
    let always:Bool
    let threshold:Double, diameter:Double, distance:Double, offset:Double
    private let luminance = [0.04,0.12,0.25,0.46,0.75]
    private let symbols = ["cloud.fill","paperplane.fill","music.note","leaf.fill","sun.max.fill"]
    private let colors:[Color] = [.blue,.indigo,.pink,.green,.orange]
    var body:some View {
        HStack(spacing:10) {
            ForEach(0..<5,id:\.self) { i in
                VStack(spacing:7) {
                    Image(systemName:symbols[i]).font(.system(size:14,weight:.medium))
                        .foregroundStyle(.white).frame(width:27,height:27)
                        .background(colors[i].gradient,in:RoundedRectangle(cornerRadius:7))
                        .shadow(color:.black.opacity(0.12),radius:1,y:1)
                    Circle().fill(always || luminance[i] < threshold ? Color.white : Color.black)
                        .frame(width:diameter,height:diameter)
                        .frame(width:8,height:8)
                        .offset(x:offset,y:(11-distance)*0.6)
                }
            }
        }
        .frame(width:206,height:64)
        .background(LinearGradient(colors:[Color(red:0.07,green:0.11,blue:0.23),Color(red:0.89,green:0.94,blue:1)],startPoint:.leading,endPoint:.trailing),in:RoundedRectangle(cornerRadius:15))
        .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(.primary.opacity(0.09)))
        .accessibilityElement(children:.ignore)
    }
}

final class SettingsWindow:NSWindow {
    init(update:@escaping ()->Void) {
        super.init(contentRect:NSRect(x:0,y:0,width:500,height:550),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        title = L("DockGlow Settings")
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView:SettingsView(changed:{ [weak self] in
            self?.title = L("DockGlow Settings")
            update()
        },close:{ [weak self] in self?.close() }))
        center()
    }
}
