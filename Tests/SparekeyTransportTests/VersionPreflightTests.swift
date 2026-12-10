import Darwin
import Foundation
import XCTest
import SparekeyCore
@testable import sparekey

// A fake helper on a temporary socket records which requests reach it.
final class VersionPreflightTests: XCTestCase {
    private func requests(helperVersion: String, _ body: () throws -> Void) throws -> [String] {
        let base = "/tmp/sk-" + UUID().uuidString.prefix(8)
        try FileManager.default.createDirectory(atPath: base + "/run", withIntermediateDirectories: true)
        chmod(base, 0o700); chmod(base + "/run", 0o700)
        setenv("SPAREKEY_TEST_RUNTIME_DIR", base, 1)
        defer { unsetenv("SPAREKEY_TEST_RUNTIME_DIR"); try? FileManager.default.removeItem(atPath: base) }
        // Never reach the installed helper: stop unless the debug override took effect.
        guard Paths.socket == base + "/run/control.sock" else { throw SparekeyError("Runtime override inactive.") }
        let server = socket(AF_UNIX, SOCK_STREAM, 0)
        defer { close(server) }
        try Transport.address { address, length in
            guard Darwin.bind(server, address, length) == 0, Darwin.listen(server, 4) == 0 else { throw SparekeyError("Cannot start fake helper.") }
        }
        let reply = Data(#"{"v":1,"ok":true,"state":"unlocked","message":"unlocked","helperVersion":"\#(helperVersion)"}"#.utf8) + Data([10])
        var seen: [String] = []
        let finished = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            // Serve until no client connects for half a second.
            var ready = pollfd(fd: server, events: Int16(POLLIN), revents: 0)
            while poll(&ready, 1, 500) > 0, case let peer = accept(server, nil, nil), peer >= 0 {
                Transport.configure(peer, seconds: 2)
                if let data = try? Transport.receive(peer), let request = try? JSONDecoder().decode(Request.self, from: data) {
                    seen.append(request.command)
                }
                _ = reply.withUnsafeBytes { Darwin.write(peer, $0.baseAddress, $0.count) }
                close(peer)
            }
            finished.signal()
        }
        try body()
        finished.wait()
        return seen
    }

    func testUnlockAndProbeNeverReachAHelperFromAnotherRelease() throws {
        for command in ["unlock", "probe"] {
            let seen = try requests(helperVersion: "0.3.17") {
                XCTAssertThrowsError(try Transport.request(command)) { error in
                    XCTAssertEqual((error as? SparekeyError)?.code, "helper_version_mismatch")
                    XCTAssertTrue((error as? SparekeyError)?.description.contains("0.3.17") == true)
                    XCTAssertTrue((error as? SparekeyError)?.description.contains("sparekey setup") == true)
                }
            }
            XCTAssertEqual(seen, ["status"], command)
        }
    }

    func testLockStillReachesAnOlderHelperSoCleanupCanLock() throws {
        let seen = try requests(helperVersion: "0.3.17") {
            XCTAssertThrowsError(try Transport.request("lock", forceLock: true))
        }
        XCTAssertEqual(seen, ["lock"])
    }

    func testMatchingHelperReceivesTheCommandAfterTheCheck() throws {
        let seen = try requests(helperVersion: Release.version) {
            XCTAssertEqual(try Transport.request("unlock").state, "unlocked")
        }
        XCTAssertEqual(seen, ["status", "unlock"])
    }
}
