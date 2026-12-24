import Foundation

/// Coordinates the active printer transport, mutually excludes print jobs and
/// real-time `DLE EOT 1..4` status polling, and manages periodic health polling.
public actor PrinterConnectionManager {
    public private(set) var currentEndpoint: PrinterEndpoint?
    public private(set) var lastHealthStatus: PrinterHealthStatus = .disconnected

    private var settings: PrinterSettings
    private var activeTransport: (any PrinterTransport)?
    private var desiredSimulatedBadge: PrinterHealthBadge = .online
    private var connectionGeneration: UInt64 = 0

    // Concurrency guards across actor suspension points.
    private var isPrinting = false
    private var printLockWaiters: [CheckedContinuation<Void, Never>] = []
    private var isPolling = false
    private var pollingTask: Task<Void, Never>?

    public init(settings: PrinterSettings = .default) {
        self.settings = settings
    }

    deinit {
        pollingTask?.cancel()
    }

    public func updateSettings(_ settings: PrinterSettings) {
        self.settings = settings
    }

    public func connect(to endpoint: PrinterEndpoint) async throws -> PrinterHealthStatus {
        connectionGeneration &+= 1
        let generation = connectionGeneration

        if let previous = activeTransport {
            activeTransport = nil
            currentEndpoint = nil
            await previous.disconnect()
        }

        let transport: any PrinterTransport
        do {
            transport = try makeTransport(for: endpoint)
        } catch {
            if generation == connectionGeneration {
                lastHealthStatus = .disconnected
            }
            throw error
        }

        do {
            try await transport.connect()
        } catch {
            await transport.disconnect()
            if generation == connectionGeneration {
                lastHealthStatus = .disconnected
            }
            throw error
        }

        guard generation == connectionGeneration else {
            await transport.disconnect()
            throw PrinterTransportError.cancelled
        }

        activeTransport = transport
        currentEndpoint = endpoint

        do {
            let status = try await transport.queryStatus()
            if generation == connectionGeneration {
                lastHealthStatus = status
            }
            return status
        } catch {
            guard generation == connectionGeneration else {
                throw PrinterTransportError.cancelled
            }
            let stillConnected = await transport.isConnected
            if !stillConnected {
                activeTransport = nil
                currentEndpoint = nil
                lastHealthStatus = .disconnected
                throw error
            }
            let fallback = PrinterHealthStatus(
                isOnline: true,
                isDrawerPinHigh: false,
                isCoverOpen: false,
                isFeedButtonPressed: false,
                isStoppedForPaperEnd: false,
                isErrorFlagSet: false,
                hasCutterError: false,
                hasUnrecoverableError: false,
                hasAutoRecoverableError: false,
                isPaperNearEnd: false,
                isPaperOut: false,
                rawBytes: [],
                timestamp: Date(),
                badge: .online,
                summaryMessage: "Connected (awaiting status response)."
            )
            lastHealthStatus = fallback
            return fallback
        }
    }

    public func disconnect() async {
        connectionGeneration &+= 1
        let previous = activeTransport
        activeTransport = nil
        currentEndpoint = nil
        lastHealthStatus = .disconnected
        if let previous {
            await previous.disconnect()
        }
    }

    /// Sends raw ESC/POS bytes while blocking concurrent `queryStatus()` polling so
    /// `DLE EOT` status requests never interleave with print data or corrupt responses.
    public func sendPrintJob(
        name: String,
        data: Data,
        onProgress: (@Sendable (PrintJobProgress) -> Void)?
    ) async throws {
        await acquirePrintLock()
        defer { releasePrintLock() }

        guard let transport = activeTransport else {
            throw PrinterTransportError.notConnected
        }
        let generation = connectionGeneration

        do {
            try await transport.send(data) { bytesSent, totalBytes in
                onProgress?(
                    PrintJobProgress(
                        jobName: name,
                        bytesSent: bytesSent,
                        totalBytes: totalBytes
                    )
                )
            }
            if data.isEmpty {
                onProgress?(PrintJobProgress(jobName: name, bytesSent: 0, totalBytes: 0))
            }
        } catch {
            if generation == connectionGeneration {
                let stillConnected = await transport.isConnected
                if !stillConnected {
                    activeTransport = nil
                    currentEndpoint = nil
                    lastHealthStatus = .disconnected
                }
            }
            throw error
        }
    }

    /// Queries printer status once. Returns the last known health immediately if a
    /// print job or another status query is currently in flight.
    public func pollHealthOnce() async -> PrinterHealthStatus {
        guard !isPrinting, !isPolling else {
            return lastHealthStatus
        }

        guard let transport = activeTransport else {
            lastHealthStatus = .disconnected
            return .disconnected
        }

        let generation = connectionGeneration
        isPolling = true
        defer { isPolling = false }

        do {
            let status = try await transport.queryStatus()
            guard generation == connectionGeneration, !isPrinting else {
                return lastHealthStatus
            }
            lastHealthStatus = status
            return status
        } catch {
            guard generation == connectionGeneration else {
                return lastHealthStatus
            }
            let stillConnected = await transport.isConnected
            if !stillConnected {
                activeTransport = nil
                currentEndpoint = nil
                lastHealthStatus = .disconnected
            }
            return lastHealthStatus
        }
    }

    public func setMockSimulatedBadge(_ badge: PrinterHealthBadge) async {
        desiredSimulatedBadge = badge
        if let mock = activeTransport as? MockPrinterTransport {
            await mock.setSimulatedBadge(badge)
            lastHealthStatus = .simulated(badge)
        }
    }

    public func startHealthPolling(
        intervalSeconds: Double = 4.0,
        onStatus: @escaping @Sendable (PrinterHealthStatus) -> Void
    ) {
        pollingTask?.cancel()
        let interval = max(0.5, intervalSeconds)

        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                let status = await self.pollHealthOnce()
                guard !Task.isCancelled else { break }
                onStatus(status)
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    break
                }
            }
        }
    }

    public func stopHealthPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    // MARK: - Private Helpers

    private func makeTransport(for endpoint: PrinterEndpoint) throws -> any PrinterTransport {
        switch endpoint.transportType {
        case .simulatorMock:
            return MockPrinterTransport(
                endpoint: endpoint,
                simulatedBadge: desiredSimulatedBadge
            )

        case .lanTCP:
            #if canImport(Network)
            return TCPNetworkTransport(endpoint: endpoint)
            #else
            throw PrinterTransportError.connectionFailed(
                "TCP/LAN printing is unavailable on this platform."
            )
            #endif

        case .bluetoothMFi:
            #if canImport(ExternalAccessory)
            return ExternalAccessoryTransport(endpoint: endpoint)
            #else
            throw PrinterTransportError.connectionFailed(
                "Bluetooth MFi printing is unavailable on this platform."
            )
            #endif
        }
    }

    private func acquirePrintLock() async {
        if !isPrinting {
            isPrinting = true
            return
        }
        await withCheckedContinuation { continuation in
            printLockWaiters.append(continuation)
        }
    }

    private func releasePrintLock() {
        if let nextWaiter = printLockWaiters.first {
            printLockWaiters.removeFirst()
            nextWaiter.resume()
        } else {
            isPrinting = false
        }
    }
}
