import SwiftUI

struct NewKitten: View {
    @ObservedObject var model: CatModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var pattern: Coat.Pattern
    @State private var main: Color
    @State private var patch: Color
    @State private var iris: Color
    @State private var background: Color
    @State private var error: String?
    @State private var identity = UUID().uuidString.lowercased()
    @State private var birth = ProcessInfo.processInfo.systemUptime

    init(model:CatModel,base:Coat) {
        self.model = model
        _pattern = State(initialValue:base.pattern)
        _main = State(initialValue:Color(nsColor:NSColor(hex:base.coat)))
        _patch = State(initialValue:Color(nsColor:NSColor(hex:base.mark)))
        _iris = State(initialValue:Color(nsColor:NSColor(hex:base.eyes)))
        _background = State(initialValue:Color(nsColor:NSColor(hex:base.background)))
    }
    private var title:String { name.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var draft: Coat {
        let color = NSColor(main).usingColorSpace(.sRGB) ?? .black
        let shade = color.blended(withFraction:0.19,of:.black) ?? color
        return Coat(id:identity,name:title,breed:pattern.title,coat:color.rgbHex,shadow:shade.rgbHex,
            mark:NSColor(patch).rgbHex,eyes:NSColor(iris).rgbHex,nose:"DD8078",ear:"DB908D",
            background:NSColor(background).rgbHex,pattern:pattern)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("添加新猫咪").font(.system(size:19,weight:.bold))
            HStack(spacing:20) {
                TimelineView(.animation(minimumInterval:1/24)) { _ in
                    let t = ProcessInfo.processInfo.systemUptime - birth
                    CatPicture(coat:draft,action:.move,time:t)
                        .frame(width:138,height:138).background(background,in:RoundedRectangle(cornerRadius:17))
                }
                VStack(alignment:.leading,spacing:12) {
                    TextField("给猫咪起个名字",text:$name)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of:name) { s in if s.count > 10 { name = String(s.prefix(10)) } }
                    Picker("花纹",selection:$pattern) {
                        ForEach(Coat.Pattern.allCases,id:\.self) { p in Text(p.title).tag(p) }
                    }.pickerStyle(.segmented).labelsHidden()
                    HStack(spacing:16) {
                        swatch("毛色",$main)
                        swatch("花纹",$patch).disabled(pattern == .solid || pattern == .tuxedo)
                        swatch("眼睛",$iris)
                        swatch("背景",$background)
                    }
                }.frame(width:234)
            }
            if let error { Text(error).font(.caption).foregroundColor(.red).fixedSize(horizontal:false,vertical:true) }
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存并使用") {
                    let item = draft
                    do {
                        try item.saveNew()
                        model.reload()
                        model.choose(item.id)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }.disabled(title.isEmpty).keyboardShortcut(.defaultAction)
            }
        }.padding(24).background(Color(nsColor:NSColor(hex:"F8F7F3")))
            .environment(\.colorScheme,.light)
    }
    private func swatch(_ label:String,_ color: Binding<Color>) -> some View {
        VStack(spacing:4) {
            ColorPicker(label, selection:color,supportsOpacity:false).labelsHidden().accessibilityLabel(label)
            Text(label).font(.caption)
        }.frame(width:44)
    }
}
