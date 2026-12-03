import AppKit
import ApplicationServices
import IOKit.pwr_mgt
import Security
import SystemConfiguration
import SparekeyCore
import Darwin
import OSLog

enum Screen {
    static func displayAsleep() -> Bool { CGDisplayIsAsleep(CGMainDisplayID()) != 0 }

    static func wakeDisplay() -> IOPMAssertionID? {
        var activity: IOPMAssertionID = 0
        guard IOPMAssertionDeclareUserActivity("sparekey display recovery" as CFString,
                                               kIOPMUserActiveRemote, &activity) == kIOReturnSuccess else { return nil }
        return activity
    }

    static func confirmDisplayReady() throws {
        var locked = try locked()
        var asleep = displayAsleep()
        if DisplayContinuityPolicy.needsPostUnlockWake(locked: locked, displayAsleep: asleep) {
            guard let activity = wakeDisplay() else {
                throw SparekeyError("Could not wake the display after unlock.", code: "unlock_not_confirmed")
            }
            defer { IOPMAssertionRelease(activity) }
            let deadline = ProcessInfo.processInfo.systemUptime + 1.5
            repeat {
                Thread.sleep(forTimeInterval: 0.1)
                locked = try self.locked()
                asleep = displayAsleep()
                if DisplayContinuityPolicy.isReady(locked: locked, displayAsleep: asleep) { return }
            } while ProcessInfo.processInfo.systemUptime < deadline
        }
        guard DisplayContinuityPolicy.isReady(locked: locked, displayAsleep: asleep) else {
            throw SparekeyError("Unlock was not confirmed with the display awake. No retry was submitted.",
                                code: "unlock_not_confirmed")
        }
    }
    struct Snapshot {
        let pid: pid_t
        let started: UInt64
        let microseconds: UInt64
        let elements: [AXUIElement]
        let nodes: [LoginNode]
        let ownLabel: Bool
    }

    static func locked() throws -> Bool {
        var uid: uid_t = 0, gid: gid_t = 0
        guard SCDynamicStoreCopyConsoleUser(nil, &uid, &gid) != nil, uid == getuid(),
              let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              (session[kCGSessionUserIDKey as String] as? NSNumber)?.uint32Value == getuid(),
              session[kCGSessionOnConsoleKey as String] as? Bool == true,
              session[kCGSessionLoginDoneKey as String] as? Bool == true else {
            throw SparekeyError("Cannot verify the current GUI session. A logged-in console user is required.", code: "no_console_session")
        }
        return try LockState.parseValidatedSessionFlag(session["CGSSessionScreenIsLocked"])
    }

    static func lock() throws {
        let initiallyLocked = try locked()
        guard AXIsProcessTrusted() else {
            throw SparekeyError("Accessibility permission is missing. Enable the stable Sparekey copy in System Settings.", code: "accessibility_missing")
        }
        // Apple's documented Lock Screen shortcut. Never read a credential here.
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 12, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 12, keyDown: false) else {
            throw SparekeyError("Could not create the lock-screen shortcut.")
        }
        down.flags = [.maskControl, .maskCommand]
        up.flags = [.maskControl, .maskCommand]
        func waitForLock() throws -> Bool {
            let deadline = ProcessInfo.processInfo.systemUptime + 5
            repeat {
                if try locked() { return true }
                Thread.sleep(forTimeInterval: 0.1)
            } while ProcessInfo.processInfo.systemUptime < deadline
            return false
        }
        try LockCommandPolicy.run(initiallyLocked: initiallyLocked, sendShortcut: {
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }, confirm: {
            try waitForLock()
        }, immediate: {
            guard let framework = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_NOW) else {
                throw SparekeyError("Immediate lock function is unavailable.", code: "lock_not_confirmed")
            }
            defer { dlclose(framework) }
            guard let symbol = dlsym(framework, "SACLockScreenImmediate") else {
                throw SparekeyError("Immediate lock function is unavailable.", code: "lock_not_confirmed")
            }
            typealias LockFunction = @convention(c) () -> Void
            unsafeBitCast(symbol, to: LockFunction.self)()
        })
    }

    static func value(_ element: AXUIElement, _ name: String) throws -> CFTypeRef? {
        var result: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, name as CFString, &result)
        if status == .noValue || status == .attributeUnsupported { return nil }
        guard status == .success else { throw SparekeyError("Cannot inspect the login screen (AXError \(status.rawValue)).", transient: true) }
        return result
    }

    static func windowMetadata(_ window: AXUIElement) throws -> LoginWindow {
        AXUIElementSetMessagingTimeout(window, 0.2)
        let root = LoginNode(role: try value(window, kAXRoleAttribute) as? String ?? "",
                             subrole: try value(window, kAXSubroleAttribute) as? String ?? "",
                             identifier: try value(window, kAXIdentifierAttribute) as? String ?? "")
        let modal = try value(window, kAXModalAttribute) as? Bool
        let children = try value(window, kAXChildrenAttribute) as? [AXUIElement]
        var actions: CFArray?
        let status = AXUIElementCopyActionNames(window, &actions)
        guard [.success, .noValue, .attributeUnsupported].contains(status) else {
            throw SparekeyError("Cannot inspect login window actions.", transient: true)
        }
        return LoginWindow(root: root, modal: modal, childCount: children?.count,
                           actionCount: (actions as? [String])?.count)
    }

    static func snapshot() throws -> Snapshot {
        guard AXIsProcessTrusted() else {
            throw SparekeyError("Accessibility permission is missing. Add the stable Sparekey copy in System Settings > Privacy & Security > Accessibility.", code: "accessibility_missing")
        }
        guard try locked() else { throw SparekeyError("The screen is already unlocked.", code: "already_unlocked") }
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.bundleIdentifier == "com.apple.loginwindow"
                && $0.executableURL?.path == "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow"
        }
        guard apps.count == 1, let app = apps.first else { throw SparekeyError("Cannot identify Apple's loginwindow.", code: "login_window_unsupported") }
        var info = proc_bsdinfo()
        guard proc_pidinfo(app.processIdentifier, PROC_PIDTBSDINFO, 0, &info,
                          Int32(MemoryLayout<proc_bsdinfo>.size)) == MemoryLayout<proc_bsdinfo>.size,
              info.pbi_uid == getuid(), info.pbi_start_tvsec > 0 else {
            throw SparekeyError("The login process does not match the current user.", code: "login_window_unsupported")
        }
        var code: SecCode?, requirement: SecRequirement?
        SecRequirementCreateWithString("identifier \"com.apple.loginwindow\" and anchor apple" as CFString, [], &requirement)
        guard let requirement,
              SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributePid: app.processIdentifier] as CFDictionary, [], &code) == errSecSuccess,
              let code, SecCodeCheckValidity(code, [], requirement) == errSecSuccess else {
            throw SparekeyError("The login process signature could not be verified.", code: "login_window_unsupported")
        }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.2)
        let windows = try value(root, kAXWindowsAttribute) as? [AXUIElement]
        guard let windows, windows.count <= 8 else {
            throw SparekeyError("Unsupported login window layout (window count \(windows.map { String($0.count) } ?? "unavailable"); inspection limit 8). No password was submitted.", code: "login_window_unsupported", transient: true)
        }
        var elements: [AXUIElement] = [], nodes: [LoginNode] = []
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        let metadata = try windows.map { window in
            guard ProcessInfo.processInfo.systemUptime < deadline else {
                throw SparekeyError("Login window inspection exceeded its time budget.", code: "login_window_unsupported", transient: true)
            }
            return try windowMetadata(window)
        }
        let selected = try LoginWindowPolicy.select(in: metadata)
        func visit(_ element: AXUIElement, parent: Int?, depth: Int) throws {
            guard depth < 12 else {
                throw SparekeyError("Login screen inspection exceeded its depth limit.", code: "login_window_unsupported", transient: true)
            }
            guard nodes.count < 256 else {
                throw SparekeyError("Login screen inspection exceeded its node count limit.", code: "login_window_unsupported", transient: true)
            }
            guard ProcessInfo.processInfo.systemUptime < deadline else {
                throw SparekeyError("Login screen inspection exceeded its time budget.", code: "login_window_unsupported", transient: true)
            }
            guard !elements.contains(where: { CFEqual($0, element) }) else {
                throw SparekeyError("Login screen inspection encountered a duplicate element.", code: "login_window_unsupported", transient: true)
            }
            AXUIElementSetMessagingTimeout(element, 0.2)
            let role = try value(element, kAXRoleAttribute) as? String ?? ""
            let subrole = try value(element, kAXSubroleAttribute) as? String ?? ""
            let identifier = try value(element, kAXIdentifierAttribute) as? String ?? ""
            guard try value(element, kAXModalAttribute) as? Bool != true else {
                throw SparekeyError("A modal login dialog is open. Unlock manually.", code: "login_window_unsupported")
            }
            var writable: DarwinBoolean = false
            if identifier == "UserPasswordTextField" {
                guard AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &writable) == .success else {
                    throw SparekeyError("The secure password field is not writable.", code: "field_not_ready", transient: true)
                }
            }
            var actions: CFArray?
            let actionStatus = AXUIElementCopyActionNames(element, &actions)
            guard [.success, .noValue, .attributeUnsupported].contains(actionStatus) else {
                throw SparekeyError("Cannot inspect login actions.", transient: true)
            }
            let index = nodes.count
            nodes.append(LoginNode(role: role, subrole: subrole, identifier: identifier, parent: parent,
                                   enabled: try value(element, kAXEnabledAttribute) as? Bool == true,
                                   writable: writable.boolValue,
                                   pressable: (actions as? [String])?.contains(kAXPressAction) == true))
            elements.append(element)
            if let children = try value(element, kAXChildrenAttribute) as? [AXUIElement] {
                for child in children { try visit(child, parent: index, depth: depth + 1) }
            }
        }
        try visit(windows[selected], parent: nil, depth: 0)
        let ownLabel = try LoginAccountPolicy.verify(in: nodes, allowedNames: [NSUserName(), NSFullUserName()]) {
            try value(elements[$0], kAXValueAttribute) as? String
        }
        return Snapshot(pid: app.processIdentifier, started: info.pbi_start_tvsec,
                        microseconds: info.pbi_start_tvusec, elements: elements, nodes: nodes, ownLabel: ownLabel)
    }

    static func sameWindow(_ a: Snapshot, _ b: Snapshot) -> Bool {
        a.pid == b.pid && a.started == b.started && a.microseconds == b.microseconds
            && CFEqual(a.elements[0], b.elements[0])
    }

    private static func requestDisplaySleep(context: String, errorCode: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() }
        catch { throw SparekeyError("Could not start \(context).", code: errorCode) }
        let processDeadline = ProcessInfo.processInfo.systemUptime + 1.5
        while process.isRunning && ProcessInfo.processInfo.systemUptime < processDeadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            let terminateDeadline = ProcessInfo.processInfo.systemUptime + 0.15
            while process.isRunning && ProcessInfo.processInfo.systemUptime < terminateDeadline {
                Thread.sleep(forTimeInterval: 0.02)
            }
            if process.isRunning {
                _ = Darwin.kill(process.processIdentifier, SIGKILL)
                let killDeadline = ProcessInfo.processInfo.systemUptime + 0.15
                while process.isRunning && ProcessInfo.processInfo.systemUptime < killDeadline {
                    Thread.sleep(forTimeInterval: 0.02)
                }
            }
            throw SparekeyError("\(context) timed out.", code: errorCode)
        }
        guard process.terminationStatus == 0 else {
            throw SparekeyError("\(context) failed (pmset exit \(process.terminationStatus)).", code: errorCode)
        }
    }

    static func sleepAfterLock() throws {
        guard try locked() else {
            throw SparekeyError("The user unlocked the Mac. Display left on.", code: "relock_revoked")
        }
        try requestDisplaySleep(context: "Display sleep after lock", errorCode: "display_sleep_not_confirmed")
        let deadline = ProcessInfo.processInfo.systemUptime + 2.0
        repeat {
            guard try locked() else {
                throw SparekeyError("The user unlocked the Mac. No further display sleep requested.", code: "relock_revoked")
            }
            var count: UInt32 = 0
            guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { break }
            var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
            guard CGGetOnlineDisplayList(count, &displays, &count) == .success, count > 0 else { break }
            if displays.prefix(Int(count)).allSatisfy({ CGDisplayIsAsleep($0) != 0 }) { return }
            Thread.sleep(forTimeInterval: 0.05)
        } while ProcessInfo.processInfo.systemUptime < deadline
        throw SparekeyError("Mac locked, but display sleep was not confirmed. Another app or input may have woken it.",
                            code: "display_sleep_not_confirmed")
    }

    private static func revealAccount(activity: inout IOPMAssertionID, slept: inout Bool, woke: inout Bool) throws {
        if activity != 0 { IOPMAssertionRelease(activity); activity = 0 }
        try requestDisplaySleep(context: "Display sleep recovery", errorCode: "field_not_ready")
        let sleepDeadline = ProcessInfo.processInfo.systemUptime + 2.0
        repeat {
            if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { slept = true; break }
            Thread.sleep(forTimeInterval: 0.05)
        } while ProcessInfo.processInfo.systemUptime < sleepDeadline
        guard IOPMAssertionDeclareUserActivity("sparekey remote unlock recovery" as CFString,
                                               kIOPMUserActiveRemote, &activity) == kIOReturnSuccess else {
            throw SparekeyError("Could not wake the display after recovery.", code: "field_not_ready")
        }
        if slept {
            let wakeDeadline = ProcessInfo.processInfo.systemUptime + 1.0
            repeat {
                if CGDisplayIsAsleep(CGMainDisplayID()) == 0 { woke = true; break }
                Thread.sleep(forTimeInterval: 0.05)
            } while ProcessInfo.processInfo.systemUptime < wakeDeadline
        }
    }

    static func prepare() throws -> Snapshot {
        var activity: IOPMAssertionID = 0
        defer { if activity != 0 { IOPMAssertionRelease(activity) } }
        let started = ProcessInfo.processInfo.systemUptime
        var diagnostics = PreparationDiagnostics(started: started)
        defer {
            let report = diagnostics.report(now: ProcessInfo.processInfo.systemUptime)
            Logger(subsystem: "io.github.yoonpooh.sparekey", category: "preparation").info("\(report, privacy: .public)")
        }
        let ordinaryDeadline = started + 5
        // Leave room for one snapshot that starts just before the deadline and overruns it.
        let overallDeadline = started + 13.5
        let snapshotAllowance = 4.0
        var previous: Snapshot?
        var consecutive = false
        var revealed = false
        var collapsedSince: TimeInterval?
        var lastState = LoginPolicy.Preparation.waitingForAccount
        var sawOwnLabel = false
        var sawVerifiedLayout = false
        var recoveryAttempted = false, slept = false, woke = false, rebaselineNext = false
        var lastTransient: SparekeyError?
        func recoveryReport() -> String {
            "Display recovery: \(recoveryAttempted ? "attempted" : "not attempted"); slept=\(slept); woke=\(woke)."
        }
        do {
            guard IOPMAssertionDeclareUserActivity("sparekey remote unlock" as CFString,
                                                   kIOPMUserActiveRemote, &activity) == kIOReturnSuccess else {
                throw SparekeyError("Could not wake the display.")
            }
            func poll(until deadline: TimeInterval) throws -> Snapshot? {
                let effectiveDeadline = min(deadline, overallDeadline - snapshotAllowance)
                return try PreparationRetry.run(deadline: effectiveDeadline, attemptIfExpired: false,
                                                acceptLateResult: false, stopWhen: {
                    DisplayRevealPolicy.shouldRecover(elapsed: ProcessInfo.processInfo.systemUptime - started,
                                                      state: lastState, sawOwnLabel: sawOwnLabel,
                                                      attempted: recoveryAttempted, sawVerifiedLayout: sawVerifiedLayout)
                }, onTransient: { consecutive = false; collapsedSince = nil }, attempt: {
                    let current = try diagnostics.inspect { try snapshot() }
                    // A snapshot begun in time may finish late; never accept it or send Return after the phase deadline.
                    guard ProcessInfo.processInfo.systemUptime < effectiveDeadline else { return nil }
                    let state = try LoginPolicy.preparation(in: current.nodes, ownLabel: current.ownLabel)
                    sawVerifiedLayout = true
                    if let previous {
                        if rebaselineNext {
                            // Sleep/wake may recreate AX elements, but never trust a replacement loginwindow process.
                            guard previous.pid == current.pid, previous.started == current.started,
                                  previous.microseconds == current.microseconds else {
                                throw SparekeyError("The login process changed during display recovery. No password was submitted.", code: "login_window_unsupported")
                            }
                            rebaselineNext = false
                            consecutive = false
                        } else if !sameWindow(previous, current) {
                            throw SparekeyError("The login window changed during preparation. No password was submitted.", code: "login_window_unsupported")
                        }
                    }
                    sawOwnLabel = sawOwnLabel || current.ownLabel
                    if state == .ready { return current }
                    // Time an unbroken run of collapsed snapshots; anything else restarts it.
                    let observed = ProcessInfo.processInfo.systemUptime
                    if state != .collapsed { collapsedSince = nil }
                    else if !consecutive || collapsedSince == nil { collapsedSince = observed }
                    // Require two matching, verified collapsed snapshots, settled past loginwindow's own
                    // post-wake reveal, before sending Return. Sent any earlier it can submit an empty password.
                    // Never send Return to a disabled field or an unrecognized account screen.
                    if state == .collapsed, consecutive, let previous, let collapsedSince,
                       DisplayRevealPolicy.shouldSendReturn(collapsedFor: observed - collapsedSince, alreadySent: revealed),
                       previous.ownLabel, previous.nodes.count == current.nodes.count,
                       zip(previous.nodes, current.nodes).allSatisfy({
                           $0.identifier == $1.identifier && $0.role == $1.role && $0.subrole == $1.subrole
                       }),
                       try LoginPolicy.preparation(in: previous.nodes, ownLabel: previous.ownLabel) == .collapsed {
                        guard ProcessInfo.processInfo.systemUptime < effectiveDeadline else { return nil }
                        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: true),
                              let up = CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: false) else {
                            throw SparekeyError("Could not prepare the non-secret wake key.")
                        }
                        down.post(tap: .cghidEventTap); up.post(tap: .cghidEventTap)
                        revealed = true
                    }
                    previous = current
                    consecutive = true
                    lastState = state
                    return nil
                })
            }
            func phase(until deadline: TimeInterval) throws -> Snapshot? {
                lastTransient = nil
                do { return try poll(until: deadline) }
                catch let issue as SparekeyError where issue.transient {
                    lastTransient = issue
                    return nil
                }
            }
            if let ready = try phase(until: ordinaryDeadline) { return ready }
            if DisplayRevealPolicy.shouldRecover(elapsed: ProcessInfo.processInfo.systemUptime - started,
                                                 state: lastState, sawOwnLabel: sawOwnLabel,
                                                 attempted: recoveryAttempted, sawVerifiedLayout: sawVerifiedLayout) {
                recoveryAttempted = true
                try revealAccount(activity: &activity, slept: &slept, woke: &woke)
                rebaselineNext = true
                consecutive = false
                if let ready = try phase(until: ProcessInfo.processInfo.systemUptime + 4.5) { return ready }
            }
            if let lastTransient { throw lastTransient }
            switch lastState {
            case .waitingForAccount:
                throw SparekeyError("The current-account label did not become available. No password was submitted.", code: "field_not_ready")
            case .waitingForField:
                throw SparekeyError("The secure password field remained disabled or read-only. No password was submitted.", code: "field_not_ready")
            default:
                throw SparekeyError("The password field did not appear after preparing the verified account screen. No password was submitted.", code: "field_not_ready")
            }
        } catch let issue as SparekeyError {
            throw SparekeyError("\(issue.description) \(recoveryReport()) \(diagnostics.report(now: ProcessInfo.processInfo.systemUptime))", code: issue.code)
        } catch {
            throw SparekeyError("Display preparation failed. \(recoveryReport()) \(diagnostics.report(now: ProcessInfo.processInfo.systemUptime))")
        }
    }

    static func validate(_ target: Snapshot, field: Int) throws -> Snapshot {
        let next = try snapshot()
        guard target.ownLabel, next.ownLabel else { throw SparekeyError("The current-account label could not be verified. No further input was sent.", code: "login_window_unsupported") }
        let nextField = try LoginPolicy.field(in: next.nodes)
        guard sameWindow(target, next), CFEqual(target.elements[field], next.elements[nextField]) else {
            throw SparekeyError("The password field changed. No further input was sent.", code: "login_window_unsupported")
        }
        return next
    }

    static func unlock(onSubmit: () -> Void = {}, beforeFill: () throws -> Void = {}) throws {
        let target = try prepare()
        let field = try LoginPolicy.field(in: target.nodes)
        _ = try validate(target, field: field)
        try beforeFill()
        var password = try Credentials.read()
        defer { password.resetBytes(in: password.startIndex..<password.endIndex) }
        guard !password.isEmpty else { throw SparekeyError("The saved credential is invalid.", code: "credential_unavailable") }
        defer {
            if (try? validate(target, field: field)) != nil {
                _ = AXUIElementSetAttributeValue(target.elements[field], kAXValueAttribute as CFString, "" as CFString)
            }
        }
        let fillStatus: AXError
        do {
            guard let text = String(data: password, encoding: .utf8), !text.isEmpty else {
                throw SparekeyError("The saved credential is invalid.", code: "credential_unavailable")
            }
            _ = try validate(target, field: field)
            fillStatus = AXUIElementSetAttributeValue(target.elements[field], kAXValueAttribute as CFString, text as CFString)
        }
        guard fillStatus == .success else { throw SparekeyError("Could not fill the verified password field.", code: "field_not_ready") }
        let deadline = ProcessInfo.processInfo.systemUptime + 2
        var candidate: Snapshot?
        repeat {
            let next = try validate(target, field: field)
            if (try? LoginPolicy.submit(in: next.nodes)) != nil { candidate = next; break }
            Thread.sleep(forTimeInterval: 0.05)
        } while ProcessInfo.processInfo.systemUptime < deadline
        guard let candidate else { throw SparekeyError("The login button did not become ready.", code: "field_not_ready") }
        let button = try LoginPolicy.submit(in: candidate.nodes)
        let final = try validate(target, field: field)
        let finalButton = try LoginPolicy.submit(in: final.nodes)
        guard CFEqual(candidate.elements[button], final.elements[finalButton]) else {
            throw SparekeyError("The login button changed.", code: "login_window_unsupported")
        }
        onSubmit()
        let result = AXUIElementPerformAction(final.elements[finalButton], kAXPressAction as CFString)
        guard result == .success || result == .cannotComplete else { throw SparekeyError("Login submission failed.") }
        let unlockDeadline = ProcessInfo.processInfo.systemUptime + 7
        repeat {
            if try !locked() { return }
            Thread.sleep(forTimeInterval: 0.1)
        } while ProcessInfo.processInfo.systemUptime < unlockDeadline
        throw SparekeyError("Unlock was not confirmed. No retry was submitted; check the password locally.", code: "unlock_not_confirmed")
    }
}
