import XCTest

@testable import Prism

final class HandwritingGlyphStoreTests: XCTestCase {
    private lazy var glyphStore = HandwritingGlyphStore(bundle: Bundle(for: HandwritingGlyphStoreTests.self))

    func testLoadsLowercaseGlyph() {
        let glyph = glyphStore.glyph(for: "a")

        XCTAssertNotNil(glyph)
        XCTAssertEqual(glyph?.filename, "a (1).svg")
        XCTAssertEqual(glyph?.paths.count, 1)
    }

    func testLoadsUppercaseGlyphWithMultiplePaths() {
        let glyph = glyphStore.glyph(for: "A")

        XCTAssertNotNil(glyph)
        XCTAssertEqual(glyph?.filename, "A.svg")
        XCTAssertEqual(glyph?.paths.count, 2)
    }

    func testLoadsPunctuationGlyph() {
        let glyph = glyphStore.glyph(for: "?")

        XCTAssertNotNil(glyph)
        XCTAssertEqual(glyph?.filename, "u3F.svg")
        XCTAssertEqual(glyph?.paths.count, 2)
    }

    func testReturnsNilForUnsupportedEmoji() {
        XCTAssertNil(glyphStore.glyph(for: "🙂"))
    }
}
