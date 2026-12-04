import AppKit
import ApplicationServices
import Carbon
import CorrectionCore

private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
}

private func selection(_ field: AXUIElement) -> CFRange? {
    guard let raw = attribute(field, kAXSelectedTextRangeAttribute), CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
    var range = CFRange()
    return AXValueGetValue(raw as! AXValue, .cfRange, &range) ? range : nil
}

private func rangeValue(_ location: Int, _ length: Int) -> AXValue {
    var range = CFRange(location: location, length: length)
    return AXValueCreate(.cfRange, &range)!
}

private func slice(_ field: AXUIElement, _ location: Int, _ length: Int) -> String? {
    var value: CFTypeRef?
    guard location >= 0, length > 0, AXUIElementCopyParameterizedAttributeValue(field,
        kAXStringForRangeParameterizedAttribute as CFString, rangeValue(location, length), &value) == .success else { return nil }
    return value as? String
}

final class Monitor: ObservableObject {
    @Published var rules: Rules {
        didSet {
            if let data = try? JSONEncoder().encode(rules) { UserDefaults.standard.set(data, forKey: "rules") }
            attach()
        }
    }
    @Published var status = "En pausa"
    @Published private(set) var canUndo = false
    private var observer: AXObserver?
    private var app: AXUIElement?
    private var field: AXUIElement?
    private var useTyping = false
    private var count: Int?
    private var cursor = -1
    private var contextFloor = 0
    private var start = -1
    private var sentence = false
    private var afterStop = false
    private var last: (location: Int, old: String, new: String, end: Int)?
    private var activation: NSObjectProtocol?
    private let spell = NSSpellChecker.shared

    init() {
        rules = UserDefaults.standard.data(forKey: "rules").flatMap { try? JSONDecoder().decode(Rules.self, from: $0) } ?? Rules()
        activation = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main) { [weak self] _ in self?.attach() }
        attach()
    }

    private func reset(_ position: Int = -1) {
        count = field.flatMap { attribute($0, kAXNumberOfCharactersAttribute) as? Int }
        // Chromium represents an empty contenteditable with a single line break.
        if position == 0, count == 1, useTyping, let field, safe(field),
           let placeholder = slice(field, 0, 1), placeholder == "\n" {
            count = 0
        }
        contextFloor = max(0, position)
        cursor = position
        start = position
        sentence = position == 0
        afterStop = false
        last = nil
        canUndo = false
    }

    func attach() { attach(retries: 3) }

    private func attach(retries: Int) {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil
        app = nil
        field = nil
        reset()
        guard rules.enabled else { status = "En pausa"; return }
        guard AXIsProcessTrusted() else { status = "Falta permiso de Accesibilidad"; return }
        guard let front = NSWorkspace.shared.frontmostApplication, let id = front.bundleIdentifier,
              id != Bundle.main.bundleIdentifier, !rules.excluded.contains(id),
              (front.bundleURL.flatMap { Bundle(url: $0) }?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String)?.contains("games") != true
        else { status = "Aplicación excluida"; return }
        let pid = front.processIdentifier
        let target = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(target, 0.1)
        var created: AXObserver?
        guard AXObserverCreate(pid, { _, element, notification, context in
            guard let context else { return }
            let monitor = Unmanaged<Monitor>.fromOpaque(context).takeUnretainedValue()
            if notification as String == kAXFocusedUIElementChangedNotification { monitor.focus() }
            else if let field = monitor.field, CFEqual(field, element) { monitor.changed() }
        }, &created) == .success, let created else { status = "Sin acceso al editor"; return }
        observer = created
        app = target
        guard watch(target, kAXFocusedUIElementChangedNotification) else {
            status = "Foco no observable"
            if retries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    guard let self, self.observer === created else { return }
                    self.attach(retries: retries - 1)
                }
            }
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        focus()
        for delay in [0.4, 1.0, 2.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.observer === created, self.field == nil else { return }
                self.focus()
            }
        }
    }

    private func watch(_ element: AXUIElement, _ name: String) -> Bool {
        guard let observer else { return false }
        return AXObserverAddNotification(observer, element, name as CFString, Unmanaged.passUnretained(self).toOpaque()) == .success
    }

    private func safe(_ field: AXUIElement) -> Bool {
        guard !IsSecureEventInputEnabled(), let app, let front = NSWorkspace.shared.frontmostApplication,
              let focused = attribute(app, kAXFocusedUIElementAttribute), CFEqual(focused, field) else { return false }
        var pid: pid_t = 0
        guard AXUIElementGetPid(field, &pid) == .success, pid == front.processIdentifier,
              let role = attribute(field, kAXRoleAttribute) as? String,
              [kAXTextFieldRole, kAXTextAreaRole].contains(role) else { return false }
        var sub: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(field, kAXSubroleAttribute as CFString, &sub)
        guard result == .attributeUnsupported || result == .noValue || (result == .success && sub as? String == "AXStandardTextField") else { return false }
        var protected: CFTypeRef?
        let protection = AXUIElementCopyAttributeValue(field, "AXProtectedContent" as CFString, &protected)
        guard protection == .attributeUnsupported || (protection == .noValue && role == kAXTextAreaRole) || (protection == .success && protected as? Bool == false) else { return false }
        var editable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(field, kAXSelectedTextRangeAttribute as CFString, &editable) == .success && editable.boolValue
    }

    private func focus() {
        if let field, let observer {
            for name in [kAXSelectedTextChangedNotification, kAXValueChangedNotification] {
                AXObserverRemoveNotification(observer, field, name as CFString)
            }
        }
        field = nil
        reset()
        status = "Esperando un editor compatible"
        guard let app, let raw = attribute(app, kAXFocusedUIElementAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return }
        let next = raw as! AXUIElement
        guard safe(next) else { return }
        var writable = DarwinBoolean(false)
        useTyping = AXUIElementIsAttributeSettable(next, kAXSelectedTextAttribute as CFString, &writable) != .success || !writable.boolValue
        var ancestor = next
        var reachedWindow = false
        for _ in 0..<128 {
            guard let raw = attribute(ancestor, kAXParentAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { break }
            ancestor = raw as! AXUIElement
            let role = attribute(ancestor, kAXRoleAttribute) as? String
            if role == "AXWebArea" {
                guard attribute(next, kAXRoleAttribute) as? String == kAXTextAreaRole else { return }
                useTyping = true
            }
            if role == kAXWindowRole { reachedWindow = true; break }
        }
        guard reachedWindow, let range = selection(next), watch(next, kAXSelectedTextChangedNotification) else { return }
        _ = watch(next, kAXValueChangedNotification)
        field = next
        reset(range.length == 0 ? range.location : -1)
        status = "Activo en el editor"
    }

    private func changed() {
        guard let field, safe(field), let range = selection(field), range.length == 0 else { reset(); return }
        let end = range.location
        let currentCount = attribute(field, kAXNumberOfCharactersAttribute) as? Int
        if end == cursor && currentCount == count { return }
        let added = end - cursor
        guard let count, cursor >= 0, (1...32).contains(added), currentCount == count + added,
              let inserted = slice(field, cursor, added), inserted.utf16.count == added else { reset(end); return }
        var position = cursor
        var completed: (location: Int, length: Int, capitalize: Bool)?
        for character in inserted {
            let width = String(character).utf16.count
            if (character.isWhitespace || ".,;:!?…".contains(character)), position > start {
                completed = (start, position - start, sentence)
            }
            position += width
            if character.isLetter {
                afterStop = false
            } else {
                afterStop = ".!?…\n".contains(character) || (character.isWhitespace && afterStop)
                sentence = afterStop
                start = position
            }
        }
        self.count = currentCount
        cursor = end
        last = nil
        canUndo = false
        guard let (location, length, capitalize) = completed, length <= 64,
              let word = slice(field, location, length),
              location == 0 || slice(field, location - 1, 1)?.first.map({ $0.isWhitespace || "¿¡(«\"".contains($0) }) == true else { return }
        func valid(_ word: String) -> Bool {
            spell.checkSpelling(of: word, startingAt: 0, language: "es", wrap: false,
                                inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
        let correction = rules.replacement(word, sentenceStart: capitalize, guesses: { key in
            self.spell.guesses(forWordRange: NSRange(location: 0, length: key.utf16.count),
                               in: key, language: "es", inSpellDocumentWithTag: 0) ?? []
        }, valid: valid)
        var old = word
        var new = correction ?? word
        var index = location
        let prefixLength = min(12, location - contextFloor)
        if rules.context, prefixLength >= 6, let prefix = slice(field, location - prefixLength, prefixLength),
           rules.needsAuxiliary(prefix: prefix, participle: new), valid(new),
           prefix.hasSuffix(" as ") {
            index -= 3
            old = "as " + word
            new = "has " + new
        }
        guard new != old, replace(field, index, old, new, end) else { return }
        if rules.undo { last = (index, old, new, cursor); canUndo = true }
    }

    private func replace(_ field: AXUIElement, _ location: Int, _ old: String, _ new: String, _ end: Int) -> Bool {
        guard safe(field), let current = selection(field), current.location == end, current.length == 0,
              slice(field, location, old.utf16.count) == old else { return false }
        func select(_ index: Int, _ length: Int) -> Bool {
            AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, rangeValue(index, length)) == .success
        }
        if useTyping {
            // Include the delimiter so the editor itself leaves the caret after it.
            let tailLength = end - location - old.utf16.count
            guard tailLength == 1, let tail = slice(field, end - 1, 1),
                  let delimiter = tail.first, delimiter == " " || ".,;:!?…".contains(delimiter),
                  !new.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains), new.utf16.count < 64 else { return false }
            let length = old.utf16.count + 1
            var pid: pid_t = 0
            guard AXUIElementGetPid(field, &pid) == .success,
                  let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false),
                  select(location, length) else { return false }
            func matches(_ index: Int, _ size: Int) -> Bool {
                guard let range = selection(field) else { return false }
                return range.location == index && range.length == size
            }
            for _ in 0..<8 where !matches(location, length) { Thread.sleep(forTimeInterval: 0.003) }
            guard safe(field), matches(location, length), slice(field, location, length) == old + tail else {
                if safe(field), matches(location, length) { _ = select(end, 0) }
                reset()
                return false
            }
            let units = Array((new + tail).utf16)
            for event in [down, up] {
                event.flags = []
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                event.postToPid(pid)
            }
            let next = location + units.count
            for _ in 0..<12 where !matches(next, 0) { Thread.sleep(forTimeInterval: 0.003) }
            guard safe(field), matches(next, 0), slice(field, location, units.count) == new + tail else {
                if safe(field), matches(location, length), slice(field, location, length) == old + tail { _ = select(end, 0) }
                reset()
                return false
            }
            cursor = next
            start = next
            count = attribute(field, kAXNumberOfCharactersAttribute) as? Int
            return true
        }
        guard select(location, old.utf16.count) else { return false }
        guard safe(field), let selected = selection(field), selected.location == location, selected.length == old.utf16.count,
              AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, new as CFString) == .success else {
            if safe(field) { _ = select(end, 0) }
            reset()
            return false
        }
        let next = end + new.utf16.count - old.utf16.count
        guard select(next, 0) else { reset(); return false }
        count = attribute(field, kAXNumberOfCharactersAttribute) as? Int
        cursor = next
        start += new.utf16.count - old.utf16.count
        return true
    }

    func undo() {
        guard let field, let last else { return }
        _ = replace(field, last.location, last.new, last.old, last.end)
        reset(cursor)
    }
}
