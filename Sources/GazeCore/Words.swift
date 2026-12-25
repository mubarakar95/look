// Works out the most likely message from the chance of every key, not just the nearest one. Same idea as the Mind Picture demo.
// A finished word that is not a word is put right when one real word is clearly meant. Delete brings back what was typed, and that word is then left alone.
import Foundation

public final class Words {
    public static let letters: [Character] = Array("abcdefghijklmnopqrstuvwxyz' .,?")
    static let stops = 27...30                                                             // space . , ?
    /// The word list as a tree, read once and shared.
    private struct Tree { var next: [[Int32]] = [[Int32](repeating: -1, count: 27)], mass: [Double] = [0], end: [Double] = [0], list: [String] = [], rank: [String: Int] = [:], codes: [[UInt8]] = [], bags: [UInt32] = []
        mutating func grow(_ w: String, _ v: Double) { var n = 0; mass[0] += v
            for c in w { guard let k = Words.letters.firstIndex(of: c), k < 27 else { break }; if next[n][k] < 0 { next[n][k] = Int32(next.count); next.append([Int32](repeating: -1, count: 27)); mass.append(0); end.append(0) }; n = Int(next[n][k]); mass[n] += v }
            end[n] += v } }
    /// Everyday words that were missing from the list, common ones first, then places and new words.
    private static let extra: [(Double, [String])] = [(400, "men women met paid ate sat began dry fed dropped mr mrs dr ms english"), (1500, "january february april june july august september october november december online website download grandma grandpa favourite centre neighbour neighbours dug hid woken cookie pasta jam yogurt mango melon biscuit carer invoice emailed texted madam metre litre kilo kilometre ventilator catheter physio india america england france germany spain italy china japan london paris french german spanish chinese crept wept rung bled lain dreamt knelt shone swam swum ridden wove"), (3000, "dubai emirates whatsapp google youtube netflix uber arabic malayalam hindi urdu tamil quran ramadan eid iphone ipad macbook wifi laptop chatgpt linkedin instagram kerala abu dhabi sharjah riyadh doha qatar kuwait oman")].map { ($0, $1.split(separator: " ").map(String.init)) }
    /// Never offered, and nothing is ever changed into one of these. Someone who wants one can still spell it out.
    private static let crude = ["fuck", "shit", "cunt", "bitch", "whore", "slut", "nigg", "fagg", "bastard", "penis", "vagina", "porn", "dildo", "wank", "asshole", "pussy"], crudeWords: Set<String> = ["ass", "asses", "dick", "dicks", "cock", "cocks", "tits", "anal", "anus", "arse", "sex", "sexy", "rape", "raped", "rapist", "cum", "fag", "tit", "boob", "boobs", "piss", "pissed", "damn", "crap", "homo", "nude", "semen", "horny"]
    static func rude(_ w: String) -> Bool { crudeWords.contains(w) || crude.contains { w.contains($0) } }
    private static let tree: Tree = { var t = Tree()
        t.list = ((Bundle.main.url(forResource: "words", withExtension: "txt") ?? Bundle.module.url(forResource: "words", withExtension: "txt")).flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "").split(separator: "\n").map(String.init)
        for (i, w) in t.list.enumerated() { t.grow(w, 1 / Double(i + 12)); if t.rank[w] == nil { t.rank[w] = i } }; for (r, l) in extra { let new = l.filter { t.rank[$0] == nil }; for w in new { t.rank[w] = Int(r); t.grow(w, 1 / r) }; t.list.insert(contentsOf: new, at: min(Int(r), t.list.count)) }
        t.codes = t.list.map { $0.compactMap { c in Words.letters.firstIndex(of: c).map(UInt8.init) } }; t.bags = t.codes.map(Words.bag); return t }()
    private var tree = Words.tree, mine: Set<String> = [], pairs: [String: [String]] = [:]
    struct Way { var text: [UInt8], node: Int32, p: Double }
    struct State { var head = "", ways = [Way(text: [], node: 0, p: 0)], caps: Set<Int> = [], tail = "", fix: (from: String, to: String)?, moved = false }
    private var steps = [State()], shown: [String]?
    private var now: State { steps.last! }
    private static let flat = log(1 / Double(letters.count))

    public init() {}
    public var count: Int { tree.list.count }
    private func chance(_ node: Int32, _ k: Int) -> Double {
        guard node >= 0 else { return Self.flat }; let n = Int(node)
        if n == 0 && Self.stops.contains(k) { return log(0.003) }
        let share = Self.stops.contains(k) ? tree.end[n] / tree.mass[n] * (k == 27 ? 0.9 : 0.03) : { let c = tree.next[n][k]; return c < 0 ? 0 : tree.mass[Int(c)] / tree.mass[n] }()
        return log(0.93 * share + 0.07 / Double(Self.letters.count))
    }
    private func add(_ s: State) { steps.append(s); shown = nil; if steps.count > 400 { steps.removeFirst(100) } }

    /// Add one key press: the chance of each letter. A key that was certainly meant is taken as it is.
    public func press(_ chances: [Double], capital: Bool = false) {
        let exact = chances.firstIndex { $0 > 0.99 }; var all: [Way] = [], s = now; for w in exact == nil ? s.ways : [s.ways[0]] { for k in Self.letters.indices where exact == nil ? chances[k] > 1e-7 : k == exact { all.append(Way(text: w.text + [UInt8(k)], node: Self.stops.contains(k) ? 0 : w.node < 0 ? -1 : tree.next[Int(w.node)][k], p: w.p + log(chances[k]) + chance(w.node, k))) } }
        guard !all.isEmpty else { return }; all.sort { $0.p > $1.p }; s.ways = Array(all.prefix(140)); s.fix = nil; s.moved = false; if capital { s.caps.insert(s.ways[0].text.count - 1) }
        if let l = s.ways[0].text.last, Self.stops.contains(Int(l)) { mend(&s); note(s) }; freeze(&s); add(s)
    }
    /// Any other character: a number, a sign, a smiley, a new line.
    public func put(_ c: String) { var s = now; mend(&s); s.head = front(s) + c; s.ways = [Way(text: [], node: 0, p: 0)]; s.caps = []; s.moved = false; add(s) }
    /// Words further back than the last one stay as they are: nothing you have already read changes behind your back.
    private func freeze(_ s: inout State) {
        let t = s.ways[0].text, at = t.indices.filter { Self.stops.contains(Int(t[$0])) }; guard at.count > 1 else { return }; let n = at[at.count - 2] + 1, top = Array(t[..<n])
        s.head += spell(top, s.caps); s.caps = Set(s.caps.filter { $0 >= n }.map { $0 - n }); s.ways = s.ways.filter { $0.text.starts(with: top) }.map { Way(text: Array($0.text[n...]), node: $0.node, p: $0.p) }
    }
    private func spell(_ t: [UInt8], _ caps: Set<Int>) -> String { String(t.enumerated().map { let c = Self.letters[Int($1)]; return caps.contains($0) ? Character(c.uppercased()) : c }) }
    private func front(_ s: State) -> String { s.head + spell(s.ways[0].text, s.caps) }
    /// Where a text can be split so that its last word can still be worked on.
    private func open(_ text: String) -> State { var s = State(); var part: [UInt8] = [], caps: Set<Int> = [], rest = text[...]
        while let c = rest.last, let k = Self.letters.firstIndex(of: Character(c.lowercased())), k < 27 { part.insert(UInt8(k), at: 0); if c.isUppercase { caps = Set(caps.map { $0 + 1 } + [0]) } else { caps = Set(caps.map { $0 + 1 }) }; rest.removeLast() }
        var n: Int32 = 0; for k in part { n = n < 0 ? -1 : tree.next[Int(n)][Int(k)] }; s.head = String(rest); s.ways = [Way(text: part, node: n, p: 0)]; s.caps = caps; return s }
    /// Settle on this text and go on from there.
    public func settle(_ text: String) { var s = open(text); s.tail = now.tail; add(s) }

    /// Delete. Right after a word was put right, it brings back what was typed instead.
    public func undo() {
        let s = now; if s.fix != nil { return restore() }
        if s.moved { var t = front(s); guard !t.isEmpty else { return }; t.removeLast(); var o = open(t); o.tail = s.tail; o.moved = true; add(o) } else if steps.count > 1 { steps.removeLast(); shown = nil; steps[steps.count - 1].fix = nil }
    }
    private func restore() { guard let f = now.fix else { return }; learn(f.from.lowercased()); var t = front(now), end = ""; while let c = t.last, !c.isLetter { end = String(c) + end; t.removeLast() }; guard t.hasSuffix(f.to) else { return }; t.removeLast(f.to.count); var s = open(t + f.from + end); s.tail = now.tail; steps.removeLast(); add(s) }
    public func clear(keep: Bool = false) { if keep { add(State()) } else { steps = [State()]; shown = nil } }
    /// Move the place where typing goes. -1 is one letter back, 1 one forward, -2 the start and 2 the end.
    public func move(_ way: Int) { let s = now; var a = front(s), b = s.tail
        switch way { case -1: if let c = a.popLast() { b = String(c) + b }; case 1: if let c = b.first { a.append(c); b.removeFirst() }; case -2: b = a + b; a = ""; default: a += b; b = "" }; var o = open(a); o.tail = b; o.moved = true; add(o) }
    public var text: String { front(now) + now.tail }
    /// What stands before the place where typing goes, and after it.
    public var before: String { front(now) }; public var after: String { now.tail }
    /// The word that was just put right.
    public var fixed: (from: String, to: String)? { now.fix }

    // ---- putting words right ----
    private static func bag(_ w: [UInt8]) -> UInt32 { w.reduce(0) { $0 | 1 << UInt32($1) } }
    private static let near: [[Double]] = { var at: [Character: (Double, Double)] = [:]; for (y, (row, x0)) in [("qwertyuiop", 0.0), ("asdfghjkl'", 0.25), ("zxcvbnm", 0.75)].enumerated() { for (x, c) in row.enumerated() { at[c] = (Double(x) + x0, Double(y)) } }
        return (0..<27).map { a in (0..<27).map { b in if a == b { return 0 }; let p = at[letters[a]]!, q = at[letters[b]]!, d = hypot(p.0 - q.0, p.1 - q.1), vowels = "aeiou"; return d < 1.3 ? 0.85 : vowels.contains(letters[a]) && vowels.contains(letters[b]) ? 0.95 : 1.7 } } }()
    /// How far a typed word is from a real one: neighbouring keys, swapped, missing and doubled letters cost little. With `open`, the real word may go on.
    static func far(_ a: [UInt8], _ b: [UInt8], limit: Double, open: Bool = false) -> Double {
        let n = a.count, m = b.count; if n == 0 { return 9 }; var p2 = [Double](), was = 0.0, p = [Double](repeating: 0, count: m + 1), best = 9.0; for j in 0..<m { p[j + 1] = p[j] + (b[j] == 26 ? 0.25 : j > 0 && b[j] == b[j - 1] ? 0.45 : j == 0 ? 1.5 : 0.9) }
        for i in 0..<n { var r = [Double](repeating: 0, count: m + 1); r[0] = p[0] + 1.3; var low = r[0]
            for j in 0..<m { let sub = p[j] + near[Int(a[i])][Int(b[j])] * (i == 0 && j == 0 && a[i] != b[j] ? 1.35 : 1), extra = p[j + 1] + (a[i] == b[j] ? 0.6 : 0.95), gone = r[j] + (b[j] == 26 ? 0.25 : j > 0 && b[j] == b[j - 1] ? 0.45 : 0.9); var v = min(sub, extra, gone); if i > 0, j > 0, a[i] == b[j - 1], a[i - 1] == b[j], a[i] != a[i - 1] { v = min(v, p2[j - 1] + 0.75) }; r[j + 1] = v; low = min(low, v) }
            if low > limit, was + 0.75 > limit { return 9 }; was = low; p2 = p; p = r }
        best = p[m]; if open { best = p.min()! }; return best }
    /// Left out apostrophes, also where the word without one exists.
    private static let short: [String: String] = Dictionary(uniqueKeysWithValues: "don't can't won't didn't doesn't isn't wasn't aren't weren't couldn't wouldn't shouldn't haven't hasn't hadn't i'm i've you're you've they're they've that's what's there's he's she's it'll you'll".split(separator: " ").map { ($0.replacingOccurrences(of: "'", with: ""), String($0)) })
    /// First names, from the list every Mac carries. They are only left alone, never offered.
    private static let names: Set<String> = Set(((try? String(contentsOfFile: "/usr/share/dict/propernames", encoding: .utf8)) ?? "").split(separator: "\n").map { $0.lowercased() })
    public func known(_ w: String) -> Bool { tree.rank[w] != nil || Self.names.contains(w) || mine.contains(w) || (w.hasSuffix("'s") && tree.rank[String(w.dropLast(2))] != nil) }
    private func close(_ w: [UInt8], limit: Double, open: Bool, top: Int) -> [(String, Double)] { let bag = Self.bag(w), n = w.count; var out: [(String, Double)] = []
        for i in 0..<min(top, tree.list.count) { let c = tree.codes[i]; guard open ? c.count >= n - 1 : abs(c.count - n) <= 2, (bag & ~tree.bags[i]).nonzeroBitCount <= 2, open || (tree.bags[i] & ~bag).nonzeroBitCount <= 2 else { continue }
            let d = Self.far(w, c, limit: limit, open: open); if d <= limit, !Self.rude(tree.list[i]) { out.append((tree.list[i], 1 / Double(i + 12) * exp(-4.6 * d) * (open && c.count > n ? pow(0.8, Double(c.count - n)) : 1))) } }
        return out.sorted { $0.1 > $1.1 } }
    /// The real word that was clearly meant, or nothing. Short words and near ties are left alone, and so is anything with a capital, which is probably a name.
    public func meant(_ w: String) -> String? {
        guard w.count > 1, w == w.lowercased(), !mine.contains(w) else { return nil }; if let s = Self.short[w] { return s }; guard w.count > 2, !known(w) else { return nil }; let c = w.compactMap { k in Self.letters.firstIndex(of: k).map(UInt8.init) }; guard c.count == w.count else { return nil }
        let all = close(c, limit: w.count < 4 ? 0.8 : w.count < 7 ? 1 : 1.75, open: false, top: w.count < 4 ? 600 : w.count < 5 ? 2500 : tree.list.count); guard let a = all.first else { return nil }; let sum = all.reduce(0) { $0 + $1.1 }; return a.1 / sum > 0.6 ? a.0 : nil }
    private func mend(_ s: inout State) {
        var t = s.ways[0].text, end: [UInt8] = []; while let l = t.last, Self.stops.contains(Int(l)) { end.insert(l, at: 0); t.removeLast() }; let from = (t.lastIndex { Self.stops.contains(Int($0)) } ?? -1) + 1, part = Array(t[from...]); if from == 0, let c = s.head.last, !c.isWhitespace, !"([\"-/".contains(c) { return }      // part of an address or a number
        guard !part.isEmpty, !(from..<t.count).contains(where: s.caps.contains) else { return }; let w = spell(part, []); guard let r = meant(w) else { return }
        let new = Array(t[..<from]) + r.compactMap { k in Self.letters.firstIndex(of: k).map(UInt8.init) } + end; s.ways = [Way(text: new, node: 0, p: 0)]; s.caps = s.caps.filter { $0 < from }; s.fix = (w, r) }

    // ---- what comes next ----
    /// Remember a word the person insisted on, until Look closes. Nothing is written down.
    public func learn(_ w: String) { let w = w.lowercased(); guard w.count > 1, w.allSatisfy({ Self.letters.firstIndex(of: $0).map { $0 < 27 } ?? false }), !known(w) else { return }; mine.insert(w); tree.grow(w, 1 / 60); tree.rank[w] = 48; tree.list.insert(w, at: 48); let c = w.compactMap { Self.letters.firstIndex(of: $0).map(UInt8.init) }; tree.codes.insert(c, at: 48); tree.bags.insert(Self.bag(c), at: 48); endings = [:] }
    private static func split(_ t: String) -> [String] { t.lowercased().split { !($0.isLetter || $0 == "'") }.map(String.init) }
    private func note(_ s: State) { let w = Self.split(front(s)).suffix(2); guard w.count == 2, known(w.last!) else { return }; var l = pairs[w.first!] ?? []; l.removeAll { $0 == w.last! }; l.insert(w.last!, at: 0); pairs[w.first!] = Array(l.prefix(3)) }
    private static let after: [String: [String]] = { var o: [String: [String]] = [:]; for l in """
        i: am want need|am: not going here|i'm: not going sorry|you: are can have|he: is was said|she: is was said|we: are can need|they: are were have|it: is was will|is: not the it|are: you not we|was: not a the|thank: you|thanks: for a|please: call help come|can: you i we|could: you i we|would: you like be|will: you be not|do: you not it|did: you not it|don't: know want have|want: to a some|need: to help a|have: a to you|has: been a to|like: to a this|love: you it this|the: door light phone|a: little lot good|to: the go be|in: the a my|on: the my it|at: the home work|of: the my it|for: the you me|with: me you the|my: phone back family name sister brother mother father wife husband friend doctor house head|thank you: for so very|hello: how i my|good morning: how i |your: phone name help|go: to home out|going: to home out|come: here back in|call: me my the|turn: off on it|open: the my it|close: the my it|good: morning night idea|how: are is much|what: is time are|where: is are did|when: is are will|who: is are was|why: is are did|not: feeling sure now|feeling: better good cold|very: much good tired|see: you it the|let: me us it|tell: me him her|me: a the know|help: me with you|some: water food help|more: water time please|water: please|be: there back home|right: now here|this: is one morning|that: is was it|there: is are|and: i the then|but: i it not|if: you i it|so: i much it|too: loud cold hot|yes: please i|no: thank i|so: much i|much: better|time: is to|tomorrow: morning|this: is morning|last: night week|next: week time
        """.split(separator: "|") { let p = l.split(separator: ":"); if p.count == 2 { o[p[0].trimmingCharacters(in: .whitespacesAndNewlines)] = p[1].split(separator: " ").map(String.init) } }; return o }()
    /// Up to three words: endings for the word being typed, weighing every reading of the keys, or what often comes next.
    public func offers() -> [String] { if let shown { return shown }; let o = work(); shown = o; return o }
    private func work() -> [String] {
        let s = now, text = front(s); if let f = s.fix { return [f.from] + next(text).prefix(2) }
        guard let l = s.ways[0].text.last, !Self.stops.contains(Int(l)) else { return text.isEmpty || !(text.last!.isLetter || text.last!.isNumber) ? next(text) : [] }
        var best: [String: Double] = [:]; let top = s.ways[0].p, typed = Self.split(text).last ?? ""
        for w in s.ways.prefix(60) where w.node > 0 { let p = exp(w.p - top), part = String(w.text.reversed().prefix { !Self.stops.contains(Int($0)) }.reversed().map { Self.letters[Int($0)] })
            for (word, v) in ending(part) { best[word, default: 0] += p * v / tree.mass[Int(w.node)] } }
        if let b = Self.split(text).dropLast().last { for x in (Self.after[b] ?? []) + (pairs[b] ?? []) { if let v = best[x] { best[x] = v * 6 } } }      // the word before says a lot
        var out = best.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key); let own = typed.count > 1 && (!known(typed) || meant(typed) != nil)
        if let m = own && (out.isEmpty || Self.short[typed] != nil || typed.count > 3) ? meant(typed) : nil { out.removeAll { $0 == m }; out.insert(m, at: 0) }
        if out.count < 3, own { for (w, _) in close(typed.compactMap { Self.letters.firstIndex(of: $0).map(UInt8.init) }, limit: 0.95, open: true, top: 9000).prefix(4) where !out.contains(w) { out.append(w) } }
        if own, ending(typed).isEmpty, !Self.rude(typed) { out = Array(out.prefix(2)) + [typed] }; return Array(out.prefix(3))
    }
    private func next(_ text: String) -> [String] { if let l = text.last, !l.isWhitespace, text.split(whereSeparator: \.isWhitespace).last?.contains(where: { "@/_\\".contains($0) }) == true { return [] }; let t = text.trimmingCharacters(in: .whitespaces); guard let c = t.last, !".?!\n".contains(c), let w = Self.split(t).last else { return ["i", "please", "hello"] }; guard c.isLetter else { return ["and", "but", "i"] }; let two = Self.split(t).suffix(2).joined(separator: " "); var o = pairs[w] ?? []; for x in (Self.after[two] ?? Self.after[w] ?? ["and", "to", "the"]) where !o.contains(x) { o.append(x) }; return Array(o.prefix(3)) }
    private var endings: [String: [(String, Double)]] = [:]
    private func ending(_ part: String) -> [(String, Double)] { if let e = endings[part] { return e }; var e: [(String, Double)] = []; for (i, w) in tree.list.enumerated() where w.hasPrefix(part) && w.count > part.count - 1 && !Self.rude(w) { e.append((w, 1 / Double(i + 12))); if e.count == 6 { break } }; endings[part] = e; return e }
    public func take(_ word: String) {
        if now.fix?.from == word { return restore() }; var t = front(now), big = false; while let c = t.last, let k = Self.letters.firstIndex(of: Character(c.lowercased())), k < 27 { big = c.isUppercase; t.removeLast() }
        learn(word); if let c = t.last, c.isLetter || c.isNumber { t += " " }; var s = open(t + (big ? word.prefix(1).uppercased() + word.dropFirst() : word) + " "); s.tail = now.tail; note(s); add(s) }
}
