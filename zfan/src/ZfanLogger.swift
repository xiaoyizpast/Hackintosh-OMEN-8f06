import Foundation
import AppKit

// MARK: - Log Model

enum LogLevel: String {
    case info = "INFO"
    case warn = "WARN"
    case error = "ERR "
    case telemetry = "DATA"
}

struct LogEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let level: LogLevel
    let category: String
    let message: String

    var formattedLine: String {
        "[\(ZfanLogger.lineTimeFormatter.string(from: timestamp))] [\(level.rawValue)] [\(category)] \(message)"
    }
}

// MARK: - Thread-Safe File & Memory Logger

final class ZfanLogger {
    static let shared = ZfanLogger()

    static let lineTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return df
    }()

    private let queue = DispatchQueue(label: "com.local.zfan.logger", qos: .utility)
    private let maxMemoryEntries = 250
    private let maxFileSizeBytes: UInt64 = 2 * 1024 * 1024 // 2 MB rotation

    private var entries: [LogEntry] = []
    private var _fileLoggingEnabled: Bool = false
    private var _telemetryLoggingEnabled: Bool = false

    var onEntriesUpdated: (([LogEntry]) -> Void)?

    var logDirectoryPath: String {
        NSHomeDirectory() + "/Library/Logs/Zfan"
    }

    var logFilePath: String {
        logDirectoryPath + "/zfan.log"
    }

    var displayLogPath: String {
        "~/Library/Logs/Zfan/zfan.log"
    }

    private init() {}

    func configure(fileEnabled: Bool, telemetryEnabled: Bool) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let changed = (self._fileLoggingEnabled != fileEnabled)
            self._fileLoggingEnabled = fileEnabled
            self._telemetryLoggingEnabled = telemetryEnabled
            if fileEnabled {
                self.ensureLogFileExists()
                if changed {
                    self.appendLineToFile(LogEntry(
                        timestamp: Date(),
                        level: .info,
                        category: "Logger",
                        message: "File logging enabled (\(self.displayLogPath), telemetry=\(telemetryEnabled ? "on" : "off"))"
                    ).formattedLine)
                }
            }
        }
    }

    func log(_ level: LogLevel = .info, category: String, _ message: String) {
        let entry = LogEntry(timestamp: Date(), level: level, category: category, message: message)
        queue.async { [weak self] in
            guard let self = self else { return }
            if level == .telemetry && !self._telemetryLoggingEnabled {
                return
            }
            self.entries.append(entry)
            if self.entries.count > self.maxMemoryEntries {
                self.entries.removeFirst(self.entries.count - self.maxMemoryEntries)
            }
            if self._fileLoggingEnabled {
                self.appendLineToFile(entry.formattedLine)
            }
            let snapshot = self.entries
            DispatchQueue.main.async {
                self.onEntriesUpdated?(snapshot)
            }
        }
    }

    func info(_ category: String, _ message: String) {
        log(.info, category: category, message)
    }

    func warn(_ category: String, _ message: String) {
        log(.warn, category: category, message)
    }

    func error(_ category: String, _ message: String) {
        log(.error, category: category, message)
    }

    func telemetry(_ message: String) {
        log(.telemetry, category: "Telemetry", message)
    }

    func recentEntriesSync(limit: Int = 120) -> [LogEntry] {
        queue.sync {
            Array(entries.suffix(limit))
        }
    }

    func recentTextSync(limit: Int = 120) -> String {
        let slice = recentEntriesSync(limit: limit)
        if slice.isEmpty { return "(暂无日志记录)" }
        return slice.map { $0.formattedLine }.joined(separator: "\n")
    }

    func clearLogs(completion: (() -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.entries.removeAll()
            let fm = FileManager.default
            if fm.fileExists(atPath: self.logFilePath) {
                try? "".write(toFile: self.logFilePath, atomically: true, encoding: .utf8)
            }
            let rotated = self.logFilePath + ".1"
            if fm.fileExists(atPath: rotated) {
                try? fm.removeItem(atPath: rotated)
            }
            let snapshot = self.entries
            DispatchQueue.main.async {
                self.onEntriesUpdated?(snapshot)
                completion?()
            }
        }
    }

    func flushMemoryToFileIfNeeded(completion: ((String) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.ensureLogFileExists()
            let fm = FileManager.default
            let attrs = try? fm.attributesOfItem(atPath: self.logFilePath)
            let size = (attrs?[.size] as? NSNumber)?.uint64Value ?? 0
            if size == 0 && !self.entries.isEmpty {
                let dump = self.entries.map { $0.formattedLine }.joined(separator: "\n") + "\n"
                try? dump.write(toFile: self.logFilePath, atomically: true, encoding: .utf8)
            }
            let path = self.logFilePath
            DispatchQueue.main.async {
                completion?(path)
            }
        }
    }

    private func ensureLogFileExists() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: logDirectoryPath) {
            try? fm.createDirectory(atPath: logDirectoryPath, withIntermediateDirectories: true)
        }
        if !fm.fileExists(atPath: logFilePath) {
            fm.createFile(atPath: logFilePath, contents: nil)
        }
    }

    private func appendLineToFile(_ line: String) {
        ensureLogFileExists()
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: logFilePath),
           let size = (attrs[.size] as? NSNumber)?.uint64Value,
           size >= maxFileSizeBytes {
            let rotated = logFilePath + ".1"
            try? fm.removeItem(atPath: rotated)
            try? fm.moveItem(atPath: logFilePath, toPath: rotated)
            fm.createFile(atPath: logFilePath, contents: nil)
        }
        guard let data = (line + "\n").data(using: .utf8),
              let handle = FileHandle(forWritingAtPath: logFilePath) else { return }
        defer { try? handle.close() }
        do {
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            // Best-effort file logging; never crash UI
        }
    }
}
