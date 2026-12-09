import Foundation
import Testing

@testable import PersonifyCore

@Test func aRefusedFirstGroupStillWritesTheRest() throws {
    let payloads = BlindSequence.all(percent: 0, knownGroups: [1, 2, 3]).frames.map(\.payload)
    var sequence = try #require(BlindSequence.multiGroup(from: payloads))
    #expect(sequence.frames.map(\.group) == [1, 2, 3])
    #expect(sequence.continuesAfterRefusal)

    #expect(sequence.record(.refused) == .proceed)
    #expect(sequence.frames.map(\.group) == [1, 2, 3])
    #expect(sequence.record(.sent) == .proceed)
    #expect(sequence.record(.sent) == .done(summary: "Group 1 refused, groups 2 and 3 sent"))
    #expect(sequence.failureSummary == "Group 1 refused, groups 2 and 3 sent")
}

@Test func allWithGroupsTwoAndThreeNeverWritesGroupOne() throws {
    let sequence = BlindSequence.all(percent: 0, knownGroups: [2, 3])
    #expect(sequence.frames.map(\.group) == [2, 3])
    #expect(sequence.frames.map { PersonifyWrite.blindGroup(of: $0.payload) } == [2, 3])
    let open2 = try #require(PersonifyWrite.blindClosed(number: 2, percent: 0))
    let open3 = try #require(PersonifyWrite.blindClosed(number: 3, percent: 0))
    #expect(sequence.frames.map(\.payload) == [open2, open3])
    #expect(Hex.encode(open2) == "0202200000000000")
    #expect(Hex.encode(open3) == "0202300000000000")
    let groupOne = try #require(PersonifyWrite.blindClosed(number: 1, percent: 0))
    #expect(sequence.frames.map(\.payload).contains(groupOne) == false)
}

@Test func blindFailureSummaryNamesRefusedAndSentGroups() {
    #expect(BlindSequence.summary(refused: [1], sent: [2, 3]) == "Group 1 refused, groups 2 and 3 sent")
    #expect(BlindSequence.summary(refused: [1, 2], sent: [3]) == "Groups 1 and 2 refused, group 3 sent")
    #expect(BlindSequence.summary(refused: [3], sent: [2]) == "Group 3 refused, group 2 sent")
    #expect(BlindSequence.summary(refused: [1, 2, 3], sent: []) == "Groups 1, 2, and 3 refused")

    var refused = BlindSequence.all(percent: 100, knownGroups: [1, 2, 3])
    #expect(refused.record(.refused) == .proceed)
    #expect(refused.record(.refused) == .proceed)
    #expect(refused.record(.refused) == .done(summary: "Groups 1, 2, and 3 refused"))

    var sent = BlindSequence.all(percent: 0, knownGroups: [2, 3])
    #expect(sent.record(.sent) == .proceed)
    #expect(sent.record(.sent) == .done(summary: nil))
    #expect(sent.failureSummary == nil)
}

@Test func openAndCloseResetTheBlindTargetToAll() {
    #expect(BlindSequence.allTarget == 0)
    #expect(BlindSequence.targetAfterQuickAction(0) == 0)
    #expect(BlindSequence.targetAfterQuickAction(1) == 0)
    #expect(BlindSequence.targetAfterQuickAction(3) == 0)
}

@Test func aSingleFrameAndNonBlindQueuesStopOnRefusal() throws {
    var oneGroup = BlindSequence.all(percent: 0, knownGroups: [2])
    #expect(oneGroup.continuesAfterRefusal == false)
    #expect(oneGroup.record(.refused) == .stop)
    #expect(oneGroup.failureSummary == nil)

    var unknown = BlindSequence.all(percent: 0, knownGroups: nil)
    #expect(unknown.frames.map(\.group) == [1])
    #expect(unknown.record(.refused) == .stop)

    let light = PersonifyWrite.lightLevel(100)
    #expect(PersonifyWrite.blindGroup(of: light) == nil)
    #expect(BlindSequence.multiGroup(from: [light]) == nil)
    #expect(BlindSequence.multiGroup(from: [light, PersonifyWrite.lightLevel(0)]) == nil)
    #expect(BlindSequence.multiGroup(from: [PersonifyWrite.fanSpeed(.off), PersonifyWrite.fanSpeed(.auto)]) == nil)
    let groupTwo = try #require(PersonifyWrite.blindClosed(number: 2, percent: 0))
    #expect(BlindSequence.multiGroup(from: [groupTwo, light]) == nil)
    #expect(BlindSequence.multiGroup(from: [groupTwo]) == nil)
}

@Test func blindGroupIsReadBackFromTheFrame() throws {
    let group1 = try #require(PersonifyWrite.blindClosed(number: 1, percent: 0))
    let group8 = try #require(PersonifyWrite.blindClosed(number: 8, percent: 3))
    #expect(PersonifyWrite.blindGroup(of: group1) == 1)
    #expect(PersonifyWrite.blindGroup(of: group8) == 8)
    #expect(PersonifyWrite.blindGroup(of: PersonifyWrite.lightLevel(40)) == nil)
    #expect(PersonifyWrite.blindGroup(of: PersonifyWrite.setpointOffset(0.5)) == nil)
    #expect(PersonifyWrite.blindGroup(of: Data()) == nil)
}
