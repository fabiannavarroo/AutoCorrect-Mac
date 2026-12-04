import Foundation
#if canImport(XCTest)
import XCTest
import CorrectionCore
#else
typealias XCTestCase = NSObject
private func XCTAssertEqual<T: Equatable>(_ a: T, _ b: T) { precondition(a == b) }
private func XCTAssertNil<T>(_ value: T?) { precondition(value == nil) }
@main enum LocalTests {
    static func main() throws { try RulesTests().testRules(); print("Pruebas del motor superadas") }
}
#endif

final class RulesTests: XCTestCase {
    func testRules() throws {
        var rules = Rules()
        XCTAssertEqual(rules.needsAuxiliary(prefix: "Me as ", participle: "hecho"), true)
        XCTAssertEqual(rules.needsAuxiliary(prefix: "si me as ", participle: "llamado"), true)
        XCTAssertEqual(rules.needsAuxiliary(prefix: "un as ", participle: "dorado"), false)
        XCTAssertEqual(rules.needsAuxiliary(prefix: "dime as ", participle: "dicho"), false)
        XCTAssertEqual(rules.needsAuxiliary(prefix: "me as ", participle: "de"), false)
        rules.context = false
        XCTAssertEqual(rules.needsAuxiliary(prefix: "me as ", participle: "visto"), false)
        rules.context = true
        XCTAssertEqual(rules.transposition("prubeas", guesses: ["pruebas", "prueba"]), "pruebas")
        XCTAssertNil(rules.transposition("abcd", guesses: ["bacd", "abdc"]))
        func fix(_ word: String, start: Bool = false) -> String? {
            rules.replacement(word, sentenceStart: start) { _ in true }
        }
        XCTAssertEqual(fix("tambien"), "también")
        XCTAssertEqual(fix("funcioan"), "funciona")
        XCTAssertEqual(fix("q"), "que")
        XCTAssertEqual(fix("ocmenta"), "comenta")
        XCTAssertEqual(fix("corriege"), "corrige")
        XCTAssertNil(fix("mierada"))
        XCTAssertEqual(fix("hehco"), "hecho")
        XCTAssertEqual(fix("porfavor"), "por favor")
        XCTAssertEqual(fix("tb", start: true), "También")
        XCTAssertNil(fix("si"))
        XCTAssertNil(fix("QUE"))
        XCTAssertNil(rules.replacement("tambien", sentenceStart: false) { _ in false })
        rules.dictionary.insert("tambien")
        XCTAssertNil(fix("tambien"))
        rules.splitting = false
        XCTAssertNil(fix("porfavor"))
        rules.expansion = false
        XCTAssertNil(fix("tb"))
        rules.capitals = false
        XCTAssertNil(fix("hola", start: true))
        rules.enabled = false
        XCTAssertNil(fix("grasias"))
        XCTAssertEqual(try JSONDecoder().decode(Rules.self, from: JSONEncoder().encode(rules)).dictionary, rules.dictionary)
    }
}
