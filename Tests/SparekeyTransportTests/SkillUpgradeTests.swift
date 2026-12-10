import CryptoKit
import XCTest
@testable import sparekey

final class SkillUpgradeTests: XCTestCase {
    private var history: [String] {
        get throws {
            let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .appendingPathComponent("../../scripts/released-skills.sha256")
            return try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map(String.init)
                .filter { !$0.hasPrefix("#") }
        }
    }

    func testRecordedHashesUseTheSameDigestAsInstall() throws {
        let current = SHA256.hash(data: Data(EmbeddedSkill.content.utf8)).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(try history.last, current)
        XCTAssertFalse(Skills.writtenByEarlierRelease(Data(EmbeddedSkill.content.utf8)))
        XCTAssertTrue(Skills.writtenBySparekey(Data(EmbeddedSkill.content.utf8)))
    }

    func testEveryEarlierReleaseIsRecognizedAndEditsAreNot() throws {
        XCTAssertEqual(Set(try history.dropLast()), EmbeddedSkill.earlierReleaseSHA256)
        XCTAssertFalse(Skills.writtenByEarlierRelease(Data((EmbeddedSkill.content + "my note\n").utf8)))
    }
}
