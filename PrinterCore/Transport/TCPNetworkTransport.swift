import Foundation
#if canImport(Network)
import Network
#endif

/// Direct raw TCP (default port 9100) ESC/POS transport for LAN thermal printers such as the Epson TM-m30.
public actor TCPNetworkTransport: PrinterTransport {
    public let endpoint: PrinterEndpoint
    public let connectTimeoutSeconds: Double
    public let ioTimeoutSeconds: Double

    /// Chunk size kept between 1024 and 4096 bytes so tall raster prints flow reliably without stalling UI progress.
    private let writeChunkSize: Int = 2048

    #if canImport(Network)
    private let queue = DispatchQueue(label: "com.glassprint.transport.tcp", qos: .userInitiated)
    private var connection: NWConnection?
    private var activeConnectionID: UUID?
    #endif
    private var connected: Bool = false

    public var isConnected: Bool {
        get async {
            #if canImport(Network)
            return connected && connection != nil
            #else
            return false
            #endif
        }
    }

    public init(
        endpoint: PrinterEndpoint,
        connectTimeoutSeconds: Double = 5.0,
        ioTimeoutSeconds: Double = 2.5
    ) {
        self.endpoint = endpoint
        self.connectTimeoutSeconds = max(0.5, connectTimeoutSeconds)
        self.ioTimeoutSeconds = max(0.5, ioTimeoutSeconds)
    }

    public func connect() async throws {
        #if canImport(Network)
        guard endpoint.transportType == .lanTCP else {
            throw PrinterTransportError.invalidAddress("Endpoint is not a LAN TCP printer.")
        }

        let rawHost = endpoint.host?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !rawHost.isEmpty else {
            throw PrinterTransportError.invalidAddress("Printer host or IP address is empty.")
        }

        let portValue = endpoint.port ?? 9100
        guard portValue >= 1, let nwPort = NWEndpoint.Port(rawValue: portValue) else {
            throw PrinterTransportError.invalidAddress("Invalid TCP port: \(portValue). Must be 1–65535.")
        }

        if connected, connection != nil {
            return
        }

        await disconnect()

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.connectionTimeout = max(1, Int(ceil(connectTimeoutSeconds)))
        tcpOptions.enableKeepalive = true
        tcpOptions.keepaliveIdle = 10

        let parameters = NWParameters(tls: nil, tcp: tcpOptions)
        parameters.allowLocalEndpointReuse = true

        let nwConnection = NWConnection(
            host: NWEndpoint.Host(rawHost),
            port: nwPort,
            using: parameters
        )
        let connectionID = UUID()
        self.connection = nwConnection
        self.activeConnectionID = connectionID
        self.connected = false

        let timeoutSeconds = self.connectTimeoutSeconds
        let queue = self.queue

        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    let oneShot = OneShotContinuation(continuation)
                    let timeoutWork = DispatchWorkItem {
                        oneShot.resume(throwing: PrinterTransportError.connectionTimeout)
                        nwConnection.cancel()
                    }
                    oneShot.attachTimeout(timeoutWork)

                    nwConnection.stateUpdateHandler = { state in
                        switch state {
                        case .ready:
                            oneShot.resume(returning: ())
                        case .failed(let error):
                            oneShot.resume(throwing: Self.mapConnectError(error, path: nwConnection.currentPath))
                            nwConnection.cancel()
                        case .waiting(let error):
                            if Self.isLocalNetworkPolicyDenied(error: error, path: nwConnection.currentPath) {
                                oneShot.resume(
                                    throwing: PrinterTransportError.permissionDenied(
                                        "Local Network access is denied. Enable it in Settings → Privacy & Security → Local Network → GlassPrint."
                                    )
                                )
                                nwConnection.cancel()
                            }
                        case .cancelled:
                            oneShot.resume(throwing: PrinterTransportError.cancelled)
                        case .setup, .preparing:
                            break
                        @unknown default:
                            break
                        }
                    }

                    queue.asyncAfter(deadline: .now() + timeoutSeconds, execute: timeoutWork)
                    nwConnection.start(queue: queue)
                }
            } onCancel: {
                nwConnection.cancel()
            }
        } catch {
            if activeConnectionID == connectionID {
                nwConnection.stateUpdateHandler = nil
                nwConnection.cancel()
                self.connection = nil
                self.activeConnectionID = nil
                self.connected = false
            }
            if error is CancellationError {
                throw PrinterTransportError.cancelled
            }
            throw error
        }

        // Guard against disconnect() racing right as .ready completed.
        guard activeConnectionID == connectionID else {
            nwConnection.stateUpdateHandler = nil
            nwConnection.cancel()
            throw PrinterTransportError.cancelled
        }

        self.connected = true
        nwConnection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                Task { [weak self] in
                    await self?.handleConnectionClosed(connectionID: connectionID)
                }
            default:
                break
            }
        }
        #else
        throw PrinterTransportError.connectionFailed("Network framework is unavailable on this platform.")
        #endif
    }

    public func disconnect() async {
        #if canImport(Network)
        let existing = connection
        activeConnectionID = nil
        connection = nil
        connected = false
        existing?.stateUpdateHandler = nil
        existing?.cancel()
        #else
        connected = false
        #endif
    }

    public func send(_ data: Data, onProgress: (@Sendable (Int, Int) -> Void)?) async throws {
        #if canImport(Network)
        guard connected, let activeConnection = connection else {
            throw PrinterTransportError.notConnected
        }

        let totalBytes = data.count
        guard totalBytes > 0 else {
            onProgress?(0, 0)
            return
        }

        let bytes = [UInt8](data)
        var offset = 0

        while offset < totalBytes {
            if Task.isCancelled {
                await disconnect()
                throw PrinterTransportError.cancelled
            }

            let end = min(offset + writeChunkSize, totalBytes)
            let chunk = Data(bytes[offset..<end])

            do {
                try await sendChunk(chunk, over: activeConnection, timeoutSeconds: ioTimeoutSeconds)
            } catch {
                await disconnect()
                throw error
            }

            offset = end
            onProgress?(offset, totalBytes)
        }
        #else
        throw PrinterTransportError.connectionFailed("Network framework is unavailable on this platform.")
        #endif
    }

    public func queryStatus() async throws -> PrinterHealthStatus {
        #if canImport(Network)
        guard connected, let activeConnection = connection else {
            throw PrinterTransportError.notConnected
        }

        let deadline = Date().addingTimeInterval(ioTimeoutSeconds)
        var readBuffer: [UInt8] = []
        var statusBytes: [UInt8] = []
        statusBytes.reserveCapacity(4)

        for request in RealTimeStatusRequest.allCases {
            if Task.isCancelled {
                throw PrinterTransportError.cancelled
            }

            let writeRemaining = deadline.timeIntervalSinceNow
            guard writeRemaining > 0 else {
                throw PrinterTransportError.readFailed("Timed out sending real-time status request (DLE EOT \(request.rawValue)).")
            }

            do {
                try await sendChunk(
                    request.commandData,
                    over: activeConnection,
                    timeoutSeconds: max(0.25, writeRemaining)
                )
            } catch {
                await disconnect()
                throw error
            }

            var matchedByte: UInt8?
            while matchedByte == nil {
                while !readBuffer.isEmpty {
                    let candidate = readBuffer.removeFirst()
                    if ESCPOSStatusParser.isValidStatusByte(candidate) {
                        matchedByte = candidate
                        break
                    }
                }

                if matchedByte != nil {
                    break
                }

                let readRemaining = deadline.timeIntervalSinceNow
                guard readRemaining > 0 else {
                    throw PrinterTransportError.readFailed("Timed out waiting for DLE EOT \(request.rawValue) response.")
                }

                let incoming: Data
                do {
                    incoming = try await receiveChunk(
                        over: activeConnection,
                        timeoutSeconds: max(0.25, readRemaining)
                    )
                } catch {
                    await disconnect()
                    throw error
                }
                if !incoming.isEmpty {
                    readBuffer.append(contentsOf: incoming)
                }
            }

            if let byte = matchedByte {
                statusBytes.append(byte)
            }
        }

        guard statusBytes.count == 4,
              let status = ESCPOSStatusParser.parse(
                  printerByte: statusBytes[0],
                  offlineByte: statusBytes[1],
                  errorByte: statusBytes[2],
                  paperByte: statusBytes[3]
              ) else {
            throw PrinterTransportError.readFailed("Received invalid ESC/POS real-time status bytes.")
        }

        return status
        #else
        throw PrinterTransportError.connectionFailed("Network framework is unavailable on this platform.")
        #endif
    }

    #if canImport(Network)
    private func handleConnectionClosed(connectionID: UUID) {
        guard activeConnectionID == connectionID else { return }
        activeConnectionID = nil
        connection = nil
        connected = false
    }

    private func sendChunk(
        _ chunk: Data,
        over nwConnection: NWConnection,
        timeoutSeconds: Double
    ) async throws {
        let queue = self.queue
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let oneShot = OneShotContinuation(continuation)
                let timeoutWork = DispatchWorkItem {
                    oneShot.resume(throwing: PrinterTransportError.writeFailed("Write timed out after \(String(format: "%.1f", timeoutSeconds))s."))
                    nwConnection.cancel()
                }
                oneShot.attachTimeout(timeoutWork)

                queue.asyncAfter(deadline: .now() + max(0.2, timeoutSeconds), execute: timeoutWork)
                nwConnection.send(content: chunk, completion: .contentProcessed { error in
                    if let error {
                        oneShot.resume(throwing: PrinterTransportError.writeFailed(error.localizedDescription))
                    } else {
                        oneShot.resume(returning: ())
                    }
                })
            }
        } onCancel: {
            nwConnection.cancel()
        }
    }

    private func receiveChunk(
        over nwConnection: NWConnection,
        timeoutSeconds: Double
    ) async throws -> Data {
        let queue = self.queue
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                let oneShot = OneShotContinuation(continuation)
                let timeoutWork = DispatchWorkItem {
                    oneShot.resume(throwing: PrinterTransportError.readFailed("Status read timed out."))
                    nwConnection.cancel()
                }
                oneShot.attachTimeout(timeoutWork)

                queue.asyncAfter(deadline: .now() + max(0.2, timeoutSeconds), execute: timeoutWork)
                nwConnection.receive(minimumIncompleteLength: 1, maximumLength: 64) { content, _, isComplete, error in
                    if let content, !content.isEmpty {
                        oneShot.resume(returning: content)
                    } else if let error {
                        oneShot.resume(throwing: PrinterTransportError.readFailed(error.localizedDescription))
                    } else if isComplete {
                        oneShot.resume(throwing: PrinterTransportError.readFailed("Printer closed the TCP connection."))
                    } else {
                        oneShot.resume(returning: Data())
                    }
                }
            }
        } onCancel: {
            nwConnection.cancel()
        }
    }

    private static let dnsPolicyDeniedCode: Int = -65570 // kDNSServiceErr_PolicyDenied

    private static func isLocalNetworkPolicyDenied(error: NWError, path: NWPath?) -> Bool {
        if let path, path.unsatisfiedReason == .localNetworkDenied {
            return true
        }
        if case .dns(let dnsCode) = error, Int(dnsCode) == dnsPolicyDeniedCode {
            return true
        }
        return false
    }

    private static func mapConnectError(_ error: NWError, path: NWPath?) -> PrinterTransportError {
        if isLocalNetworkPolicyDenied(error: error, path: path) {
            return .permissionDenied(
                "Local Network access is denied. Enable it in Settings → Privacy & Security → Local Network → GlassPrint."
            )
        }
        if case .posix(let posixError) = error, posixError == .ETIMEDOUT {
            return .connectionTimeout
        }
        return .connectionFailed(error.localizedDescription)
    }
    #endif
}

/// Thread-safe guard guaranteeing a `CheckedContinuation` is resumed at most once across callbacks and timeouts.
private final class OneShotContinuation<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?
    private var timeoutWork: DispatchWorkItem?

    init(_ continuation: CheckedContinuation<Value, Error>) {
        self.continuation = continuation
    }

    func attachTimeout(_ workItem: DispatchWorkItem) {
        lock.lock()
        let shouldCancel = continuation == nil
        if !shouldCancel {
            timeoutWork = workItem
        }
        lock.unlock()
        if shouldCancel {
            workItem.cancel()
        }
    }

    func resume(returning value: Value) {
        let pending = take()
        pending?.resume(returning: value)
    }

    func resume(throwing error: Error) {
        let pending = take()
        pending?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<Value, Error>? {
        lock.lock()
        let pending = continuation
        let work = timeoutWork
        continuation = nil
        timeoutWork = nil
        lock.unlock()
        work?.cancel()
        return pending
    }
}
