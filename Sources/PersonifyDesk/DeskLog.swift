import Foundation
import os
import PersonifyCore

/// Unified logging for the desk. The subsystem is the app's bundle id so a
/// Console capture can filter on it.
///
/// Do not pass pairing codes, PINs, passkeys, or tokens. Write logs mark only
/// the device id, characteristic, group, payload, and result as public.
enum DeskLog {
    static let subsystem = "com.local.personifydesk"

    static let write = os.Logger(subsystem: subsystem, category: "write")
    static let connection = os.Logger(subsystem: subsystem, category: "connection")
    static let session = os.Logger(subsystem: subsystem, category: "session")
    static let room = os.Logger(subsystem: subsystem, category: "room")
    static let read = os.Logger(subsystem: subsystem, category: "read")

    static func logger(for kind: String) -> os.Logger {
        switch kind {
        case "write":
            return write
        case "connect", "connected", "disconnect", "error":
            return connection
        case "state", "command":
            return room
        default:
            return session
        }
    }

    /// Room names and device-supplied descriptor text stay private.
    /// Connection and write errors are operational and are public so
    /// `log stream` shows them without a private-data profile.
    static func messageIsPublic(kind: String) -> Bool {
        switch kind {
        case "connected", "rssi", "command", "descriptor":
            return false
        default:
            return true
        }
    }

    static func writeSubmit(device: String, characteristic: String, data: Data, note: String) {
        let group = groupText(data)
        let payload = Hex.encode(data)
        write.notice("write submit device=\(device, privacy: .public) characteristic=\(characteristic, privacy: .public) group=\(group, privacy: .public) payload=\(payload, privacy: .public) \(note, privacy: .public)")
    }

    static func writeResult(device: String, characteristic: String, data: Data, error: String?) {
        let group = groupText(data)
        let payload = Hex.encode(data)
        if let error {
            write.error("write failed device=\(device, privacy: .public) characteristic=\(characteristic, privacy: .public) group=\(group, privacy: .public) payload=\(payload, privacy: .public) error=\(error, privacy: .public)")
        } else {
            write.notice("write ok device=\(device, privacy: .public) characteristic=\(characteristic, privacy: .public) group=\(group, privacy: .public) payload=\(payload, privacy: .public)")
        }
    }

    private static func groupText(_ data: Data) -> String {
        PersonifyWrite.blindGroup(of: data).map(String.init) ?? "none"
    }

    static func link(_ line: String) {
        connection.notice("\(line, privacy: .public)")
    }

    static func liveRead(device: String, line: String) {
        read.notice("\(line, privacy: .public) device=\(device, privacy: .public)")
    }
}
