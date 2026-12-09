import Foundation

/// One blind command: which groups are written, and what a refusal does to the rest.
///
/// A light, fan, climate, or single-group write is not a sequence. The session
/// keeps the old stop-on-error behavior for those. All, when the room has more
/// than one group, keeps going after a refusal so a rejected group cannot drop
/// the frames behind it.
public struct BlindSequence: Equatable, Sendable {
    public struct Frame: Equatable, Sendable {
        public var group: Int
        public var payload: Data

        public init(group: Int, payload: Data) {
            self.group = group
            self.payload = payload
        }
    }

    public enum Outcome: Equatable, Sendable {
        case sent
        case refused
    }

    public struct Record: Equatable, Sendable {
        public var group: Int
        public var outcome: Outcome

        public init(group: Int, outcome: Outcome) {
            self.group = group
            self.outcome = outcome
        }
    }

    /// What the write queue does after one frame's result.
    public enum Step: Equatable, Sendable {
        /// Later groups are still queued. A refusal does not cancel them.
        case proceed
        /// Every frame has a result. `summary` is set only when a multi-group send was refused in part or in full.
        case done(summary: String?)
        /// One frame, and it was refused. The caller keeps the single-write error path.
        case stop
    }

    /// `blindTarget` for All. Open and Close put the chip back here.
    public static let allTarget = 0

    public var frames: [Frame]
    public private(set) var records: [Record]

    public init(frames: [Frame]) {
        self.frames = frames
        self.records = []
    }

    /// True when one refusal must leave the remaining frames queued.
    public var continuesAfterRefusal: Bool { frames.count > 1 }

    /// All writes exactly the known groups, in that order.
    /// `[2, 3]` does not gain a group 1 frame. A nil or empty list still uses
    /// the group-1 fallback from `BlindReadWatch.allWriteGroups`: the command
    /// is not held for another 00020003 read, because that read and these writes
    /// share one ATT procedure.
    public static func all(percent: Double, knownGroups: [Int]?) -> BlindSequence {
        let groups = BlindReadWatch.allWriteGroups(knownGroups)
        let frames = groups.compactMap { group -> Frame? in
            guard let payload = PersonifyWrite.blindClosed(number: group, percent: percent) else { return nil }
            return Frame(group: group, payload: payload)
        }
        return BlindSequence(frames: frames)
    }

    /// The queue policy for frames already built. Nil unless every frame is a
    /// blind frame and there is more than one, which is the only case that
    /// continues after a refusal.
    public static func multiGroup(from payloads: [Data]) -> BlindSequence? {
        guard payloads.count > 1 else { return nil }
        var frames: [Frame] = []
        frames.reserveCapacity(payloads.count)
        for payload in payloads {
            guard let group = PersonifyWrite.blindGroup(of: payload) else { return nil }
            frames.append(Frame(group: group, payload: payload))
        }
        return BlindSequence(frames: frames)
    }

    /// Record the next frame, in queue order.
    public mutating func record(_ outcome: Outcome) -> Step {
        let index = records.count
        guard frames.indices.contains(index) else {
            return .done(summary: failureSummary)
        }
        records.append(Record(group: frames[index].group, outcome: outcome))
        if outcome == .refused, !continuesAfterRefusal {
            return .stop
        }
        if records.count < frames.count {
            return .proceed
        }
        return .done(summary: failureSummary)
    }

    /// Banner copy once every frame has a result. Nil when they all succeeded,
    /// and nil for a single frame so that path can keep its short toast.
    public var failureSummary: String? {
        guard continuesAfterRefusal, records.count == frames.count else { return nil }
        let refused = records.filter { $0.outcome == .refused }.map(\.group)
        guard !refused.isEmpty else { return nil }
        let sent = records.filter { $0.outcome == .sent }.map(\.group)
        return Self.summary(refused: refused, sent: sent)
    }

    /// "Group 1 refused, groups 2 and 3 sent". Order is the order the frames were attempted.
    public static func summary(refused: [Int], sent: [Int]) -> String {
        let refusedClause = "\(series(refused, capitalized: true)) refused"
        guard !sent.isEmpty else { return refusedClause }
        return "\(refusedClause), \(series(sent, capitalized: false)) sent"
    }

    /// Open and Close launch with the chip that is showing, then the chip returns to All.
    public static func targetAfterQuickAction(_: Int) -> Int {
        allTarget
    }

    private static func series(_ groups: [Int], capitalized: Bool) -> String {
        let noun: String
        if groups.count == 1 {
            noun = capitalized ? "Group" : "group"
        } else {
            noun = capitalized ? "Groups" : "groups"
        }
        return "\(noun) \(list(groups))"
    }

    private static func list(_ groups: [Int]) -> String {
        let words = groups.map(String.init)
        switch words.count {
        case 0:
            return ""
        case 1:
            return words[0]
        case 2:
            return "\(words[0]) and \(words[1])"
        default:
            let head = words.dropLast().joined(separator: ", ")
            return "\(head), and \(words[words.count - 1])"
        }
    }
}
