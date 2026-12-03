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
    private var count: Int?
    private var cursor = -1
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
        cursor = position
        start = position
        sentence = position == 0
        afterStop = false
        last = nil
        canUndo = false
    }

    func attach() {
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
        guard watch(target, kAXFocusedUIElementChangedNotification) else { status = "Foco no observable"; return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        focus()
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
        guard protection == .attributeUnsupported || (protection == .success && protected as? Bool == false) else { return false }
        var editable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(field, kAXSelectedTextAttribute as CFString, &editable) == .success && editable.boolValue
    }

    private func focus() {
        if let field, let observer { AXObserverRemoveNotification(observer, field, kAXSelectedTextChangedNotification as CFString) }
        field = nil
        reset()
        status = "Esperando un editor compatible"
        guard let app, let raw = attribute(app, kAXFocusedUIElementAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return }
        let next = raw as! AXUIElement
        guard safe(next), let range = selection(next), watch(next, kAXSelectedTextChangedNotification) else { return }
        field = next
        reset(range.length == 0 ? range.location : -1)
        status = "Activo en el editor"
    }

    private func changed() {
        guard let field, safe(field), let range = selection(field), range.length == 0 else { reset(); return }
        let end = range.location
        let currentCount = attribute(field, kAXNumberOfCharactersAttribute) as? Int
        if end == cursor && currentCount == count { return }
        guard let count, currentCount == count + 1, cursor >= 0, end == cursor + 1, let character = slice(field, cursor, 1)?.first else { reset(end); return }
        self.count = currentCount
        cursor = end
        last = nil
        canUndo = false
        if character.isLetter { afterStop = false; return }
        let length = end - 1 - start
        let location = start
        let capitalize = sentence
        let boundary = character.isWhitespace || ".,;:!?…".contains(character)
        afterStop = ".!?…\n".contains(character) || (character.isWhitespace && afterStop)
        sentence = afterStop
        start = end
        guard boundary, length > 0, length <= 64,
              let word = slice(field, location, length),
              location == 0 || slice(field, location - 1, 1)?.first.map({ $0.isWhitespace || "¿¡(«\"".contains($0) }) == true,
              let new = rules.replacement(word, sentenceStart: capitalize, valid: { candidate in
                  self.spell.checkSpelling(of: candidate, startingAt: 0, language: "es", wrap: false,
                      inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
              }), replace(field, location, word, new, end) else { return }
        if rules.undo { last = (location, word, new, cursor); canUndo = true }
    }

    private func replace(_ field: AXUIElement, _ location: Int, _ old: String, _ new: String, _ end: Int) -> Bool {
        guard safe(field), let current = selection(field), current.location == end, current.length == 0,
              slice(field, location, old.utf16.count) == old else { return false }
        func select(_ index: Int, _ length: Int) -> Bool {
            AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, rangeValue(index, length)) == .success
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
        start = next
        return true
    }

    func undo() {
        guard let field, let last else { return }
        _ = replace(field, last.location, last.new, last.old, last.end)
        reset(cursor)
    }
}
