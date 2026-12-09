import Foundation
import Testing

@testable import PersonifyCore

@Test func openSendsOnePercentBecauseZeroIsIgnored() throws {
    #expect(PersonifyWrite.quickClosedPercent(0) == 1)
    #expect(PersonifyWrite.quickClosedPercent(-4) == 1)
    #expect(PersonifyWrite.quickClosedPercent(100) == 100)
    #expect(PersonifyWrite.quickClosedPercent(38) == 38)
    #expect(PersonifyWrite.quickClosedPercent(3) == 3)

    let ignored = try #require(PersonifyWrite.blindClosed(number: 1, percent: 0))
    let open = try #require(PersonifyWrite.blindClosed(number: 1, percent: PersonifyWrite.quickClosedPercent(0)))
    let at38 = try #require(PersonifyWrite.blindClosed(number: 1, percent: 38))
    let at3 = try #require(PersonifyWrite.blindClosed(number: 1, percent: 3))
    let close = try #require(PersonifyWrite.blindClosed(number: 1, percent: PersonifyWrite.quickClosedPercent(100)))
    #expect(Hex.encode(ignored) == "0202100000000000")
    #expect(Hex.encode(open) == "020210000000803f")
    #expect(Hex.encode(at38) == "0202100000001842")
    #expect(Hex.encode(at3) == "0202100000004040")
    #expect(Hex.encode(close) == "020210000000c842")

    let openGroup5 = try #require(PersonifyWrite.blindClosed(number: 5, percent: PersonifyWrite.quickClosedPercent(0)))
    #expect(Hex.encode(openGroup5) == "020250000000803f")
    #expect(openGroup5[2] == 0x50)
    #expect(open[2] == 0x10)
}

@Test func aLaterBlindReadReplacesTheGroupList() {
    let first = blindRecords(present: [5: 10, 6: 10, 7: 10, 8: 10])
    let opened = RoomControlBook.apply(shortUUID: "00020003", data: first, to: RoomControls(), controlBusy: false).0
    #expect(opened.blindGroups == [5, 6, 7, 8])
    #expect(opened.blindsClosed.keys.sorted() == [5, 6, 7, 8])

    let onlyGroupOne = blindRecords(present: [1: 38], count: 1)
    let replaced = RoomControlBook.apply(shortUUID: "00020003", data: onlyGroupOne, to: opened, controlBusy: false).0
    #expect(replaced.blindGroups == [1])
    #expect(replaced.blindsClosed.keys.sorted() == [1])
    #expect(replaced.measuredBlinds.keys.sorted() == [1])
    #expect(replaced.blindsClosed[1] == 38)
    #expect(replaced.blindsClosed[5] == nil)

    let backToHighGroups = blindRecords(present: [5: 10, 6: 10, 7: 10, 8: 10])
    let restored = RoomControlBook.apply(shortUUID: "00020003", data: backToHighGroups, to: replaced, controlBusy: false).0
    #expect(restored.blindGroups == [5, 6, 7, 8])
    #expect(restored.blindsClosed[1] == nil)

    var commanded = opened
    commanded.blindsClosed[5] = 1
    let busy = RoomControlBook.apply(shortUUID: "00020003", data: onlyGroupOne, to: commanded, controlBusy: true).0
    #expect(busy.blindGroups == [1])
    #expect(busy.blindsClosed[5] == nil)
    #expect(busy.measuredBlinds[1] == 38)
}

@Test func changingRoomsDropsADeferredSend() {
    let queued = PendingRoomSend(roomID: "room-a", frames: [Data([0x02])], spacingMilliseconds: 60)
    let other = queued.cleared(forRoomChangeTo: "room-b")
    #expect(other.frames.isEmpty)
    #expect(other.spacingMilliseconds == 0)
    #expect(other.roomID == "room-b")
    let same = queued.cleared(forRoomChangeTo: "room-a")
    #expect(same.frames == queued.frames)
    #expect(same.spacingMilliseconds == 60)
}

@Test func resettingTheLinkClearsConnectionState() {
    let live = TransportView(
        connectedID: "room-a",
        connectingID: nil,
        serviceCount: 4,
        writeCharacteristicPresent: true
    )
    let reset = live.reset()
    #expect(reset.connectedID == nil)
    #expect(reset.connectingID == nil)
    #expect(reset.serviceCount == 0)
    #expect(reset.writeCharacteristicPresent == false)
    #expect(LinkRecovery.unsent(openedRoomID: "room-a") == .reconnect(roomID: "room-a"))
    #expect(LinkRecovery.unsent(openedRoomID: nil) == .stuck(message: LinkRecovery.droppedBeforeSend))
    #expect(LinkRecovery.shouldReconnectOpenedRoom(
        openedRoomID: "room-a",
        connectedID: nil,
        connectingID: nil,
        peripheralKnown: true
    ))
    #expect(LinkRecovery.shouldReconnectOpenedRoom(
        openedRoomID: "room-a",
        connectedID: nil,
        connectingID: "room-a",
        peripheralKnown: true
    ) == false)
    #expect(LinkRecovery.shouldReconnectOpenedRoom(
        openedRoomID: "room-a",
        connectedID: nil,
        connectingID: nil,
        peripheralKnown: false
    ) == false)
}

@Test func liveReadLogIncludesHexAndRecordCount() {
    var blinds = Data(count: 32)
    blinds[0] = 0x00
    blinds[1] = 0x00
    blinds[2] = 0x18
    blinds[3] = 0x42
    blinds[16] = 0x00
    blinds[17] = 0x00
    blinds[18] = 0xC0
    blinds[19] = 0x7F
    let line = LiveReadLog.line(shortUUID: "00020003", data: blinds)
    #expect(line == "read 00020003 bytes=32 records=2 groups=1 hex=000018420000000000000000000000000000c07f000000000000000000000000")
    let climate = Data([0x01, 0x02])
    #expect(LiveReadLog.line(shortUUID: "00020001", data: climate) == "read 00020001 bytes=2 records=1 hex=0102")
    #expect(LiveReadLog.line(shortUUID: "00020002", data: climate) == "read 00020002 bytes=2 records=1 hex=0102")
    #expect(LiveReadLog.line(shortUUID: "00000004", data: climate) == nil)
}

private func blindRecords(present: [Int: Double], count: Int = 8) -> Data {
    var data = Data(count: count * 16)
    for record in 0..<count {
        let number = record + 1
        if let percent = present[number] {
            var bits = Float(percent).bitPattern
            for offset in 0..<4 {
                data[record * 16 + offset] = UInt8(bits & 0xFF)
                bits >>= 8
            }
        } else {
            data[record * 16] = 0x00
            data[record * 16 + 1] = 0x00
            data[record * 16 + 2] = 0xC0
            data[record * 16 + 3] = 0x7F
        }
    }
    return data
}
