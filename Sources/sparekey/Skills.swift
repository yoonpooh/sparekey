import CryptoKit
import Foundation
import Darwin
import SparekeyCore

enum Skills {
    static var home: String {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["SPAREKEY_TEST_HOME"], !override.isEmpty { return override }
        #endif
        return NSHomeDirectory()
    }
    static func root(_ target: String) -> String {
        home + (target == "codex" ? "/.agents/skills/sparekey" : "/.claude/skills/sparekey")
    }
    static func detected(_ target: String) -> Bool {
        let home = home
        if target == "codex" { return FileManager.default.fileExists(atPath: home + "/.agents") || FileManager.default.fileExists(atPath: home + "/.codex") }
        return FileManager.default.fileExists(atPath: home + "/.claude")
    }
    static func title(_ target: String) -> String { target == "codex" ? "Codex skill" : "Claude Code skill" }
    static func prompt() throws -> [String] {
        guard isatty(STDIN_FILENO) == 1 else { throw SparekeyError("Choose skill targets with --agent or --skill.", code: "usage") }
        let palette = Console.palette
        func state(_ target: String) -> String { palette.dim(detected(target) ? "detected" : "not detected") }
        Console.row(.info, "Agent integration", "let an agent run sparekey for you")
        Console.line("      1  Codex skill        " + state("codex"))
        Console.line("      2  Claude Code skill  " + state("claude"))
        while true {
            guard let line = Console.ask("    Choose 1, 2, or 1,2 (Enter for none): ") else { throw SparekeyError("Skill selection cancelled.", code: "usage") }
            if let targets = SkillSelection.parsePrompt(line) { return targets }
            Console.line("    " + palette.mark(.warn) + " Enter 1, 2, 1,2, none, or press Enter.")
        }
    }
    static func confirm(_ target: String) throws -> Bool {
        guard isatty(STDIN_FILENO) == 1 else { throw SparekeyError("Existing skill differs; run in a TTY to confirm replacement.", code: "usage") }
        return Console.ask("    Replace the existing \(title(target)) and keep SKILL.md.bak? [y/N] ") == "y"
    }
    static func validateFolder(_ target: String, create: Bool) throws {
        try validateDirectory(target == "codex" ? ".agents/skills/sparekey" : ".claude/skills/sparekey", create: create)
    }
    static func validateDirectory(_ relative: String, create: Bool) throws {
        let components = relative.split(separator: "/")
        var path = home
        for component in components {
            path += "/" + String(component)
            var info = stat()
            if lstat(path, &info) != 0 {
                guard errno == ENOENT else { throw SparekeyError("Cannot inspect skill directory.") }
                if !create { return }
                try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            }
            guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid() else {
                throw SparekeyError("Skill directory is not owned by you or is a symlink.")
            }
        }
    }
    static func writtenByEarlierRelease(_ data: Data) -> Bool {
        EmbeddedSkill.earlierReleaseSHA256.contains(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
    }
    static func writtenBySparekey(_ data: Data) -> Bool {
        data == Data(EmbeddedSkill.content.utf8) || writtenByEarlierRelease(data)
    }
    enum Outcome { case installed, unchanged, upgraded, updated, declined }
    static func install(_ target: String, force: Bool) throws -> Outcome {
        guard ["codex", "claude"].contains(target) else { throw SparekeyError("Unknown skill target.", code: "usage") }
        try validateFolder(target, create: false)
        let folder = root(target), file = folder + "/SKILL.md", backup = file + ".bak"
        let new = Data(EmbeddedSkill.content.utf8)
        let current = try Paths.checkedFile(file) ? Data(contentsOf: URL(fileURLWithPath: file)) : nil
        func migratePlugin() throws {
            guard target == "codex" else { return }
            try CodexPlugin.removeInstalled()
            try validateFolder(target, create: false)
            let latest = try Paths.checkedFile(file) ? Data(contentsOf: URL(fileURLWithPath: file)) : nil
            guard latest == current else { throw SparekeyError("Skill changed during plugin removal; kept the current file. Retry installation.") }
        }
        switch SkillPlan.action(existing: current, new: new, earlierRelease: current.map(writtenByEarlierRelease) ?? false) {
        case .skip:
            try migratePlugin()
            return .unchanged
        case .create:
            try migratePlugin()
            try validateFolder(target, create: true)
            try new.write(to: URL(fileURLWithPath: file), options: .atomic)
            return .installed
        case .upgrade:
            try migratePlugin()
            try new.write(to: URL(fileURLWithPath: file), options: .atomic)
            return .upgraded
        case .replace:
            guard try force || confirm(target) else { return .declined }
            guard !(try Paths.checkedFile(backup)) else { throw SparekeyError("Backup already exists at \(backup); refusing overwrite.") }
            try migratePlugin()
            try FileManager.default.copyItem(atPath: file, toPath: backup)
            try new.write(to: URL(fileURLWithPath: file), options: .atomic)
            return .updated
        }
    }
    static func installAndReport(_ target: String, force: Bool) throws {
        let folder = Console.display(root(target))
        switch try install(target, force: force) {
        case .installed: Console.row(.ok, title(target), "installed in " + folder)
        case .unchanged: Console.row(.info, title(target), "already current")
        case .upgraded: Console.row(.ok, title(target), "updated from an earlier release")
        case .updated: Console.row(.ok, title(target), "updated; previous version saved as SKILL.md.bak")
        case .declined: Console.row(.info, title(target), "kept your existing file")
        }
        if target == "codex" { Console.line("    Start a new Codex thread to load the skill.") }
    }
    static func removeWritten() throws {
        do { try CodexPlugin.removeInstalled() }
        catch {
            Console.row(.warn, "Legacy plugin", "could not remove; kept plugin files",
                        notes: [(error as? SparekeyError)?.description ?? error.localizedDescription])
        }
        for target in ["codex", "claude"] {
            let folder = root(target), file = folder + "/SKILL.md"
            try validateFolder(target, create: false)
            if try Paths.checkedFile(file), try writtenBySparekey(Data(contentsOf: URL(fileURLWithPath: file))) {
                try FileManager.default.removeItem(atPath: file)
                if (try? FileManager.default.contentsOfDirectory(atPath: folder).isEmpty) == true { try FileManager.default.removeItem(atPath: folder) }
            }
        }
    }
}
