import AppKit
import XCTest
@testable import sparekey

final class CoverLayoutTests: XCTestCase {
    @MainActor
    func testButtonNamesTheOutcomeAndExplainsAuthentication() {
        let button = CoverUnlockButtonView(frame: NSRect(origin: .zero, size: CoverLayout.buttonSize))
        XCTAssertEqual(button.accessibilityRole(), .button)
        XCTAssertEqual(button.accessibilityLabel(), "Take Control")
        XCTAssertEqual(button.accessibilityHelp(), "Confirm with Touch ID or your password to see your screen.")
        XCTAssertTrue(button.isAccessibilityEnabled())
        button.authenticating = true
        XCTAssertEqual(button.accessibilityLabel(), "Verifying…")
        XCTAssertFalse(button.isAccessibilityEnabled())
        XCTAssertFalse(button.accessibilityPerformPress())
    }

    @MainActor
    func testGroupStaysCenteredAndOnScreenOnSmallAndLargeDisplays() {
        for size in [NSSize(width: 1024, height: 640), NSSize(width: 1440, height: 900), NSSize(width: 3840, height: 2160)] {
            let bounds = NSRect(origin: NSPoint(x: 1440, y: -200), size: size)
            let button = CoverLayout.buttonFrame(in: bounds)
            let title = CoverLayout.titleFrame(in: bounds)
            XCTAssertEqual(button.midX, bounds.midX, accuracy: 1)
            XCTAssertEqual(title.midX, bounds.midX, accuracy: 1)
            XCTAssertGreaterThan(title.minY, button.maxY)
            XCTAssertTrue(bounds.contains(button) && bounds.contains(title))
            XCTAssertGreaterThanOrEqual(button.width, CoverLayout.buttonSize.width)
        }
    }

    @MainActor
    func testSecondaryDisplaysShowStaticArtworkWithoutShimmer() {
        let view = CoverArtworkView(frame: NSRect(x: 0, y: 0, width: 1440, height: 900), primary: false)
        view.updateMotion(reduceMotion: false)
        view.layout()
        view.shimmerLayer.setAnimating(false)
        XCTAssertNil(view.shimmerLayer.superlayer)
        XCTAssertNil(view.shimmerLayer.gradientLayer.animationKeys())
        XCTAssertLessThan(CoverLayout.titleFrame(in: view.bounds, primary: false).midY,
                          CoverLayout.titleFrame(in: view.bounds).midY + 200)
    }

    func testMarkIsCroppedToItsInk() {
        let box = SparekeyMark.shape().boundingBoxOfPath
        XCTAssertEqual(box.minX, 0, accuracy: 0.001)
        XCTAssertEqual(box.minY, 0, accuracy: 0.001)
        XCTAssertGreaterThan(SparekeyMark.aspectRatio, 1.8)
        XCTAssertLessThan(SparekeyMark.aspectRatio, 2.1)
    }
}
