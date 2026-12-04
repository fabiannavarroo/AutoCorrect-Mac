import Foundation

public struct Rules: Codable {
    public var enabled = true
    public var spelling = true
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

    public func replacement(_ word: String, sentenceStart: Bool, valid: (String) -> Bool) -> String? {
        let key = word.lowercased()
        guard enabled, !word.isEmpty, word.count <= 64, word.allSatisfy(\.isLetter),
              !dictionary.contains(key), word == key || word == key.capitalized else { return nil }
        var result = word
        if expansion, let expanded = abbreviations[key], !expanded.isEmpty { result = expanded }
        else if splitting, let split = Self.splitMap[key] { result = split }
        else if spelling, let candidate = Self.spellingMap[key], valid(candidate) { result = candidate }
        if (capitals && sentenceStart) || word.first?.isUppercase == true {
            result = result.prefix(1).uppercased() + result.dropFirst()
        }
        return result == word ? nil : result
    }
}
