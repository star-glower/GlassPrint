import Foundation

public struct MockPrintRecord: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let data: Data
    public let byteCount: Int

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        data: Data,
        byteCount: Int? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.data = data
        self.byteCount = byteCount ?? data.count
    }
}

public actor MockPrinterTransport: PrinterTransport {
    public nonisolated let endpoint: PrinterEndpoint
    public private(set) var isConnected: Bool = false
    public private(set) var sentJobs: [MockPrintRecord] = []
    public private(set) var simulatedBadge: PrinterHealthBadge

    private let chunkDelayNanoseconds: UInt64
    private let chunkSize: Int

    public init(
        endpoint: PrinterEndpoint = .simulatorMock,
        simulatedBadge: PrinterHealthBadge = .online,
        chunkDelayNanoseconds: UInt64 = 15_000_000
    ) {
        self.endpoint = endpoint
        self.simulatedBadge = simulatedBadge
        self.chunkDelayNanoseconds = chunkDelayNanoseconds
        self.chunkSize = 1024
    }

    public func setSimulatedBadge(_ badge: PrinterHealthBadge) {
        simulatedBadge = badge
    }

    public func clearHistory() {
        sentJobs.removeAll()
    }

    public func connect() async throws {
        if Task.isCancelled {
            throw PrinterTransportError.cancelled
        }
        isConnected = true
    }

    public func disconnect() async {
        isConnected = false
    }

    public func send(_ data: Data, onProgress: (@Sendable (Int, Int) -> Void)?) async throws {
        guard isConnected else {
            throw PrinterTransportError.notConnected
        }
        if Task.isCancelled {
            throw PrinterTransportError.cancelled
        }

        let totalBytes = data.count
        if totalBytes == 0 {
            onProgress?(0, 0)
            sentJobs.append(MockPrintRecord(data: data, byteCount: 0))
            return
        }

        var offset = 0
        while offset < totalBytes {
            if Task.isCancelled {
                throw PrinterTransportError.cancelled
            }
            if chunkDelayNanoseconds > 0 {
                do {
                    try await Task.sleep(nanoseconds: chunkDelayNanoseconds)
                } catch {
                    throw PrinterTransportError.cancelled
                }
            }
            let nextOffset = min(offset + chunkSize, totalBytes)
            offset = nextOffset
            onProgress?(offset, totalBytes)
        }

        sentJobs.append(MockPrintRecord(data: data, byteCount: totalBytes))
    }

    public func queryStatus() async throws -> PrinterHealthStatus {
        guard isConnected else {
            throw PrinterTransportError.notConnected
        }
        return PrinterHealthStatus.simulated(simulatedBadge)
    }
}
