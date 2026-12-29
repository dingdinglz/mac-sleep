import Darwin
import Foundation
import Testing

@testable import SleepCore

struct AdminChannelTests {
    @Test func socketLosesAuthorizationImmediatelyOnPeerExit() throws {
        var sockets = [Int32](repeating: -1, count: 2)
        try #require(socketpair(AF_UNIX, SOCK_STREAM, 0, &sockets) == 0)
        let channel = try LocalChannel(descriptor: sockets[0])
        #expect(channel.isOpen)
        Darwin.close(sockets[1])
        #expect(!channel.isOpen)
        #expect(throws: SleepError.self) { try channel.writeLine("ignored") }
        channel.close()
        #expect(!channel.isOpen)
    }

    @Test func validatesPowerRequestBoundaries() throws {
        #expect(try PowerCommand.disableSleep(true).message() == "sleep 1")
        #expect(try PowerCommand.disableSleep(false).message() == "sleep 0")
        #expect(try PowerCommand.battery(5).message() == "battery 5")
        #expect(try PowerCommand.adapter(11).message() == "adapter 11")
        #expect(throws: SleepError.self) { try PowerCommand.battery(-1).message() }
        #expect(throws: SleepError.self) { try PowerCommand.adapter(1_000_000_000).message() }
    }

    @Test func authorizationScriptCompilesWithoutRunning() throws {
        var error: NSDictionary?
        let script = try #require(NSAppleScript(source: AdminSession.authorizationScript))
        try #require(script.compileAndReturnError(&error))
        #expect(error == nil)
    }

    @Test func privateSocketSessionUsesFixedCommandsAndExitsOnEOF() throws {
        // Exercise the actual zsh script and osascript transport as the current
        // (unprivileged) user. Replace only the pmset endpoint with a recorder.
        let listener = try PrivateListener()
        defer { listener.close() }
        let directory = URL(fileURLWithPath: listener.path).deletingLastPathComponent()
        let attrs = try FileManager.default.attributesOfItem(atPath: directory.path)
        #expect(attrs[.posixPermissions] as? Int == 0o700)

        let recorder = directory.appendingPathComponent("record")
        let log = directory.appendingPathComponent("test.log")
        defer {
            try? FileManager.default.removeItem(at: recorder)
            try? FileManager.default.removeItem(at: log)
        }
        let stub = """
            #!/bin/sh
            echo "$*" >> '\(log.path)'
            [ "$*" != "-b displaysleep 42" ]
            """
        try stub.write(to: recorder, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: recorder.path)
        let command = AdminSession.command(endpoint: listener.path)
            .replacingOccurrences(of: "/usr/bin/pmset", with: recorder.path)
        try #require(!command.contains("/usr/bin/pmset"))
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", "on run argv\ndo shell script (item 1 of argv)\nend run", command]
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        let channel = try listener.acceptWorker(from: process, requiredUID: getuid())
        defer { channel.close() }
        try #require(try channel.readLine() == "READY")
        if ProcessInfo.processInfo.environment["MACSLEEP_CHECK_LONG_SESSION"] == "1" {
            // Optional endurance check. Keep a real, non-root osascript and
            // zsh session idle beyond a five-minute authentication grace period.
            try channel.writeLine("sleep 2")
            try #require(try channel.readLine() == "INVALID")
            Thread.sleep(forTimeInterval: 310)
            try #require(process.isRunning && channel.isOpen)
        }
        for (request, reply) in [
            ("sleep 1", "OK"), ("battery 0", "OK"), ("adapter 0", "OK"),
            ("sleep 0", "OK"), ("adapter 17", "OK"), ("battery 42", "FAIL"),
            ("sleep 2", "INVALID"), ("adapter -10", "INVALID"), ("", "INVALID"),
            ("battery 1; exit", "INVALID"), ("battery 1 2", "INVALID"),
            ("arbitrary command", "INVALID"), ("adapter 1000000000", "INVALID"),
            ("battery 9", "OK"),
        ] {
            try channel.writeLine(request)
            #expect(try channel.readLine() == reply)
        }
        let logged = try String(contentsOf: log, encoding: .utf8)
        #expect(
            logged.split(separator: "\n") == [
                "disablesleep 1", "-b displaysleep 0", "-c displaysleep 0",
                "disablesleep 0", "-c displaysleep 17", "-b displaysleep 42", "-b displaysleep 9",
            ])
        channel.close()
        for _ in 0..<100 where process.isRunning { Thread.sleep(forTimeInterval: 0.02) }
        try #require(!process.isRunning)
        #expect(process.terminationStatus == 0)
    }

    @Test func cancelledAuthorizationIsNotAnActiveSession() throws {
        let listener = try PrivateListener()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/false")
        try process.run()
        #expect(throws: SleepError.self) { try listener.acceptWorker(from: process, requiredUID: 0) }
        listener.close()
        #expect(!FileManager.default.fileExists(atPath: listener.path))
        let admin = AdminSession()
        #expect(!admin.isConnected)
        #expect(throws: SleepError.self) { try admin.perform(.disableSleep(true)) }
    }
}
