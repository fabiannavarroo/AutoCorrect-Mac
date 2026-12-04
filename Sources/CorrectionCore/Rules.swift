import Foundation

public struct Rules: Codable {
    public var enabled = true
    public var spelling = true
    private var contextPreference: Bool?
    public var context: Bool {
        get { contextPreference ?? true }
        set { contextPreference = newValue }
    }
    public var splitting = true
    public var expansion = true
    public var capitals = true
    public var undo = true
    public var abbreviations = ["pq": "porque", "tb": "también", "q": "que"]
    public var dictionary = Set<String>()
    public var excluded = Set(["com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.VSCode", "com.apple.dt.Xcode", "com.valvesoftware.steam"])
    public init() {}

    // Audited mappings avoid choosing between context-dependent spellings.
    private static let spellingMap = ["tambien":"también", "despues":"después", "ademas":"además",
        "facil":"fácil", "dificil":"difícil", "ortografia":"ortografía", "correccion":"corrección",
        "camion":"camión", "cancion":"canción", "español":"español", "grasias":"gracias",
        "entonses":"entonces", "nesesito":"necesito", "holaa":"hola", "funcioan":"funciona", "hehco":"hecho",
        "ocmenta":"comenta", "corriege":"corrige"]
    private static let splitMap = ["porfavor":"por favor", "sinembargo":"sin embargo", "derepente":"de repente"]

    public func needsAuxiliary(prefix: String, participle: String) -> Bool {
        guard enabled, context, !dictionary.contains("as"), !dictionary.contains(participle),
              prefix.range(of: #"(?:^|[^\p{L}\p{N}_])(?:me|te|le|lo|la|nos|les|los|las) as $"#,
                           options: [.regularExpression, .caseInsensitive]) != nil else { return false }
        let irregular = ["hecho", "dicho", "visto", "puesto", "vuelto", "escrito", "abierto", "roto", "muerto"]
        return participle.hasSuffix("ado") || participle.hasSuffix("ido") || irregular.contains(participle)
    }

    public func transposition(_ word: String, guesses: [String]) -> String? {
        let letters = Array(word)
        guard spelling, enabled, !dictionary.contains(word), letters.count >= 4 else { return nil }
        let matches = Set(guesses.filter { guess in
            let candidate = Array(guess)
            guard candidate.count == letters.count,
                  let i = letters.indices.first(where: { letters[$0] != candidate[$0] }),
                  i + 1 < letters.count else { return false }
            var swapped = letters
            swapped.swapAt(i, i + 1)
            return swapped == candidate
        })
        return matches.count == 1 ? matches.first : nil
    }

    public func replacement(_ word: String, sentenceStart: Bool, guesses: (String) -> [String] = { _ in [] }, valid: (String) -> Bool) -> String? {
        let key = word.lowercased()
        guard enabled, !word.isEmpty, word.count <= 64, word.allSatisfy(\.isLetter),
              !dictionary.contains(key), word == key || word == key.capitalized else { return nil }
        var result = word
        if expansion, let expanded = abbreviations[key], !expanded.isEmpty { result = expanded }
        else if splitting, let split = Self.splitMap[key] { result = split }
        else if spelling, let candidate = Self.spellingMap[key], valid(candidate) { result = candidate }
        else if spelling, word == key, word.count >= 4, !valid(key), let guess = transposition(key, guesses: guesses(key)) { result = guess }
        if (capitals && sentenceStart) || word.first?.isUppercase == true {
            result = result.prefix(1).uppercased() + result.dropFirst()
        }
        return result == word ? nil : result
    }
}
