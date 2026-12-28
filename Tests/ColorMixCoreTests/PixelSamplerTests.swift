import XCTest
@testable import ColorMixCore

final class PixelSamplerTests: XCTestCase {
    /// A 4×2 image: left half red, right half blue.
    private let image: [UInt8] = [
        255, 0, 0, 255,  255, 0, 0, 255,  0, 0, 255, 255,  0, 0, 255, 255,
        255, 0, 0, 255,  255, 0, 0, 255,  0, 0, 255, 255,  0, 0, 255, 255,
    ]

    func testSinglePixel() {
        XCTAssertEqual(PixelSampler.average(rgba: image, width: 4, height: 2, x: 3, y: 1, radius: 0)?.hex, "#0000FF")
    }

    func testFlatPatchIsItsOwnColor() {
        let gray = [UInt8](repeating: 128, count: 10 * 10 * 4)
        XCTAssertEqual(PixelSampler.average(rgba: gray, width: 10, height: 10, x: 5, y: 5, radius: 3)?.hex, "#808080")
    }

    func testAveragesInLinearLight() {
        // Half black, half white blends to a mid-gray lighter than #808080, as on screen from afar.
        let stripes: [UInt8] = [0, 0, 0, 255, 255, 255, 255, 255]
        let gray = PixelSampler.average(rgba: stripes, width: 2, height: 1, x: 0, y: 0, radius: 1)!
        XCTAssertEqual(gray.hex, "#BCBCBC")
    }

    func testSpotAtTheEdgeIsClipped() {
        let spot = PixelSampler.average(rgba: image, width: 4, height: 2, x: 0, y: 0, radius: 1)!
        XCTAssertEqual(spot.hex, "#FF0000")
    }

    func testMissesTheImage() {
        XCTAssertNil(PixelSampler.average(rgba: image, width: 4, height: 2, x: 20, y: 20, radius: 2))
        XCTAssertNil(PixelSampler.average(rgba: [], width: 4, height: 2, x: 0, y: 0, radius: 1))
    }
}
