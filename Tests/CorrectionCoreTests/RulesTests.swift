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
