import Foundation

struct AppLogger {
    static let logURL = URL(fileURLWithPath: "/tmp/mediacenter_debug.log")
    
    static func log(_ message: String) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] \(message)\n"
        print(line, terminator: "")
        if let data = line.data(using: .utf8) {
            if let handle = try? FileHandle(forWritingTo: logURL) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            } else {
                try? data.write(to: logURL)
            }
        }
    }
    
    static func clear() {
        try? FileManager.default.removeItem(at: logURL)
    }
}
