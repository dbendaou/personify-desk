import Foundation

/// A command queued because the room was not writable yet.
public struct PendingRoomSend: Equatable, Sendable {
    public var roomID: String?
    public var frames: [Data]
    public var spacingMilliseconds: Int

    public init(roomID: String?, frames: [Data], spacingMilliseconds: Int) {
        self.roomID = roomID
        self.frames = frames
        self.spacingMilliseconds = spacingMilliseconds
    }

    /// Changing rooms drops a command that was queued for the previous room.
    public func cleared(forRoomChangeTo newRoom: String) -> PendingRoomSend {
        guard roomID != newRoom else { return self }
        return PendingRoomSend(roomID: newRoom, frames: [], spacingMilliseconds: 0)
    }
}

/// What the desk shows for the open link. `reset()` is the state after the session drops GATT.
public struct TransportView: Equatable, Sendable {
    public var connectedID: String?
    public var connectingID: String?
    public var serviceCount: Int
    public var writeCharacteristicPresent: Bool

    public init(connectedID: String?, connectingID: String?, serviceCount: Int, writeCharacteristicPresent: Bool) {
        self.connectedID = connectedID
        self.connectingID = connectingID
        self.serviceCount = serviceCount
        self.writeCharacteristicPresent = writeCharacteristicPresent
    }

    public func reset() -> TransportView {
        TransportView(connectedID: nil, connectingID: nil, serviceCount: 0, writeCharacteristicPresent: false)
    }
}

/// What to do when a write finds no live characteristic.
public enum LinkRecovery {
    public static let droppedBeforeSend = "The link dropped before this was sent."

    public enum Unsent: Equatable, Sendable {
        case reconnect(roomID: String)
        case stuck(message: String)
    }

    public static func unsent(openedRoomID: String?) -> Unsent {
        if let openedRoomID, !openedRoomID.isEmpty {
            return .reconnect(roomID: openedRoomID)
        }
        return .stuck(message: droppedBeforeSend)
    }

    /// Reconnect the room the user has open after a drop, even when its advertisement
    /// is older than the in-range window. A connected controller often stops advertising,
    /// and this link has been seen to drop near 98s, which is longer than that window.
    public static func shouldReconnectOpenedRoom(
        openedRoomID: String?,
        connectedID: String?,
        connectingID: String?,
        peripheralKnown: Bool
    ) -> Bool {
        guard peripheralKnown, connectedID == nil, connectingID == nil, let openedRoomID, !openedRoomID.isEmpty else {
            return false
        }
        return true
    }
}

/// One-line description of a 00020001, 00020002, or 00020003 read.
public enum LiveReadLog {
    public static func line(shortUUID: String, data: Data) -> String? {
        switch shortUUID {
        case "00020001", "00020002":
            return "read \(shortUUID) bytes=\(data.count) records=1 hex=\(Hex.encode(data))"
        case "00020003":
            let records = data.count / 16
            let groups = LiveRoomReading.blindGroups(data).map(String.init).joined(separator: ",")
            return "read 00020003 bytes=\(data.count) records=\(records) groups=\(groups) hex=\(Hex.encode(data))"
        default:
            return nil
        }
    }
}
