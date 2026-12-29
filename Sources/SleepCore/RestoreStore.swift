import Darwin
import Foundation

protocol RestoreStore {
    func withExclusiveAccess<T>(_ body: () throws -> T) throws -> T
    func load() throws -> RestorePoint?
    func save(_ point: RestorePoint) throws
    func clear() throws
}

extension RestoreStore {
    // In-memory stores belong to one controller and are already actor-isolated.
    func withExclusiveAccess<T>(_ body: () throws -> T) throws -> T { try body() }
}

struct FileRestoreStore: RestoreStore {
    let directory: URL
    private var file: URL { directory.appendingPathComponent("restore.json") }

    init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("MacSleep", isDirectory: true)) {
        self.directory = directory
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
    }

    func withExclusiveAccess<T>(_ body: () throws -> T) throws -> T {
        // Serialize the entire read/modify/verify sequence across copies of
        // the app. A crash releases the descriptor without stale lock files.
        try ensureDirectory()
        let fd = open(directory.path, O_DIRECTORY | O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else { throw SleepError("无法打开备份目录，请检查访问权限。") }
        defer { Darwin.close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            guard errno == EWOULDBLOCK else { throw SleepError("无法锁定备份目录，请检查访问权限。") }
            throw SleepError("另一个长明进程正在切换模式，请稍后重试。")
        }
        // Do not wait for the last descriptor reference to disappear. A
        // concurrently spawning process can briefly keep a copy until exec.
        defer { flock(fd, LOCK_UN) }
        return try body()
    }

    func load() throws -> RestorePoint? {
        do {
            let data = try Data(contentsOf: file)
            let point = try JSONDecoder().decode(RestorePoint.self, from: data)
            guard point.version == 1, !point.settings.sleepDisabled else {
                throw SleepError("备份版本或内容无效。")
            }
            return point
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch {
            throw SleepError("无法读取 restore.json，已保留原文件。请检查备份后重试。")
        }
    }

    func save(_ point: RestorePoint) throws {
        try point.settings.validate()
        let fm = FileManager.default
        let staging = directory.appendingPathComponent(".\(UUID().uuidString).tmp")
        do {
            try ensureDirectory()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(point)
            // Stage and sync first. link(2) publishes atomically and cannot
            // replace another running instance's existing restore point.
            try data.write(to: staging, options: .withoutOverwriting)
            defer { try? fm.removeItem(at: staging) }
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: staging.path)
            let handle = try FileHandle(forWritingTo: staging)
            try handle.synchronize()
            try handle.close()
            guard link(staging.path, file.path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } catch {
            throw SleepError("无法安全保存原设置，未修改系统。请检查磁盘空间和现有备份。")
        }
    }

    func clear() throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            throw SleepError("设置已恢复，但备份未能清除。请检查文件权限后重试。")
        }
    }
}
