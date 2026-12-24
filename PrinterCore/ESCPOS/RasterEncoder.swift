import Foundation

/// Raster print scaling mode byte `m` for ESC/POS `GS v 0`.
public enum RasterPrintMode: UInt8, Sendable {
    case normal = 0
    case doubleWidth = 1
    case doubleHeight = 2
    case quadruple = 3
}

/// Encodes packed 1-bit monochrome bitmaps into banded ESC/POS `GS v 0` raster commands.
public enum RasterEncoder {
    /// Encodes `bitmap` into one or more `GS v 0` raster bands of at most `maxBandHeight` rows.
    ///
    /// Banding prevents overflowing thermal printer receive buffers on tall receipts or PDFs.
    /// Empty bitmaps return empty `Data`.
    public static func encodeGSv0(
        bitmap: MonochromeBitmap,
        mode: RasterPrintMode = .normal,
        maxBandHeight: Int = 256
    ) -> Data {
        guard bitmap.width > 0, bitmap.height > 0, bitmap.bytesPerRow > 0 else {
            return Data()
        }
        guard bitmap.bytesPerRow <= Int(UInt16.max) else {
            return Data()
        }

        let safeBandHeight = min(Int(UInt16.max), max(1, maxBandHeight))
        let xBytes = bitmap.bytesPerRow
        let xL = UInt8(xBytes & 0xFF)
        let xH = UInt8((xBytes >> 8) & 0xFF)

        let bandCount = (bitmap.height + safeBandHeight - 1) / safeBandHeight
        let totalPayloadBytes = bitmap.height * xBytes
        var output = Data()
        output.reserveCapacity(bandCount * 8 + totalPayloadBytes)

        let dataStart = bitmap.packedData.startIndex
        let availableBytes = bitmap.packedData.count

        var yOffset = 0
        while yOffset < bitmap.height {
            let bandHeight = min(safeBandHeight, bitmap.height - yOffset)
            let yL = UInt8(bandHeight & 0xFF)
            let yH = UInt8((bandHeight >> 8) & 0xFF)

            output.append(contentsOf: [0x1D, 0x76, 0x30, mode.rawValue, xL, xH, yL, yH])

            let bandStartOffset = yOffset * xBytes
            let bandByteCount = bandHeight * xBytes
            if bandStartOffset < availableBytes {
                let copyCount = min(bandByteCount, availableBytes - bandStartOffset)
                let sliceStart = bitmap.packedData.index(dataStart, offsetBy: bandStartOffset)
                let sliceEnd = bitmap.packedData.index(sliceStart, offsetBy: copyCount)
                output.append(bitmap.packedData[sliceStart..<sliceEnd])
                if copyCount < bandByteCount {
                    output.append(contentsOf: repeatElement(UInt8(0), count: bandByteCount - copyCount))
                }
            } else {
                output.append(contentsOf: repeatElement(UInt8(0), count: bandByteCount))
            }

            yOffset += bandHeight
        }

        return output
    }
}
