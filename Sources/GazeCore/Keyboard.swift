// The keyboard's pages and the eye dial: which buttons there are and where. Sizes are in centimetres.
import CoreGraphics
import Foundation

/// A piece of the eye at the right edge: between two distances from its middle and two directions.
public struct Slice: Equatable { public var c: Spot, r0: Double, r1: Double, from: Double, to: Double
    public func has(_ p: Spot, grow g: Double = 0) -> Bool { let d = c.far(p); return d >= r0 - g && d <= r1 + g && abs(turn(p)) <= (to - from) / 2 + g / max(d, 1) }
    /// How far to one side of its middle a place lies, as an angle.
    public func turn(_ p: Spot) -> Double { let a = atan2(p.y - c.y, p.x - c.x) - (from + to) / 2; return atan2(sin(a), cos(a)) }
    public var mid: Spot { let a = (from + to) / 2, r = r0 == 0 ? r1 * 0.35 : (r0 + r1) / 2; return Spot(c.x + cos(a) * r, c.y + sin(a) * r) } }

/// The eye at the right edge. It rests small, opens into a dial when you look at it, and is shut while paused.
public struct Dial { public let size: CGSize, r: Double, c: Spot;  init(_ s: CGSize) { size = s; r = min(8, s.height * 0.45); c = Spot(s.width + 0.2, s.height / 2) }
    public var small: Double { r * 0.27 }; public var shut: Double { r * 0.42 }; public var pupil: Double { r * 0.31 }; public var inner: Double { r * 0.375 }; public var outer: Double { r * 0.825 }
    private func round(_ r: Double) -> CGRect { CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2).intersection(CGRect(origin: .zero, size: size)) }
    private func disc(_ id: String, _ name: String, _ r: Double) -> Pilot.Zone { Pilot.Zone(id: id, name: name, box: round(r), slice: Slice(c: c, r0: 0, r1: r, from: 0, to: 2 * .pi)) }
    func zones(open: Bool, paused: Bool) -> [Pilot.Zone] {
        if paused { return [disc("pause", "Start", shut)] }; if !open { return [disc("eye", "Controls", small)] }; let step = 42 * Double.pi / 180
        return [("up", "Scroll up"), ("type", "Type"), ("mac", "Mac keys"), ("down", "Scroll down")].enumerated().map { i, z in let a = .pi + (1.5 - Double(i)) * step, s = Slice(c: c, r0: inner, r1: outer, from: a - step / 2, to: a + step / 2)
            let m = s.mid; return Pilot.Zone(id: z.0, name: z.1, box: CGRect(x: m.x - 1.3, y: m.y - 1.3, width: 2.6, height: 2.6), slice: s) } + [disc("pause", "Pause", pupil)] }
}

public enum Page: String, CaseIterable { case letters, numbers, whole, smileys, mac
    public var name: String { switch self { case .letters: "Letters"; case .numbers: "Numbers and signs"; case .whole: "Whole keyboard"; case .smileys: "Smileys"; case .mac: "Mac keys" } }
    /// Without words to help, one exact key has to be found, so the head may steer here.
    public var exact: Bool { self != .letters } }

extension Pilot {
    static let marks: [String: String] = Dictionary(uniqueKeysWithValues: zip("`1234567890-=[]\\;',./", "~!@#$%^&*()_+{}|:\"<>?").map { (String($0), String($1)) })
    /// Every button of a page. `shift` is 0 off, 1 for one letter, 2 locked.
    static func keys(_ page: Page, _ size: CGSize, shift: Int, select: Bool) -> [Zone] {
        let w = Double(size.width), h = Double(size.height); var out: [Zone] = []
        func row(_ y: Double, _ high: Double, _ keys: [(String, String, Double)]) { let u = w / keys.reduce(0) { $0 + $1.2 }; var x = 0.0
            for (id, name, wide) in keys { let c = name.count == 1 && id == "key" ? Character(name) : nil, k = id == "space" ? 27 : c.flatMap { Words.letters.firstIndex(of: $0) }
                out.append(Zone(id: id == "space" ? "key" : id == "key" && k == nil ? "put" : id, name: name, box: CGRect(x: x * u, y: y, width: wide * u, height: high), letter: k)); x += wide } }
        func line(_ s: String) -> [(String, String, Double)] { s.split(separator: " ").map { ("key", String($0), 1) } }
        func signs(_ s: String) -> [(String, String, Double)] { s.split(separator: " ").map { ("put", String($0), 1) } }
        if page == .mac { let r = min(3, h / 5.6), y = h - r * 3; func m(_ l: [(String, String)]) -> [(String, String, Double)] { l.map { ($0.0, $0.1, 1) } }
            row(y, r, m([("mac:esc", "Esc"), ("mac:tab", "Tab"), ("mac:undo", "Undo"), ("mac:redo", "Redo"), ("mac:all", "Choose all"), ("mac:cut", "Cut"), ("mac:copy", "Copy"), ("mac:paste", "Paste")]))
            row(y + r, r, m([("mac:save", "Save"), ("mac:find", "Find"), ("mac:pageup", "Page up"), ("mac:home", "Line start"), ("mac:up", "Up"), ("mac:end", "Line end"), ("mac:pagedown", "Page down"), ("mac:delete", "Delete")]))
            row(y + 2 * r, r, m([("page:letters", "Letters"), ("select", select ? "Selecting" : "Select"), ("mac:space", "Space bar"), ("mac:left", "Left"), ("mac:down", "Down"), ("mac:right", "Right"), ("mac:return", "Return"), ("leave", "Close")])); return out }
        let whole = page == .whole, top = h * (whole ? 0.13 : 0.15), chip = h * (whole ? 0.14 : 0.17), n = whole ? 5.0 : 4.0, r = (h - top - chip) / n, y = top + chip
        for i in 0..<3 { out.append(Zone(id: "word\(i)", name: "", box: CGRect(x: Double(i) * w / 3, y: top, width: w / 3, height: chip))) }
        let more = [("letters", "ABC", 1.3)].map { ("page:" + $0.0, $0.1, $0.2) }
        switch page {
        case .letters: for (j, l) in ["q w e r t y u i o p", "a s d f g h j k l '", "z x c v b n m . , ?"].enumerated() { row(y + Double(j) * r, r, line(l)) }
            row(y + 3 * r, r, [("shift", "Shift", 1.2), ("page:numbers", "123", 1.2), ("space", "space", 2.8), ("delete", "Delete", 2.6), ("done", "Done", 2.2)])
        case .numbers: let rows: [String] = shift == 0 ? ["1 2 3 4 5 6 7 8 9 0", "@ # $ % & * + - = /", "( ) : ; ! ? ' \" , ."] : ["[ ] { } < > ^ _ | ~", "€ £ ₹ ¥ ° • × ÷ ± \\", "` « » ¿ ¡ § © ® ™ …"]
            for j in rows.indices { row(y + Double(j) * r, r, signs(rows[j])) }
            row(y + 3 * r, r, [("signs", shift == 0 ? "More signs" : "Numbers", 1.4)] + more + [("space", "space", 2.3), ("return", "New line", 1.5), ("delete", "Delete", 1.7), ("done", "Done", 1.8)])
        case .smileys: for (j, l) in ["😀 😂 😊 😍 😘 🤗 🤔 😴", "😢 😡 😱 🤒 👍 👎 👋 🙏", "❤️ 🎉 🔥 ⭐️ ☕️ 🍽️ 🏠 🚗"].enumerated() { row(y + Double(j) * r, r, signs(l)) }
            row(y + 3 * r, r, more + [("page:numbers", "123", 1.3), ("space", "space", 3), ("delete", "Delete", 2.2), ("done", "Done", 2.2)])
        default: func up(_ s: String) -> [(String, String, Double)] { s.split(separator: " ").map { k in let c = String(k); return shift > 0 && marks[c] != nil ? ("put", marks[c]!, 1) : ("key", c, 1) } }
            row(y, r, up("` 1 2 3 4 5 6 7 8 9 0 - =") + [("delete", "Delete", 2)]); row(y + r, r, [("clear", "Clear", 2)] + up("q w e r t y u i o p [ ] \\")); row(y + 2 * r, r, [("lock", "Caps lock", 2)] + up("a s d f g h j k l ; '") + [("return", "New line", 2)]); row(y + 3 * r, r, [("shift", "Shift", 2)] + up("z x c v b n m , . /") + [("done", "Done", 3)])
            row(y + 4 * r, r, [("page:letters", "Big keys", 2), ("page:smileys", "Smileys", 2), ("space", "space", 5), ("go:-2", "Start", 1), ("go:-1", "Back", 1), ("go:1", "On", 1), ("go:2", "End", 1), ("page:mac", "Mac keys", 2)]) }
        out.append(Zone(id: "more", name: "More", box: CGRect(x: w * 0.86, y: 0, width: w * 0.14, height: top))); return out
    }
}
