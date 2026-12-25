import AppKit

struct Coat: Codable, Identifiable {
    enum Pattern: String, Codable, CaseIterable {
        case solid, tabby, calico, tuxedo
        var title: String {
            switch self {
            case .solid: return "纯色"
            case .tabby: return "虎斑"
            case .calico: return "三花"
            case .tuxedo: return "白袜"
            }
        }
    }
    let id, name, breed, coat, shadow, mark, eyes, nose, ear, background: String
    let pattern: Pattern
    static var library: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MiaoCursor/Cats", isDirectory: true)
    }
    static let ink = Coat(id:"ink", name:"小墨", breed:"黑猫", coat:"17161E", shadow:"0D0C14",
                          mark:"393745", eyes:"FFD15D", nose:"F5A38F", ear:"73505B",
                          background:"F4D781", pattern:.solid)
    func saveNew() throws {
        try FileManager.default.createDirectory(at:Self.library,withIntermediateDirectories:true)
        let file = Self.library.appendingPathComponent(id+".json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        try encoder.encode(self).write(to:file,options:.withoutOverwriting)
    }
    static func load(_ url: URL) -> [Coat] {
        let files = (try? FileManager.default.contentsOfDirectory(at: url,
                        includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return files.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { file in
            guard file.pathExtension.lowercased() == "json",
                  let data = try? Data(contentsOf: file), data.count <= 16384,
                  let item = try? JSONDecoder().decode(Coat.self, from: data),
                  !item.id.isEmpty, !item.name.isEmpty,
                  [item.coat,item.shadow,item.mark,item.eyes,item.nose,item.ear,item.background]
                    .allSatisfy({ $0.utf8.count == 6 && UInt32($0, radix: 16) != nil }) else { return nil }
            return item
        }
    }
    static func all() -> [Coat] {
        var cats = Bundle.main.resourceURL.map { load($0.appendingPathComponent("Cats")) } ?? []
        if cats.isEmpty { cats = [.ink] }
        var seen = Set<String>()
        return (cats + load(library)).filter { seen.insert($0.id).inserted }
    }
}
extension NSColor {
    var rgbHex: String {
        guard let color = usingColorSpace(.sRGB) else { return "15151C" }
        return [color.redComponent,color.greenComponent,color.blueComponent].map {
            String(format:"%02X", Int((min(1,max(0,$0))*255).rounded()))
        }.joined()
    }
    convenience init(hex: String) {
        let value = UInt32(hex, radix:16) ?? 0
        self.init(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                  blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}

extension CatAction {
    var label: String {
        switch self {
        case .idle: return "待机"
        case .move: return "移动"
        case .left: return "左键"
        case .right: return "右键"
        case .middle: return "中键"
        case .drag: return "拖动"
        case .load: return "等待"
        case .scroll: return "滚动"
        case .volume: return "音量"
        case .shake: return "轻晃"
        case .dizzy: return "晃晕"
        case .sleep: return "睡觉"
        }
    }
}
