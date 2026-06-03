import Foundation

actor Logger {
    static let shared = Logger()

    private let logFileURL: URL
    private let dateFormatter: DateFormatter

    private init() {
        let logsDirectory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/claude-meter/logs")

        try? FileManager.default.createDirectory(at: logsDirectory, withIntermediateDirectories: true)

        let dateString = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        logFileURL = logsDirectory.appendingPathComponent("claudemeter-\(dateString).log")

        Logger.pruneOldLogs(in: logsDirectory, keeping: 10)

        dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"

        Task {
            await log("ClaudeMeter started", level: .info)
            await log("Log file: \(logFileURL.path)", level: .info)
            await log("macOS Version: \(ProcessInfo.processInfo.operatingSystemVersionString)", level: .info)
        }
    }

    enum LogLevel: String {
        case debug = "DEBUG"
        case info = "INFO"
        case warning = "WARNING"
        case error = "ERROR"
    }

    func log(_ message: String, level: LogLevel = .info, file: String = #file, function: String = #function, line: Int = #line) {
        let timestamp = dateFormatter.string(from: Date())
        let fileName = (file as NSString).lastPathComponent
        let logMessage = "[\(timestamp)] [\(level.rawValue)] [\(fileName):\(line) \(function)] \(message)\n"

        // Print to console
        print(logMessage, terminator: "")

        // Write to file
        if let data = logMessage.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logFileURL.path) {
                if let fileHandle = try? FileHandle(forWritingTo: logFileURL) {
                    fileHandle.seekToEndOfFile()
                    fileHandle.write(data)
                    try? fileHandle.close()
                }
            } else {
                try? data.write(to: logFileURL)
            }
        }
    }

    nonisolated func getLogFilePath() -> String {
        return logFileURL.path
    }

    // Delete old log files, keeping only the most recent `count` ones.
    private static func pruneOldLogs(in directory: URL, keeping count: Int) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles
        ) else { return }

        let logs = files
            .filter { $0.pathExtension == "log" }
            .sorted {
                let lhs = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let rhs = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return lhs > rhs
            }

        for log in logs.dropFirst(count) {
            try? FileManager.default.removeItem(at: log)
        }
    }
}
