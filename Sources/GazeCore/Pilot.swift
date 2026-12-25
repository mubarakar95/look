// Decides what a fuzzy gaze means. Pure logic: no camera, no screen, so it can be tested with made-up eyes.
// A webcam misses by 2 to 3 cm, which is bigger than most buttons. So it never trusts one point: it weighs nearby targets, and when several fit it shows them again as big cards.
import CoreGraphics
import Foundation

public struct Target: Equatable { public var id: Int, name: String, box: CGRect, prior: Double
    public init(id: Int, name: String, box: CGRect, prior: Double = 1) { self.id = id; self.name = name; self.box = box; self.prior = prior }
    public func far(_ p: Spot) -> Double { hypot(max(box.minX - p.x, 0, p.x - box.maxX), max(box.minY - p.y, 0, p.y - box.maxY)) } }

public enum Act: Equatable { case press(Target), insert(String), scroll(Int), speak(String), paused(Bool), key(String) }

/// Notices when the eyes rest on one place.
public struct Rest { public var seconds: Double, reach: Double; var start = 0.0, sum = Spot(0, 0), n = 0.0, done = false;  public private(set) var share = 0.0
    public init(seconds: Double, reach: Double) { self.seconds = seconds; self.reach = reach }
    public var place: Spot { n > 0 ? Spot(sum.x / n, sum.y / n) : Spot(-99, -99) }
    public mutating func clear() { n = 0; share = 0; done = false }
    /// Returns the average place once, when the rest is long enough. Staying on repeats after a longer wait.
    public mutating func add(_ p: Spot, _ t: Double) -> Spot? {
        if n == 0 || place.far(p) > reach { start = t; sum = p; n = 1; share = 0; done = false; return nil }
        if t - start > 0.25 || n < 3 { sum.x += p.x; sum.y += p.y; n += 1 } else { sum = Spot(place.x * 0.5 + p.x * 0.5, place.y * 0.5 + p.y * 0.5); n = 1 }
        share = min(1, (t - start) / (done ? seconds * 1.6 : seconds)); guard share >= 1 else { return nil }
        let at = place; start = t; sum = at; n = 1; share = 0; done = true; return at
    }
}

/// The eyes get near a small button, then a small turn of the head goes the rest of the way. Once the head is steering, the shaky gaze is left out until the eyes clearly go somewhere else.
public struct Steer { public static let gain = 4.5      // centimetres on the screen for each centimetre the nose moves
    var head: Spot?, slow = Spot(0, 0), look = Spot(-99, -99), from = Spot(0, 0), since = 0.0, eye = Spot(-99, -99), away: Double?;  public private(set) var on = false
    public init() {}
    mutating func clear() { on = false; look = Spot(-99, -99); away = nil }
    /// `gaze` is the newest gaze, `calm` its average while the eyes rest. Returns where the crosshair belongs.
    mutating func add(gaze: Spot, calm: Spot, nose: Spot, _ t: Double, miss: Double, size: CGSize) -> Spot {
        let h = head.map { Spot($0.x + (nose.x - $0.x) * 0.35, $0.y + (nose.y - $0.y) * 0.35) } ?? nose; slow = head == nil ? h : Spot(slow.x + (h.x - slow.x) * 0.15, slow.y + (h.y - slow.y) * 0.15); head = h; let far = max(4, miss * 2.6)
        if on { eye = Spot(eye.x + (gaze.x - eye.x) * 0.3, eye.y + (gaze.y - eye.y) * 0.3)
            if eye.far(look) > far { if away == nil { away = t }; if t - away! > 0.15 { clear(); return calm } } else { away = nil }
            var dx = (h.x - from.x) * Self.gain, dy = (h.y - from.y) * Self.gain; let d = hypot(dx, dy); if d > far { dx *= far / d; dy *= far / d; from = Spot(h.x - dx / Self.gain, h.y - dy / Self.gain) }      // at the end of its reach, turning back works at once
            return Spot(min(max(look.x + dx, 0), size.width), min(max(look.y + dy, 0), size.height)) }
        // one odd reading is not a look somewhere else: it has to stay there for a moment
        if calm.far(look) > 1.2 { if look.x > -50 { if away == nil { away = t }; if t - away! < 0.12 { return look } }; away = nil; from = h; since = t } else { away = nil }; look = calm; if t - since < 0.3 || (t - since < 1 && h.far(slow) > 0.12) { from = h; return calm }      // looking somewhere new usually turns the head too, and that is not steering
        from = Spot(from.x + (h.x - from.x) * 0.01, from.y + (h.y - from.y) * 0.01); let d = h.far(from); if d > 0.22 { on = true; away = nil; eye = calm; from = Spot(from.x + (h.x - from.x) * 0.22 / d, from.y + (h.y - from.y) * 0.22 / d) }
        return calm
    }
}

public final class Pilot {
    public enum Mode: Equatable { case point, cards([Target]), sure(Target), type, finish, pages }
    public struct Zone { public var id: String, name: String, box: CGRect, letter: Int? = nil, slice: Slice? = nil
        public var mid: Spot { slice?.mid ?? Spot(box.midX, box.midY) }
        public func has(_ p: Spot, grow g: Double = 0) -> Bool { slice?.has(p, grow: g) ?? box.insetBy(dx: -g, dy: -g).contains(CGPoint(x: p.x, y: p.y)) } }
    /// The eye at the right edge and whether it is open. Looking at it opens it, looking away shuts it again.
    public let dial: Dial; public private(set) var dialOpen = false; private var came: Double?, went: Double?, armed = false, doubt = ""
    /// Which page of the keyboard is up, and its Shift (0 off, 1 for one letter, 2 locked).
    public private(set) var page = Page.letters, shift = 0, select = false; private var fine = Rest(seconds: 0.8, reach: 0.7)
    /// How far the current rest has come. Pausing takes two rests, because opening the eye already lands you on it.
    public var share: Double { let steady = steer.on && (mode == .type || dialOpen); let rest = steady ? fine : self.rest; if mode == .type { return rest.share }; guard mode == .point, !paused, dialOpen, dial.c.far(place) < dial.pupil else { return rest.share }; return armed ? 0.4 + 0.6 * rest.share : 0.4 * rest.share }
    /// Off: on the normal screen, resting the eyes does nothing except on the strip, so reading never presses a link.
    public var restPresses = false
    /// Small turns of the head fine-tune the crosshair. Off for people who can't or don't want to move their head.
    public var steers = true; public private(set) var steer = Steer()
    /// Where the crosshair is: the resting gaze, or where the head has steered it.
    public private(set) var place = Spot(-99, -99)
    public private(set) var mode = Mode.point, paused = false, zones: [Zone] = [], caught: Target?, note = "", gaze = Spot(-99, -99)
    public let words = Words(); public var miss: Double
    /// The buttons on the screen now. A caught one stays caught when the list is read again.
    public var targets: [Target] = [] { didSet { guard let c = caught else { return }; caught = targets.filter { $0.name == c.name && $0.far(Spot(c.box.midX, c.box.midY)) < 0.5 }.min { abs($0.box.midX - c.box.midX) + abs($0.box.midY - c.box.midY) < abs($1.box.midX - c.box.midX) + abs($1.box.midY - c.box.midY) } } }
    private var since = 0.0, rival: (Int, Double)?, trail: [(t: Double, target: Target?, at: Spot, held: Double)] = []
    public let size: CGSize; public var rest: Rest; private var others: [Target] = []
    /// What was learned from the person's own choices. Turn `learns` off to compare.
    public var lessons = Lessons(), learns = true; private var marks: [(Int, Spot)] = [], asked: Spot?, recent: [(Double, Spot)] = [], now = 0.0, first: Double
    static let grave = ["delete", "remove", "send", "buy", "pay", "order", "submit", "erase", "empty", "discard", "quit", "close", "sign out", "log out", "shut down", "restart", "don't save", "purchase", "checkout", "post", "publish", "transfer"]

    /// Sizes are in centimetres from the top left of the screen. `miss` is how far off this person's gaze usually is.
    public init(size: CGSize, miss: Double, dwell: Double = 0.9) { self.size = size; dial = Dial(size); self.miss = max(0.6, miss); first = max(0.6, miss); rest = Rest(seconds: dwell, reach: max(1.5, miss * 0.9)); go(.point) }
    var sd: Double { miss / 1.2533 }

    public func go(_ m: Mode) {
        mode = m; caught = nil; rival = nil; trail = []; rest.clear(); steer.clear(); fine.clear(); dialOpen = false; came = nil; went = nil; armed = false; let w = size.width, h = size.height; zones = []
        switch m {
        case .point: zones = dial.zones(open: false, paused: paused)
        case .pages: for (i, g) in Page.allCases.enumerated() { zones.append(Zone(id: "page:" + g.rawValue, name: g.name, box: card(i))) }; zones.append(Zone(id: "back", name: "Go back", box: card(5)))
        case .finish: for (i, z) in [("insert", "Put it in"), ("speak", "Speak it"), ("keep", "Keep typing"), ("clear", "Start over"), ("leave", "Close")].enumerated() { zones.append(Zone(id: z.0, name: z.1, box: card(i))) }
        case .cards(let list):
            for i in 0..<6 { let b = card(i); if i == 5 { zones.append(Zone(id: "back", name: "None of these", box: b)) } else if i < list.count { zones.append(Zone(id: "card\(i)", name: list[i].name, box: b)) } }
        case .sure(let t): zones = [Zone(id: "yes", name: "Yes: \(t.name)", box: CGRect(x: w * 0.04, y: h * 0.18, width: w * 0.36, height: h * 0.72)), Zone(id: "back", name: "No, go back", box: CGRect(x: w * 0.6, y: h * 0.18, width: w * 0.36, height: h * 0.72))]
        case .type: zones = Self.keys(page, size, shift: shift, select: select); offers()
        }
    }
    /// One of six large cards.
    private func card(_ i: Int) -> CGRect { let gap = 0.6, w = (size.width - gap * 4) / 3, h = (size.height - 1.6 - gap * 3) / 2; return CGRect(x: gap + Double(i % 3) * (w + gap), y: 1.6 + gap + Double(i / 3) * (h + gap), width: w, height: h) }
    private func lay() { zones = Self.keys(page, size, shift: shift, select: select); offers() }
    /// Capitals now: Shift is on, or a sentence begins here.
    public var capitals: Bool { if shift > 0 { return true }; let t = words.before.trimmingCharacters(in: .whitespaces); return page != .numbers && (t.isEmpty || ".?!\n".contains(t.last!)) && words.before.last?.isLetter != true }
    public func wake() { paused = false }
    /// Opens the eye when somebody looks at it for a moment, and shuts it when they look away.
    public func near(_ p: Spot, _ t: Double) { guard mode == .point, !paused else { return }; let d = dial.c.far(p)
        if !dialOpen { guard d < dial.small + max(0.5, miss * 0.4) else { came = nil; return }; if came == nil { came = t }; if t - came! > 0.3 { spread(true) } }
        else { if d > dial.pupil + 0.4 { armed = false }; guard d > dial.r + 0.7 else { went = nil; return }; if went == nil { went = t }; if t - went! > 0.4 { spread(false) } } }
    private func spread(_ on: Bool) { doubt = ""; dialOpen = on; came = nil; went = nil; armed = false; zones = dial.zones(open: on, paused: false); rest.clear(); steer.clear(); caught = nil; rival = nil }
    /// The piece of the open eye that a place belongs to. There are no gaps between them.
    private func piece(_ p: Spot) -> Zone? { let d = dial.c.far(p); if paused { return d < dial.shut + 0.2 ? zones.first : nil }; guard dialOpen else { return d < dial.small ? zones.first : nil }; guard d < dial.r + 0.4 else { return nil }
        if d < (dial.pupil + dial.inner) / 2 { return zones.last }; return zones.dropLast().min { abs($0.slice!.turn(p)) < abs($1.slice!.turn(p)) } }
    private func offers() { guard page != .mac else { return }; let o = words.offers(); for i in 0..<3 { zones[i].name = i < o.count ? o[i] : "" } }

    func weigh(_ p: Spot, _ boxes: [(CGRect, Double)]) -> [Double] { let v = boxes.map { b in b.1 * exp(-pow(Target(id: 0, name: "", box: b.0).far(p), 2) / (2 * sd * sd)) }, s = v.reduce(0, +); return s > 0 ? v.map { $0 / s } : v }

    /// Give it the newest gaze; it returns what to do, usually nothing.
    public func add(_ raw: Spot, _ t: Double, nose: Spot? = nil) -> [Act] {
        let s = lessons.shift(raw), p = Spot(min(max(raw.x + s.x, 0), size.width), min(max(raw.y + s.y, 0), size.height)); now = t
        gaze = p; near(p, t); let at = rest.add(p, t); var here = at ?? rest.place; if (mode == .point && !paused) || (mode == .type && page.exact), steers, let nose { here = steer.add(gaze: p, calm: here, nose: nose, t, miss: miss, size: size) }; place = here
        if case .point = mode, !paused { magnet(here, t) }
        if steer.on, mode == .type || dialOpen { guard let q = fine.add(here, t) else { return [] }; note = ""; fine.clear(); if mode == .point { rest.clear(); return point(q, asked: false) }; guard let z = button(at: q) else { return [] }; rest.clear(); steer.clear(); return z.letter.map(key) ?? act(z) }; fine.clear()
        guard let at else { return [] }; note = ""
        switch mode {
        case .point: return point(steer.on ? here : at, asked: false)
        case .cards, .finish, .pages: guard let z = hit(at) else { return [] }; teach(at, Spot(z.box.midX, z.box.midY), 2); return act(z)
        case .sure: guard let z = hit(at, need: 0.85) else { return [] }; return act(z)
        case .type: return type(at)
        }
    }
    /// How strongly a button pulls: near its edge counts, and near its middle a little too, so a small button wins over the large area around it.
    private func pull(_ b: Target, _ p: Spot) -> Double { b.far(p) + 0.22 * min(4, p.far(Spot(b.box.midX, b.box.midY))) + (b.prior < 1 ? 1 : 0) }
    /// Buttons act like magnets: the nearest one catches the crosshair, and holds on until another is clearly nearer for a moment. So a shaky gaze does not flicker between two buttons.
    private func magnet(_ p: Spot, _ t: Double) {
        defer { trail.append((t, caught, p, caught == nil ? 0 : t - since)); trail.removeAll { $0.t < t - 2.5 } }
        let miss = steer.on ? 0.4 : self.miss, reach = max(1.4, miss * 1.5); if dialOpen ? dial.c.far(p) < dial.r : zones.contains(where: { $0.has(p) }) { caught = nil; rival = nil; return }
        guard let best = targets.filter({ $0.far(p) < reach }).min(by: { pull($0, p) < pull($1, p) }) else { if let c = caught, c.far(p) > reach * 1.25 { caught = nil }; rival = nil; return }
        guard let c = caught else { caught = best; since = t; rival = nil; return }; if best.id == c.id { rival = nil; return }
        let gain = pull(c, p) - pull(best, p); guard gain > min(0.45, miss * 0.25) || c.far(p) > reach * 1.25 else { rival = nil; return }
        if let r = rival, r.0 == best.id { if t - r.1 > (steer.on ? 0.08 : 0.2) || gain > 2 { caught = best; since = t; rival = nil } } else { rival = (best.id, t) }
    }
    /// The button the crosshair would go to next, a little out of reach. Only for drawing.
    public func nearest(_ p: Spot) -> Target? { targets.filter { $0.far(p) < max(2.4, miss * 2.6) && $0.prior >= 1 }.min { pull($0, p) < pull($1, p) } }
    public static func serious(_ name: String) -> Bool { let n = name.lowercased(); return grave.contains { n.contains($0) } }
    /// What the crosshair is being pulled to, for drawing.
    public var pulledTo: CGRect? { if mode == .point { return caught?.box }; return mode == .type ? (steer.on ? button(at: place)?.box : nil) : button(at: rest.place)?.box }
    /// A click with the mouse on one of Look's own buttons.
    public func pick(_ p: Spot, _ t: Double) -> [Act] { now = t; note = ""; guard let z = button(at: p) else { return [] }; rest.clear(); if let k = z.letter { return key(k) }; return act(z) }
    public func button(at p: Spot) -> Zone? { mode == .point ? piece(p) : zones.first { !$0.name.isEmpty && $0.has(p) } }
    /// What a button does, however it was pressed.
    private func act(_ z: Zone) -> [Act] {
        switch mode {
        case .point: switch z.id { case "eye": spread(true); return []; case "type": marks = []; if page == .mac { page = .letters }; go(.type); return []; case "mac": page = .mac; go(.type); return []; case "up": return [.scroll(1)]; case "down": return [.scroll(-1)]; default: paused.toggle(); go(.point); return [.paused(paused)] }
        case .pages: if let g = Page(rawValue: String(z.id.dropFirst(5))) { page = g; shift = 0 }; go(.type); return []
        case .cards(let list): if z.id == "back" { let more = Array(others.prefix(5)); others.removeFirst(more.count); go(more.isEmpty ? .point : .cards(more)); return [] }; let t = list[Int(z.id.dropFirst(4))!]; if let asked, t.box.width < 3.2 { teach(asked, Spot(t.box.midX, t.box.midY), 1) }; return choose(t, asked: false)
        case .sure(let t): go(.point); return z.id == "yes" ? [.press(t)] : []
        case .finish: let t = words.text
            switch z.id { case "insert": words.clear(); go(.point); return t.isEmpty ? [] : [.insert(t)]; case "speak": go(.type); return [.speak(t)]; case "clear": words.clear(keep: true); go(.type); case "leave": go(.point); default: go(.type) }; return []
        case .type: return button(z)
        }
    }
    private func button(_ z: Zone) -> [Act] {
        if z.id.hasPrefix("word") { words.take(z.name); finished(); offers(); return [] }; if z.id.hasPrefix("page:") { page = Page(rawValue: String(z.id.dropFirst(5)))!; shift = 0; select = false; marks = []; go(.type); return [] }
        if z.id.hasPrefix("mac:") { let k = String(z.id.dropFirst(4)); return [.key(select && ["up", "down", "left", "right", "home", "end", "pageup", "pagedown"].contains(k) ? "shift " + k : k)] }
        if z.id.hasPrefix("go:") { marks = []; words.move(Int(z.id.dropFirst(3))!); offers(); return [] }
        switch z.id { case "delete": words.undo(); let n = words.before.count; marks.removeAll { $0.0 > n }; offers(); case "done": marks = []; go(.finish); case "leave": page = .letters; select = false; go(.point); case "more": go(.pages)
        case "shift": shift = (shift + 1) % 3; lay(); case "lock": shift = shift == 2 ? 0 : 2; lay(); case "signs": shift = shift == 0 ? 2 : 0; lay(); case "select": select.toggle(); lay(); case "clear": marks = []; words.clear(keep: true); offers()
        default: marks = []; words.put(z.id == "return" ? "\n" : z.name); if shift == 1 { shift = 0; lay() }; offers(); told() }; return [] }
    /// Say it when a word was put right, and how to get the other one back.
    private func told() { if let f = words.fixed { note = "Changed \(f.from) to \(f.to). Delete brings \(f.from) back." } }
    private func key(_ k: Int) -> [Act] { words.press(Words.letters.indices.map { $0 == k ? 0.999 : 0.001 / Double(Words.letters.count) }, capital: k < 26 && shift > 0); lift(k); finished(); offers(); told(); return [] }
    private func lift(_ k: Int) { if shift == 1, k < 26 { shift = 0; lay() } }
    /// Keeps the last moments, so that a mouse click can be compared with where the eyes were.
    public func watch(_ raw: Spot, _ t: Double) { recent.append((t, raw)); recent.removeAll { $0.0 < t - 0.4 } }
    /// The person clicked with the mouse, and people look at what they click.
    public func clicked(_ truth: Spot, _ t: Double) { let r = recent.filter { $0.0 > t - 0.4 }; guard learns, r.count > 4 else { return }; let n = Double(r.count); note(lessons.learn(Spot(r.reduce(0) { $0 + $1.1.x } / n, r.reduce(0) { $0 + $1.1.y } / n), truth, t, fuzz: 0.7)) }
    private func teach(_ at: Spot, _ truth: Spot, _ fuzz: Double) { guard learns else { return }; let s = lessons.shift(at); note(lessons.learn(Spot(at.x - s.x, at.y - s.y), truth, now, fuzz: fuzz)) }
    private func note(_ size: Double?) { guard let size else { return }; miss = min(max(miss * 0.92 + size * 0.08, 0.6), first * 1.3); rest.reach = max(1.5, miss * 0.9) }
    /// A finished word tells which keys were meant.
    private func finished() { let t = Array(words.before.lowercased()); guard t.last == " " else { return }
        for (i, at) in marks where i > 0 && i <= t.count { if let k = Words.letters.firstIndex(of: t[i - 1]), k != 27, let z = zones.first(where: { $0.letter == k }) { teach(at, Spot(z.box.midX, z.box.midY), 1.2) } }; marks = [] }
    /// The chance that the eyes are really inside a box, given how far off they usually are. Nothing lies beyond the edge of the screen, so a box at the edge reaches on.
    func inside(_ p: Spot, _ b: CGRect, above: Double = 0) -> Double {
        func below(_ z: Double) -> Double { 0.5 * (1 + erf(z / sd / 2.0.squareRoot())) }
        let l = b.minX < 0.1 ? 0 : below(b.minX - p.x), r = b.maxX > size.width - 0.1 ? 1 : below(b.maxX - p.x), t = b.minY < 0.1 ? 0 : below(b.minY - above - p.y), d = b.maxY > size.height - 0.1 ? 1 : below(b.maxY - p.y); return (r - l) * (d - t)
    }
    private func hit(_ p: Spot, need: Double = 0.5) -> Zone? { let v = zones.map { z in inside(p, z.box.insetBy(dx: -0.3, dy: -0.3).union(z.box.minY < 3 ? CGRect(x: z.box.midX, y: 0, width: 0.01, height: 1) : z.box)) }, i = v.indices.max { v[$0] < v[$1] }!; guard v[i] >= need else { note = "Not sure, look again"; return nil }; return zones[i] }
    /// A long blink or a key: press what the crosshair had caught. `before` is how long ago that was: a falling eyelid drags the gaze down with it, so a blink looks back to just before it began.
    public func pressNow(before: Double = 0) -> [Act] {
        guard mode == .point else { return [] }; note = ""; let was = trail.last { $0.t <= now - before } ?? trail.first; guard let at = was?.at ?? (rest.n > 0 ? rest.place : nil) else { note = "Not yet. Look at it, then press"; return [] }; rest.clear()
        if !paused, let was, let c = was.target, was.held > (steer.on ? 0.2 : 0.35), let t = targets.first(where: { $0.id == c.id }) ?? targets.first(where: { $0.name == c.name && $0.far(Spot(c.box.midX, c.box.midY)) < 0.5 }) {      // it was shown as caught, so it is what the person saw and meant
            if t.box.width < 3.2, t.box.height < 3.2 { teach(steer.on ? steer.look : at, Spot(t.box.midX, t.box.midY), steer.on ? 0.8 : 1.6) }; return choose(t, asked: false) }
        return point(at, asked: true)
    }
    private func point(_ at: Spot, asked: Bool) -> [Act] {
        // the eye at the right edge: only when the gaze is on it, so it never steals a look at the page
        if let z = piece(at) { if z.id == "pause", !paused, !asked, !armed { armed = true; rest.clear(); return [] }
            // close to the next piece: it lights up first, and is pressed only if the eyes or the head leave it at that
            if dialOpen, !asked, !steer.on, z.id != "pause", doubt != z.id, let s = z.slice, min(((s.to - s.from) / 2 - abs(s.turn(at))) * dial.c.far(at), dial.c.far(at) - dial.inner) < sd * 0.75 { doubt = z.id; rest.clear(); return [] }; doubt = ""; return act(z) }
        guard !paused, asked || restPresses else { return [] }
        let close = targets.filter { $0.far(at) < miss * 2.6 }; guard !close.isEmpty else { note = "Nothing to press here"; return [] }
        let v = weigh(at, close.map { ($0.box, $0.prior) }), order = v.indices.sorted { v[$0] > v[$1] }
        if v[order[0]] > 0.85 { return choose(close[order[0]], asked: false) }
        self.asked = at; others = order.dropFirst(5).prefix(10).map { close[$0] }; go(.cards(order.prefix(5).map { close[$0] })); return []
    }
    private func choose(_ t: Target, asked: Bool) -> [Act] { if Self.serious(t.name) { go(.sure(t)); return [] }; go(.point); return [.press(t)] }
    private func type(_ at: Spot) -> [Act] {
        // where no word can help, the gaze alone has to be clear enough, or the head points at the key
        if page.exact, page != .whole || steers { let v = zones.map { $0.name.isEmpty ? 0 : inside(at, $0.box) }, i = v.indices.max { v[$0] < v[$1] }!; guard v[i] > (steers ? 0.5 : page == .mac ? 0.45 : 0.36) else { note = v[i] > 0.12 ? (steers ? "Close. Turn your head a little to the key you want." : "Not sure, look again") : ""; return [] }; return zones[i].letter.map(key) ?? act(zones[i]) }
        // the other buttons first: Delete, the words, Close and so on
        let live = zones.indices.filter { !zones[$0].name.isEmpty }, v = weigh(at, live.map { (zones[$0].box, 1) }), others = live.filter { zones[$0].letter == nil }.map { (zones[$0], inside(at, zones[$0].box, above: zones[$0].id.hasPrefix("word") ? 1 : 0)) }
        if let (z, sure) = others.max(by: { $0.1 < $1.1 }), sure > 0.42 {
            guard sure > 0.5 else { note = "Not sure, look again"; return [] }
            return act(z)
        }
        var c = [Double](repeating: 0, count: Words.letters.count); for j in live.indices { if let k = zones[live[j]].letter { c[k] = v[j] } }; let s = c.reduce(0, +); guard s > 0.05 else { note = "Not sure, look again"; return [] }
        let k = c.indices.max { c[$0] < c[$1] }!; words.press(c.map { $0 / s }, capital: k < 26 && shift > 0); marks.append((words.before.count, at)); lift(k); finished(); offers(); told(); return []
    }
}
