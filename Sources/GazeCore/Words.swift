// Works out the most likely message from the chance of every key, not just the nearest one. Same idea as the Mind Picture demo.
import Foundation

public final class Words {
    public static let letters: [Character] = Array("abcdefghijklmnopqrstuvwxyz' .,?")
    static let stops = 27...30                                                             // space . , ?
    /// The word list as a tree, read once and shared.
    private struct Tree { var next: [[Int32]] = [[Int32](repeating: -1, count: 27)], mass: [Double] = [0], end: [Double] = [0], list: [String] = [] }
    private static let tree: Tree = { var t = Tree()
        t.list = ((Bundle.main.url(forResource: "words", withExtension: "txt") ?? Bundle.module.url(forResource: "words", withExtension: "txt")).flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "").split(separator: "\n").map(String.init)
        for (i, w) in t.list.enumerated() { let v = 1 / Double(i + 12); var n = 0; t.mass[0] += v
            for c in w { guard let k = letters.firstIndex(of: c), k < 27 else { break }; if t.next[n][k] < 0 { t.next[n][k] = Int32(t.next.count); t.next.append([Int32](repeating: -1, count: 27)); t.mass.append(0); t.end.append(0) }; n = Int(t.next[n][k]); t.mass[n] += v }
            t.end[n] += v }; return t }()
    private let next = tree.next, mass = tree.mass, end = tree.end, list = tree.list
    struct Way { var text: [UInt8], node: Int32, p: Double }
    private var steps: [[Way]] = [[Way(text: [], node: 0, p: 0)]]
    private static let flat = log(1 / Double(letters.count))

    public init() {}
    public var count: Int { list.count }
    private func chance(_ node: Int32, _ k: Int) -> Double {
        guard node >= 0 else { return Self.flat }; let n = Int(node)
        if n == 0 && Self.stops.contains(k) { return log(0.003) }
        let share = Self.stops.contains(k) ? end[n] / mass[n] * (k == 27 ? 0.9 : 0.03) : { let c = next[n][k]; return c < 0 ? 0 : mass[Int(c)] / mass[n] }()
        return log(0.93 * share + 0.07 / Double(Self.letters.count))
    }
    /// Add one key press: the chance of each letter.
    public func press(_ chances: [Double]) {
        var all: [Way] = []; for w in steps.last! { for k in Self.letters.indices where chances[k] > 1e-7 { all.append(Way(text: w.text + [UInt8(k)], node: Self.stops.contains(k) ? 0 : w.node < 0 ? -1 : next[Int(w.node)][k], p: w.p + log(chances[k]) + chance(w.node, k))) } }
        guard !all.isEmpty else { return }; all.sort { $0.p > $1.p }; steps.append(Array(all.prefix(140)))
    }
    /// Settle on this text and go on from there.
    public func settle(_ text: String) { let t = text.lowercased().compactMap { c in Self.letters.firstIndex(of: c).map(UInt8.init) }; var n: Int32 = 0; for k in t { n = Self.stops.contains(Int(k)) ? 0 : n < 0 ? -1 : next[Int(n)][Int(k)] }; steps.append([Way(text: t, node: n, p: 0)]) }
    public func undo() { if steps.count > 1 { steps.removeLast() } }
    public func clear() { steps = [steps[0]] }
    public var text: String { String(steps.last![0].text.map { Self.letters[Int($0)] }) }
    /// Up to three words that fit what was typed so far, weighing every reading of the keys.
    public func offers() -> [String] {
        var best: [String: Double] = [:]; let ways = steps.last!; guard ways[0].text.last.map({ !Self.stops.contains(Int($0)) }) ?? false else { return [] }
        let top = ways[0].p
        for w in ways.prefix(60) where w.node > 0 { let p = exp(w.p - top), part = String(w.text.reversed().prefix { !Self.stops.contains(Int($0)) }.reversed().map { Self.letters[Int($0)] })
            for (word, v) in ending(part) { best[word, default: 0] += p * v / mass[Int(w.node)] } }
        return best.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3).map(\.key)
    }
    private var endings: [String: [(String, Double)]] = [:]
    private func ending(_ part: String) -> [(String, Double)] { if let e = endings[part] { return e }; var e: [(String, Double)] = []; for (i, w) in list.enumerated() where w.hasPrefix(part) { e.append((w, 1 / Double(i + 12))); if e.count == 6 { break } }; endings[part] = e; return e }
    public func take(_ word: String) { var t = text; while let c = t.last, let k = Self.letters.firstIndex(of: c), !Self.stops.contains(k) { t.removeLast() }; settle(t + word + " ") }
}
