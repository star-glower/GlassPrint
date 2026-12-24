import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class QRAndBarcodeTests: XCTestCase {

    func testWiFiPayloadEscapingAndFlags() {
        let escaped = QRAndBarcodeBuilder.wifiPayload(
            ssid: "My\\Net;Name,\"1\":",
            password: "p:a\\s;s,\"w\"",
            security: .wpa,
            isHidden: true
        )
        XCTAssertEqual(
            escaped,
            "WIFI:T:WPA;S:My\\\\Net\\;Name\\,\\\"1\\\"\\:;P:p\\:a\\\\s\\;s\\,\\\"w\\\";H:true;;"
        )

        let simple = QRAndBarcodeBuilder.wifiPayload(
            ssid: "CafeGuest",
            password: "latte",
            security: .wep,
            isHidden: false
        )
        XCTAssertEqual(simple, "WIFI:T:WEP;S:CafeGuest;P:latte;;")

        let openNet = QRAndBarcodeBuilder.wifiPayload(
            ssid: "OpenLobby",
            password: "",
            security: .none,
            isHidden: false
        )
        XCTAssertEqual(openNet, "WIFI:T:nopass;S:OpenLobby;;")
    }

    func testQRCodeCommandsExactBytesAndLength() {
        let content = "https://example.com/café"
        let utf8Bytes = Array(content.utf8)
        let data = QRAndBarcodeBuilder.qrCodeCommands(
            content: content,
            moduleSize: 6,
            errorCorrection: .high,
            model: .model2
        )
        let bytes = Array(data)

        // fn 165: select model
        let fn165: [UInt8] = [0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 50, 0x00]
        // fn 167: set module size
        let fn167: [UInt8] = [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x43, 6]
        // fn 169: set error correction level (high = 51)
        let fn169: [UInt8] = [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 51]
        // fn 180: store data
        let expectedLen = utf8Bytes.count + 3
        let pL = UInt8(expectedLen & 0xFF)
        let pH = UInt8((expectedLen >> 8) & 0xFF)
        let fn180Header: [UInt8] = [0x1D, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30]
        // fn 181: print QR symbol
        let fn181: [UInt8] = [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]

        XCTAssertEqual(bytes, fn165 + fn167 + fn169 + fn180Header + utf8Bytes + fn181)

        // Verify length arithmetic directly
        let storeOffset = fn165.count + fn167.count + fn169.count
        let decodedLen = Int(bytes[storeOffset + 3]) + Int(bytes[storeOffset + 4]) * 256
        XCTAssertEqual(decodedLen, utf8Bytes.count + 3)
    }

    func testQRCodeLongPayloadHighByteLength() {
        let longContent = String(repeating: "Q", count: 300)
        let utf8Bytes = Array(longContent.utf8)
        let bytes = Array(QRAndBarcodeBuilder.qrCodeCommands(content: longContent, moduleSize: 4, errorCorrection: .medium))

        let storeOffset = 9 + 8 + 8 // fn165 (9) + fn167 (8) + fn169 (8)
        let pL = Int(bytes[storeOffset + 3])
        let pH = Int(bytes[storeOffset + 4])
        XCTAssertGreaterThan(pH, 0)
        XCTAssertEqual(pL + pH * 256, utf8Bytes.count + 3)
        XCTAssertEqual(Array(bytes.suffix(8)), [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30])
    }

    func testCode128UsesSubsetBPrefix() throws {
        let content = "ORDER-42"
        let bytes = Array(try QRAndBarcodeBuilder.barcodeCommands(
            content: content,
            symbology: .code128,
            height: 90,
            moduleWidth: 3,
            hriPosition: .below
        ))

        let expectedPrefix: [UInt8] = [
            0x1D, 0x68, 90,
            0x1D, 0x77, 3,
            0x1D, 0x48, BarcodeHRIPosition.below.rawValue,
            0x1D, 0x6B, 73,
            UInt8(content.utf8.count + 2),
            0x7B, 0x42, // {B
        ]
        XCTAssertEqual(bytes, expectedPrefix + Array(content.utf8))
    }

    func testEAN13Validation() throws {
        let ean12 = "400638133393"
        let bytes12 = Array(try QRAndBarcodeBuilder.barcodeCommands(content: ean12, symbology: .ean13))
        XCTAssertTrue(bytes12.contains(67))
        XCTAssertEqual(Array(bytes12.suffix(12)), Array(ean12.utf8))

        let ean13 = "4006381333931"
        let bytes13 = Array(try QRAndBarcodeBuilder.barcodeCommands(content: ean13, symbology: .ean13))
        XCTAssertEqual(Array(bytes13.suffix(13)), Array(ean13.utf8))

        XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "12345678901", symbology: .ean13)) { error in
            XCTAssertEqual(error as? BarcodeValidationError, .invalidEAN13Length(11))
        }
        XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "12345678901234", symbology: .ean13)) { error in
            XCTAssertEqual(error as? BarcodeValidationError, .invalidEAN13Length(14))
        }
        XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "40063813339A", symbology: .ean13)) { error in
            XCTAssertEqual(error as? BarcodeValidationError, .invalidEAN13Digits)
        }
    }

    func testUPCAValidation() throws {
        let upc11 = "03600029145"
        let bytes11 = Array(try QRAndBarcodeBuilder.barcodeCommands(content: upc11, symbology: .upca))
        XCTAssertTrue(bytes11.contains(65))
        XCTAssertEqual(Array(bytes11.suffix(11)), Array(upc11.utf8))

        let upc12 = "036000291452"
        let bytes12 = Array(try QRAndBarcodeBuilder.barcodeCommands(content: upc12, symbology: .upca))
        XCTAssertEqual(Array(bytes12.suffix(12)), Array(upc12.utf8))

        XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "1234567890", symbology: .upca)) { error in
            XCTAssertEqual(error as? BarcodeValidationError, .invalidUPCALength(10))
        }
        XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "1234567890123", symbology: .upca)) { error in
            XCTAssertEqual(error as? BarcodeValidationError, .invalidUPCALength(13))
        }
        XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "0360002914X", symbology: .upca))
    }

    func testCode39ValidationAndEmptyContentThrows() throws {
        let validCode39 = "AB-12/34 $+"
        let bytes = Array(try QRAndBarcodeBuilder.barcodeCommands(content: validCode39, symbology: .code39))
        XCTAssertTrue(bytes.contains(69))
        XCTAssertEqual(Array(bytes.suffix(validCode39.utf8.count)), Array(validCode39.utf8))

        XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "lower-case", symbology: .code39)) { error in
            XCTAssertEqual(error as? BarcodeValidationError, .invalidCode39Characters)
        }
        XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "BAD@CHAR!", symbology: .code39)) { error in
            XCTAssertEqual(error as? BarcodeValidationError, .invalidCode39Characters)
        }

        for symbology in BarcodeSymbology.allCases {
            XCTAssertThrowsError(try QRAndBarcodeBuilder.barcodeCommands(content: "", symbology: symbology)) { error in
                XCTAssertEqual(error as? BarcodeValidationError, .emptyContent)
            }
        }
    }

    func testVCardPayloadEscapingAndOptionalFields() {
        let minimal = QRAndBarcodeBuilder.vCardPayload(fullName: "Ada Lovelace")
        XCTAssertTrue(minimal.contains("BEGIN:VCARD"))
        XCTAssertTrue(minimal.contains("VERSION:3.0"))
        XCTAssertTrue(minimal.contains("FN:Ada Lovelace"))
        XCTAssertTrue(minimal.contains("END:VCARD"))
        XCTAssertFalse(minimal.contains("ORG:"))
        XCTAssertFalse(minimal.contains("TEL:"))
        XCTAssertFalse(minimal.contains("EMAIL:"))
        XCTAssertFalse(minimal.contains("URL:"))

        let full = QRAndBarcodeBuilder.vCardPayload(
            fullName: "Ada; Lovelace, Jr.\nCountess",
            organization: "Analytical; Engine, Ltd.\nUK",
            phone: "+44 20 7946 0958",
            email: "ada@example.com",
            website: "https://example.com/ada"
        )
        XCTAssertTrue(full.contains("FN:Ada\\; Lovelace\\, Jr.\\nCountess"))
        XCTAssertTrue(full.contains("ORG:Analytical\\; Engine\\, Ltd.\\nUK"))
        XCTAssertTrue(full.contains("TEL"))
        XCTAssertTrue(full.contains("+44 20 7946 0958"))
        XCTAssertTrue(full.contains("EMAIL:ada@example.com"))
        XCTAssertTrue(full.contains("URL:https://example.com/ada"))
        XCTAssertTrue(full.hasSuffix("END:VCARD"))
    }
}
