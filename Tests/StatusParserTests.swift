import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class StatusParserTests: XCTestCase {

    func testRealTimeStatusRequestBytes() {
        XCTAssertEqual(RealTimeStatusRequest.printerStatus.commandBytes, [0x10, 0x04, 0x01])
        XCTAssertEqual(RealTimeStatusRequest.offlineCause.commandBytes, [0x10, 0x04, 0x02])
        XCTAssertEqual(RealTimeStatusRequest.errorCause.commandBytes, [0x10, 0x04, 0x03])
        XCTAssertEqual(RealTimeStatusRequest.paperSensor.commandBytes, [0x10, 0x04, 0x04])
        XCTAssertEqual(RealTimeStatusRequest.paperSensor.commandData, Data([0x10, 0x04, 0x04]))
    }

    func testIsValidStatusByteFixedBitMask() {
        XCTAssertTrue(ESCPOSStatusParser.isValidStatusByte(0x12))
        XCTAssertTrue(ESCPOSStatusParser.isValidStatusByte(0x16))
        XCTAssertTrue(ESCPOSStatusParser.isValidStatusByte(0x1A))
        XCTAssertTrue(ESCPOSStatusParser.isValidStatusByte(0x1E))
        XCTAssertTrue(ESCPOSStatusParser.isValidStatusByte(0x32))
        XCTAssertTrue(ESCPOSStatusParser.isValidStatusByte(0x52))
        XCTAssertTrue(ESCPOSStatusParser.isValidStatusByte(0x72))

        XCTAssertFalse(ESCPOSStatusParser.isValidStatusByte(0x00))
        XCTAssertFalse(ESCPOSStatusParser.isValidStatusByte(0xFF))
        XCTAssertFalse(ESCPOSStatusParser.isValidStatusByte(0x10)) // missing bit 1
        XCTAssertFalse(ESCPOSStatusParser.isValidStatusByte(0x02)) // missing bit 4
        XCTAssertFalse(ESCPOSStatusParser.isValidStatusByte(0x13)) // bit 0 set
        XCTAssertFalse(ESCPOSStatusParser.isValidStatusByte(0x92)) // bit 7 set

        for value in UInt8.min...UInt8.max {
            XCTAssertEqual(
                ESCPOSStatusParser.isValidStatusByte(value),
                (value & 0x93) == 0x12
            )
        }
    }

    func testParseRejectsInvalidByteInAnyPosition() {
        XCTAssertNil(ESCPOSStatusParser.parse(printerByte: 0x00, offlineByte: 0x12, errorByte: 0x12, paperByte: 0x12))
        XCTAssertNil(ESCPOSStatusParser.parse(printerByte: 0x12, offlineByte: 0x13, errorByte: 0x12, paperByte: 0x12))
        XCTAssertNil(ESCPOSStatusParser.parse(printerByte: 0x12, offlineByte: 0x12, errorByte: 0x92, paperByte: 0x12))
        XCTAssertNil(ESCPOSStatusParser.parse(printerByte: 0x12, offlineByte: 0x12, errorByte: 0x12, paperByte: 0xFF))
    }

    func testParseIndividualFlags() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        let online = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x12, errorByte: 0x12, paperByte: 0x12, timestamp: now
        ))
        XCTAssertEqual(online.badge, .online)
        XCTAssertTrue(online.isOnline)
        XCTAssertFalse(online.isDrawerPinHigh)
        XCTAssertFalse(online.isCoverOpen)
        XCTAssertFalse(online.isFeedButtonPressed)
        XCTAssertFalse(online.isStoppedForPaperEnd)
        XCTAssertFalse(online.isErrorFlagSet)
        XCTAssertFalse(online.hasCutterError)
        XCTAssertFalse(online.hasUnrecoverableError)
        XCTAssertFalse(online.hasAutoRecoverableError)
        XCTAssertFalse(online.isPaperNearEnd)
        XCTAssertFalse(online.isPaperOut)
        XCTAssertEqual(online.rawBytes, [0x12, 0x12, 0x12, 0x12])
        XCTAssertEqual(online.timestamp, now)

        let drawerHigh = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x16, offlineByte: 0x12, errorByte: 0x12, paperByte: 0x12
        ))
        XCTAssertTrue(drawerHigh.isDrawerPinHigh)
        XCTAssertEqual(drawerHigh.badge, .online)

        let offline = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x1A, offlineByte: 0x12, errorByte: 0x12, paperByte: 0x12
        ))
        XCTAssertFalse(offline.isOnline)
        XCTAssertEqual(offline.badge, .offline)

        let coverOpen = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x16, errorByte: 0x12, paperByte: 0x12
        ))
        XCTAssertTrue(coverOpen.isCoverOpen)
        XCTAssertEqual(coverOpen.badge, .coverOpen)

        let feedPressed = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x1A, errorByte: 0x12, paperByte: 0x12
        ))
        XCTAssertTrue(feedPressed.isFeedButtonPressed)

        let stoppedPaperEnd = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x32, errorByte: 0x12, paperByte: 0x12
        ))
        XCTAssertTrue(stoppedPaperEnd.isStoppedForPaperEnd)
        XCTAssertEqual(stoppedPaperEnd.badge, .paperOut)

        let errorFlag = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x52, errorByte: 0x12, paperByte: 0x12
        ))
        XCTAssertTrue(errorFlag.isErrorFlagSet)
        XCTAssertEqual(errorFlag.badge, .error)

        let cutterError = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x12, errorByte: 0x1A, paperByte: 0x12
        ))
        XCTAssertTrue(cutterError.hasCutterError)
        XCTAssertEqual(cutterError.badge, .error)

        let unrecoverable = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x12, errorByte: 0x32, paperByte: 0x12
        ))
        XCTAssertTrue(unrecoverable.hasUnrecoverableError)
        XCTAssertEqual(unrecoverable.badge, .error)

        let recoverable = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x12, errorByte: 0x52, paperByte: 0x12
        ))
        XCTAssertTrue(recoverable.hasAutoRecoverableError)
        XCTAssertEqual(recoverable.badge, .error)

        let nearEnd = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x12, errorByte: 0x12, paperByte: 0x1E
        ))
        XCTAssertTrue(nearEnd.isPaperNearEnd)
        XCTAssertFalse(nearEnd.isPaperOut)
        XCTAssertEqual(nearEnd.badge, .paperNearEnd)

        let paperOut = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x12, errorByte: 0x12, paperByte: 0x72
        ))
        XCTAssertTrue(paperOut.isPaperOut)
        XCTAssertEqual(paperOut.badge, .paperOut)
    }

    func testBadgePriorityOrder() throws {
        // coverOpen > paperOut > error > offline > paperNearEnd > online
        let allFaults = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x1A, offlineByte: 0x16, errorByte: 0x3A, paperByte: 0x7E
        ))
        XCTAssertEqual(allFaults.badge, .coverOpen)

        let paperOutBeatsError = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x1A, offlineByte: 0x12, errorByte: 0x32, paperByte: 0x7E
        ))
        XCTAssertEqual(paperOutBeatsError.badge, .paperOut)

        let errorBeatsOfflineAndNearEnd = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x1A, offlineByte: 0x12, errorByte: 0x1A, paperByte: 0x1E
        ))
        XCTAssertEqual(errorBeatsOfflineAndNearEnd.badge, .error)

        let offlineBeatsNearEnd = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x1A, offlineByte: 0x12, errorByte: 0x12, paperByte: 0x1E
        ))
        XCTAssertEqual(offlineBeatsNearEnd.badge, .offline)

        let nearEndBeatsOnline = try XCTUnwrap(ESCPOSStatusParser.parse(
            printerByte: 0x12, offlineByte: 0x12, errorByte: 0x12, paperByte: 0x1E
        ))
        XCTAssertEqual(nearEndBeatsOnline.badge, .paperNearEnd)
    }

    func testSimulatedAndDisconnectedStatuses() {
        XCTAssertEqual(PrinterHealthStatus.disconnected.badge, .disconnected)
        XCTAssertFalse(PrinterHealthStatus.disconnected.isOnline)

        for badge in PrinterHealthBadge.allCases {
            let simulated = PrinterHealthStatus.simulated(badge)
            XCTAssertEqual(simulated.badge, badge)
            XCTAssertFalse(badge.displayTitle.isEmpty)
            XCTAssertFalse(simulated.summaryMessage.isEmpty)
        }

        XCTAssertTrue(PrinterHealthStatus.simulated(.online).isOnline)
        XCTAssertTrue(PrinterHealthStatus.simulated(.paperNearEnd).isPaperNearEnd)
        XCTAssertTrue(PrinterHealthStatus.simulated(.paperOut).isPaperOut)
        XCTAssertTrue(PrinterHealthStatus.simulated(.coverOpen).isCoverOpen)
        XCTAssertFalse(PrinterHealthStatus.simulated(.offline).isOnline)
        XCTAssertFalse(PrinterHealthStatus.simulated(.disconnected).isOnline)
        XCTAssertEqual(PrinterHealthBadge.online.severity, .good)
        XCTAssertEqual(PrinterHealthBadge.paperNearEnd.severity, .warning)
        XCTAssertEqual(PrinterHealthBadge.paperOut.severity, .critical)
        XCTAssertEqual(PrinterHealthBadge.coverOpen.severity, .critical)
        XCTAssertEqual(PrinterHealthBadge.error.severity, .critical)
        XCTAssertEqual(PrinterHealthBadge.offline.severity, .warning)
        XCTAssertEqual(PrinterHealthBadge.disconnected.severity, .neutral)
    }
}
