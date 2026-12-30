import Darwin
import Foundation

/// The entire privileged command vocabulary. There is no arbitrary command,
/// path, shell expression or preference file supplied over the connection.
enum PowerCommand: Equatable {
    case disableSleep(Bool)
    case battery(Int)
    case adapter(Int)

    func message() throws -> String {
        switch self {
        case .disableSleep(let disabled): return disabled ? "sleep 1" : "sleep 0"
        case .battery(let value), .adapter(let value):
            guard (0...999_999_999).contains(value) else {
                throw SleepError(.timerOutOfRange)
            }
            if case .battery = self { return "battery \(value)" }
            return "adapter \(value)"
        }
    }
}

/// One system authentication dialog per process lifetime. Only Apple binaries
/// execute with elevated privileges. No app-owned script is read from disk.
final class AdminSession {
    static let authorizationScript = """
        on run argv
            do shell script (item 1 of argv) with administrator privileges with prompt (item 2 of argv)
        end run
        """

    // Read from a single connected socket. EOF (also on a crash) ends the
    // worker. The shell never evaluates data read from that connection.
    static let worker = #"""
        zmodload zsh/net/socket || exit 1
        zsocket "$1" || exit 2
        channel=$REPLY
        print -r -u "$channel" -- READY || exit 3
        while IFS= read -r -u "$channel" request; do
            result=FAIL
            if [[ "$request" == "sleep 1" ]]; then
                /usr/bin/pmset disablesleep 1 && result=OK
            elif [[ "$request" == "sleep 0" ]]; then
                /usr/bin/pmset disablesleep 0 && result=OK
            elif [[ "$request" =~ '^(battery|adapter) ([0-9]{1,9})$' ]]; then
                if [[ "$match[1]" == battery ]]; then
                    /usr/bin/pmset -b displaysleep "$match[2]" && result=OK
                else
                    /usr/bin/pmset -c displaysleep "$match[2]" && result=OK
                fi
            else
                result=INVALID
            fi
            print -r -u "$channel" -- "$result" || break
        done
        """#

    static func command(endpoint: String) -> String {
        func quote(_ value: String) -> String {
            "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }
        return "/usr/bin/env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME=/var/root LC_ALL=C "
            + "/bin/zsh -dfc \(quote(worker)) -- \(quote(endpoint)) >/dev/null 2>&1"
    }

    private var task: Process?
    private var channel: LocalChannel?
    var isConnected: Bool { task?.isRunning == true && channel?.isOpen == true }

    func connect() throws {
        if isConnected { return }
        close()
        let listener = try PrivateListener()
        defer { listener.close() }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = [
            "-e", Self.authorizationScript, Self.command(endpoint: listener.path),
            AppLanguage.current[.authorizationPrompt],
        ]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try task.run()
        do {
            let channel = try listener.acceptWorker(from: task, requiredUID: 0)
            guard try channel.readLine() == "READY" else { throw LocalChannel.disconnected }
            self.channel = channel
            self.task = task
        } catch {
            if task.isRunning { task.terminate() }
            throw error
        }
    }

    func perform(_ command: PowerCommand) throws {
        guard isConnected, let channel else { throw LocalChannel.disconnected }
        let request = try command.message()
        let reply: String
        do {
            try channel.writeLine(request)
            reply = try channel.readLine()
        } catch {
            close()
            throw error
        }
        guard reply == "OK" else {
            throw SleepError(.powerRejected)
        }
    }

    func close() {
        channel?.close()
        channel = nil
        task = nil  // socket EOF lets the worker, and then osascript, exit
    }

    deinit { close() }
}
