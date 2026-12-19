import XCTest
import TesseraCore

final class WindowLookupTests: XCTestCase {
    func testFocusedWinsWithoutEnumeration() {
        XCTAssertEqual(WindowLookup.resolve(
            focused: { 1 }, main: { 2 }, containingFocus: { 3 },
            windows: { XCTFail(); return [] }, usable: { _ in true }, visible: { _ in true }
        ), 1)
    }

    func testInvalidFocusFallsThroughToMainOrContainingWindow() {
        for main in [2, nil] {
            XCTAssertEqual(WindowLookup.resolve(
                focused: { 0 }, main: { main }, containingFocus: { 3 },
                windows: { [] }, usable: { $0 != 0 }, visible: { _ in true }
            ), main ?? 3)
        }
    }

    func testMissingFocusUsesFirstUsableVisibleWindow() {
        for windows in [[0, 1, 2, 3], [0, 1], []] {
            XCTAssertEqual(WindowLookup.resolve(
                focused: { nil }, main: { nil }, containingFocus: { nil },
                windows: { windows }, usable: { $0 != 0 }, visible: { $0 != 1 }
            ), windows.contains(2) ? 2 : nil)
        }
    }
}
