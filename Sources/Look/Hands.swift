import AppKit
import ApplicationServices
import AVFoundation
import Carbon.HIToolbox
import GazeCore

/// Finds the buttons on the screen and presses them, through the same Mac feature that screen readers use.
final class Hands {
    private let queue = DispatchQueue(label: "hands"), voice = AVSpeechSynthesizer(); private var parts: [Int: AXUIElement] = [:], busy = false, dock: [(AXUIElement, String, CGRect)] = [], dockAge = 0.0, woken = Set<pid_t>()
    private(set) var lastOwn = 0.0; let scale: Double, screen: CGRect
    init(scale: Double, screen: CGRect) { self.scale = scale; self.screen = screen }
    static func allowed(ask: Bool) -> Bool { AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: ask] as CFDictionary) }
    private static let press: Set<String> = ["AXButton", "AXLink", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuItem", "AXMenuBarItem", "AXMenuButton", "AXDisclosureTriangle", "AXTextField", "AXTextArea", "AXComboBox", "AXSearchField", "AXRow", "AXDockItem", "AXSwitch", "AXIncrementor", "AXCell", "AXTab"]

    private func get(_ e: AXUIElement, _ k: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
    private func box(_ e: AXUIElement) -> CGRect? { guard let a = get(e, kAXPositionAttribute), let b = get(e, kAXSizeAttribute), CFGetTypeID(a) == AXValueGetTypeID(), CFGetTypeID(b) == AXValueGetTypeID() else { return nil }; var p = CGPoint.zero, s = CGSize.zero; AXValueGetValue(a as! AXValue, .cgPoint, &p); AXValueGetValue(b as! AXValue, .cgSize, &s); return CGRect(origin: p, size: s) }
    private func name(_ e: AXUIElement, _ role: String, deep: Int = 2) -> String {
        for k in [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute, kAXHelpAttribute] { if let t = get(e, k) as? String, !t.trimmingCharacters(in: .whitespaces).isEmpty { return String(t.prefix(60)) } }
        if role == "AXStaticText", let t = get(e, kAXValueAttribute) as? String { return String(t.prefix(60)) }
        if deep > 0, let c = get(e, kAXChildrenAttribute) as? [AXUIElement] { for x in c.prefix(5) { let n = name(x, get(x, kAXRoleAttribute) as? String ?? "", deep: deep - 1); if !n.isEmpty { return n } } }; return ""
    }
    private func walk(_ start: [AXUIElement], until: Double) -> [(AXUIElement, String, CGRect)] {
        var line = start, i = 0, out: [(AXUIElement, String, CGRect)] = []
        while i < line.count, i < 2500, out.count < 300, CACurrentMediaTime() < until { let e = line[i]; i += 1; let role = get(e, kAXRoleAttribute) as? String ?? ""; let b = box(e)
            if let b, b.width > 1, b.height > 1, !b.intersects(screen) { continue }                                 // off the screen, and so is what is inside
            if Self.press.contains(role), let b, b.width >= 6, b.height >= 6, (get(e, kAXEnabledAttribute) as? Bool) ?? true { let n = name(e, role), plain = role.contains("Text") || role.contains("Field") || role == "AXComboBox"; if !n.isEmpty || plain { out.append((e, n.isEmpty ? "Text box" : n, b.intersection(screen))) }; if role != "AXRow" && role != "AXCell" && role != "AXMenuBarItem" { continue } }
            if role == "AXMenuBarItem", !((get(e, kAXSelectedAttribute) as? Bool) ?? false) { continue }             // only look inside a menu that is open
            if let v = (get(e, "AXVisibleChildren") ?? get(e, kAXChildrenAttribute)) as? [AXUIElement] { line += v.prefix(400) } }
        return out
    }
    /// Look for buttons in the app in front, its menus and the Dock.
    func find(_ done: @escaping ([Target]) -> Void) {
        guard !busy else { return }; busy = true; let mine = ProcessInfo.processInfo.processIdentifier, front = NSWorkspace.shared.frontmostApplication
        queue.async { defer { DispatchQueue.main.async { self.busy = false } }; let now = CACurrentMediaTime(); var found: [(AXUIElement, String, CGRect)] = []
            if let front, front.processIdentifier != mine { let a = AXUIElementCreateApplication(front.processIdentifier); AXUIElementSetMessagingTimeout(a, 0.25)
                if self.woken.insert(front.processIdentifier).inserted { AXUIElementSetAttributeValue(a, "AXManualAccessibility" as CFString, kCFBooleanTrue) }   // asks browser-based apps to describe their buttons
                var s: [AXUIElement] = []; for k in [kAXFocusedWindowAttribute, kAXMenuBarAttribute] { if let v = self.get(a, k), CFGetTypeID(v) == AXUIElementGetTypeID() { s.append(v as! AXUIElement) } }; found = self.walk(s, until: now + 0.4) }
            if now - self.dockAge > 4, let d = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first { self.dock = self.walk([AXUIElementCreateApplication(d.processIdentifier)], until: CACurrentMediaTime() + 0.2); self.dockAge = now }
            found += self.dock; let k = self.scale; let list = found.enumerated().map { i, f in Target(id: i, name: f.1, box: CGRect(x: f.2.minX / k, y: f.2.minY / k, width: f.2.width / k, height: f.2.height / k), prior: f.2.width * f.2.height / k / k > 25 ? 0.25 : 1) }
            DispatchQueue.main.async { self.parts = Dictionary(uniqueKeysWithValues: found.enumerated().map { ($0, $1.0) }); done(list) } }
    }
    private func post(_ e: CGEvent?) { lastOwn = CACurrentMediaTime(); e?.post(tap: .cghidEventTap) }
    func press(_ t: Target) {
        let e = parts[t.id], c = CGPoint(x: t.box.midX * scale, y: t.box.midY * scale); lastOwn = CACurrentMediaTime()
        queue.async { if let e { var names: CFArray?; AXUIElementCopyActionNames(e, &names); if ((names as? [String]) ?? []).contains(kAXPressAction), [.success, .cannotComplete].contains(AXUIElementPerformAction(e, kAXPressAction as CFString)) { return } }
            DispatchQueue.main.async { for k in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { self.post(CGEvent(mouseEventSource: nil, mouseType: k, mouseCursorPosition: c, mouseButton: .left)) } } }
    }
    func insert(_ text: String) { for c in text { if c == "\n" { tap(36, .maskShift); continue }; let u = Array(String(c).utf16); for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down); e?.flags = []; e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u); post(e) } } }
    private func tap(_ code: CGKeyCode, _ flags: CGEventFlags = []) { for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down); e?.flags = flags; post(e) } }
    /// Where a letter sits on this person's own keyboard, so that ⌘A is never ⌘Q on a French one.
    static func code(_ c: Character) -> CGKeyCode? {
        guard let s = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(), let raw = TISGetInputSourceProperty(s, kTISPropertyUnicodeKeyLayoutData) else { return nil }; let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { b in guard let p = b.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }; for k in UInt16(0)..<52 { var dead: UInt32 = 0, n = 0, u = [UniChar](repeating: 0, count: 4); if UCKeyTranslate(p, k, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &n, &u) == noErr, n == 1, String(utf16CodeUnits: u, count: 1) == String(c) { return k } }; return nil } }
    /// One of the Mac keys, sent to the app in front.
    func key(_ name: String) {
        let shift = name.hasPrefix("shift "), n = shift ? String(name.dropFirst(6)) : name, plain: [String: CGKeyCode] = ["esc": 53, "tab": 48, "space": 49, "return": 36, "delete": 51, "left": 123, "right": 124, "down": 125, "up": 126, "pageup": 116, "pagedown": 121], more: CGEventFlags = shift ? .maskShift : []
        if let c = plain[n] { return tap(c, more) }; if n == "home" || n == "end" { return tap(n == "home" ? 123 : 124, more.union(.maskCommand)) }
        let letter: [String: Character] = ["undo": "z", "redo": "z", "all": "a", "cut": "x", "copy": "c", "paste": "v", "save": "s", "find": "f"]; if let l = letter[n], let c = Self.code(l) { tap(c, n == "redo" ? [.maskCommand, .maskShift] : .maskCommand) } }
    func scroll(_ way: Int) { let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(way * 420), wheel2: 0, wheel3: 0); e?.location = CGPoint(x: screen.midX, y: screen.midY); post(e) }
    func speak(_ t: String) { voice.stopSpeaking(at: .immediate); voice.speak(AVSpeechUtterance(string: t)) }
}
