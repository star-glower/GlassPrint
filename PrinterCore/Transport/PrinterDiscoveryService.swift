import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
#if canImport(Network)
import Network
#endif
#if canImport(ExternalAccessory)
import ExternalAccessory
#endif

/// Discovers Epson TM-m30 thermal printers over Bonjour/mDNS, local IPv4 subnet probing, Bluetooth MFi, and manual entry.
public actor PrinterDiscoveryService {
    private let userDefaultsSuiteName: String?
    private let favoritesStorageKey = "com.glassprint.favoritePrinters.v1"

    #if canImport(Network)
    private static let bonjourServiceTypes: [String] = [
        "_pdl-datastream._tcp",
        "_printer._tcp",
        "_http._tcp"
    ]

    private let browserQueue = DispatchQueue(label: "com.glassprint.discovery.bonjour", qos: .utility)
    private let probeQueue = DispatchQueue(label: "com.glassprint.discovery.probe", qos: .utility, attributes: .concurrent)

    private var activeBrowsers: [NWBrowser] = []
    private var activeResolveTasks: [String: Task<Void, Never>] = [:]
    private var discoveryGeneration: UUID?
    private var discoveredByKey: [String: DiscoveredCandidate] = [:]
    private var resolvedHostsByKey: [String: (host: String, port: UInt16)] = [:]
    private var onDiscoveryUpdate: (@Sendable ([PrinterEndpoint]) -> Void)?
    #endif

    public init(userDefaultsSuiteName: String? = nil) {
        self.userDefaultsSuiteName = userDefaultsSuiteName
    }

    public func startBonjourDiscovery(onUpdate: @escaping @Sendable ([PrinterEndpoint]) -> Void) {
        stopBonjourDiscovery()

        #if canImport(Network)
        let generation = UUID()
        self.discoveryGeneration = generation
        self.onDiscoveryUpdate = onUpdate
        self.discoveredByKey = [:]
        self.resolvedHostsByKey = [:]

        var browsers: [NWBrowser] = []
        for serviceType in Self.bonjourServiceTypes {
            let parameters = NWParameters.tcp
            parameters.includePeerToPeer = true
            let descriptor = NWBrowser.Descriptor.bonjourWithTXTRecord(type: serviceType, domain: nil)
            let browser = NWBrowser(for: descriptor, using: parameters)

            browser.browseResultsChangedHandler = { [weak self] results, _ in
                let snapshot = Array(results)
                Task { [weak self] in
                    await self?.handleBrowseResults(
                        snapshot,
                        serviceType: serviceType,
                        generation: generation
                    )
                }
            }

            browser.start(queue: browserQueue)
            browsers.append(browser)
        }

        self.activeBrowsers = browsers
        #else
        onUpdate([])
        #endif
    }

    public func stopBonjourDiscovery() {
        #if canImport(Network)
        discoveryGeneration = nil
        onDiscoveryUpdate = nil

        for browser in activeBrowsers {
            browser.browseResultsChangedHandler = nil
            browser.stateUpdateHandler = nil
            browser.cancel()
        }
        activeBrowsers.removeAll()

        for (_, task) in activeResolveTasks {
            task.cancel()
        }
        activeResolveTasks.removeAll()
        discoveredByKey.removeAll()
        resolvedHostsByKey.removeAll()
        #endif
    }

    public func scanLocalSubnet(
        port: UInt16 = 9100,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async -> [PrinterEndpoint] {
        guard port >= 1 else {
            onProgress?(1.0)
            return []
        }

        #if canImport(Network) && canImport(Darwin)
        guard let localIP = Self.detectLocalWiFiIPv4() else {
            onProgress?(1.0)
            return []
        }

        let octets = localIP.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4 else {
            onProgress?(1.0)
            return []
        }

        let prefix = "\(octets[0]).\(octets[1]).\(octets[2])"
        let selfLastOctet = octets[3]
        let candidateHosts = (1...254)
            .filter { $0 != selfLastOctet }
            .map { "\(prefix).\($0)" }

        let totalCount = candidateHosts.count
        guard totalCount > 0 else {
            onProgress?(1.0)
            return []
        }

        onProgress?(0.0)

        let maxConcurrency = 32
        let probeTimeoutSeconds = 0.35
        let probeQueue = self.probeQueue

        var openHosts: [String] = []
        var completedCount = 0
        var nextIndex = 0

        await withTaskGroup(of: (String, Bool).self) { group in
            let initialBatch = min(maxConcurrency, totalCount)
            while nextIndex < initialBatch {
                let targetHost = candidateHosts[nextIndex]
                nextIndex += 1
                group.addTask {
                    let reachable = await Self.probeTCPPort(
                        host: targetHost,
                        port: port,
                        timeoutSeconds: probeTimeoutSeconds,
                        queue: probeQueue
                    )
                    return (targetHost, reachable)
                }
            }

            while let (host, reachable) = await group.next() {
                if reachable {
                    openHosts.append(host)
                }
                completedCount += 1
                onProgress?(Double(completedCount) / Double(totalCount))

                if !Task.isCancelled, nextIndex < totalCount {
                    let targetHost = candidateHosts[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        let isOpen = await Self.probeTCPPort(
                            host: targetHost,
                            port: port,
                            timeoutSeconds: probeTimeoutSeconds,
                            queue: probeQueue
                        )
                        return (targetHost, isOpen)
                    }
                }
            }
        }

        let sortedHosts = openHosts.sorted { lhs, rhs in
            let lLast = lhs.split(separator: ".").last.flatMap { Int($0) } ?? 0
            let rLast = rhs.split(separator: ".").last.flatMap { Int($0) } ?? 0
            return lLast < rLast
        }

        return sortedHosts.map { ip in
            PrinterEndpoint.lan(
                name: "Thermal Printer (\(ip))",
                host: ip,
                port: port,
                modelName: "RAW TCP Printer"
            )
        }
        #else
        onProgress?(1.0)
        return []
        #endif
    }

    public func discoverBluetoothAccessories() -> [PrinterEndpoint] {
        #if canImport(ExternalAccessory)
        return ExternalAccessoryTransport.connectedEpsonAccessories()
        #else
        return []
        #endif
    }

    public func validateManualEndpoint(
        name: String,
        host: String,
        port: UInt16
    ) throws -> PrinterEndpoint {
        guard (1...65535).contains(Int(port)) else {
            throw PrinterTransportError.invalidAddress("Port must be between 1 and 65535.")
        }

        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else {
            throw PrinterTransportError.invalidAddress("Enter an IP address or hostname.")
        }

        let unwrappedHost: String
        if trimmedHost.hasPrefix("[") && trimmedHost.hasSuffix("]") && trimmedHost.count > 2 {
            unwrappedHost = String(trimmedHost.dropFirst().dropLast())
        } else {
            unwrappedHost = trimmedHost
        }

        guard !unwrappedHost.contains("://"),
              !unwrappedHost.contains("/"),
              !unwrappedHost.contains("?"),
              !unwrappedHost.contains("#"),
              !unwrappedHost.contains("@"),
              unwrappedHost.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            throw PrinterTransportError.invalidAddress("Enter a host or IP address without a URL scheme or path.")
        }

        guard Self.isValidIPv4(unwrappedHost)
                || Self.isValidIPv6(unwrappedHost)
                || Self.isValidHostname(unwrappedHost) else {
            throw PrinterTransportError.invalidAddress("Invalid IP address or hostname: \(trimmedHost)")
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = trimmedName.isEmpty ? "Printer (\(unwrappedHost))" : trimmedName

        return PrinterEndpoint.lan(
            name: displayName,
            host: unwrappedHost,
            port: port
        )
    }

    public func loadFavorites() -> [PrinterEndpoint] {
        let defaults = makeUserDefaults()
        guard let data = defaults.data(forKey: favoritesStorageKey) else {
            return []
        }
        do {
            return try JSONDecoder().decode([PrinterEndpoint].self, from: data)
        } catch {
            return []
        }
    }

    public func saveFavorites(_ favorites: [PrinterEndpoint]) {
        let defaults = makeUserDefaults()
        guard let data = try? JSONEncoder().encode(favorites) else {
            return
        }
        defaults.set(data, forKey: favoritesStorageKey)
    }

    private func makeUserDefaults() -> UserDefaults {
        if let suiteName = userDefaultsSuiteName, let suite = UserDefaults(suiteName: suiteName) {
            return suite
        }
        return .standard
    }

    // MARK: - Bonjour helpers

    #if canImport(Network)
    private struct DiscoveredCandidate: Sendable {
        let key: String
        let name: String
        let serviceType: String
        let domain: String
        let modelName: String
        let isEpson: Bool
        let isTMM30: Bool
        let isRawPDL: Bool
        let lastSeen: Date
    }

    private func handleBrowseResults(
        _ results: [NWBrowser.Result],
        serviceType: String,
        generation: UUID
    ) {
        guard discoveryGeneration == generation else { return }

        // Remove stale entries for this service type.
        discoveredByKey = discoveredByKey.filter { $0.value.serviceType != serviceType }

        var validKeysForService = Set<String>()

        for result in results {
            guard case .service(let name, _, let domain, _) = result.endpoint else {
                continue
            }

            let txtDictionary: [String: String]
            if case .bonjour(let txtRecord) = result.metadata {
                txtDictionary = txtRecord.dictionary
            } else {
                txtDictionary = [:]
            }

            let metadataBlob = ([name] + txtDictionary.keys + txtDictionary.values)
                .joined(separator: " ")
                .lowercased()

            let isTMM30 = Self.matchesTMM30(metadataBlob)
            let isEpson = isTMM30 || metadataBlob.contains("epson")
            let isRawPDL = serviceType == "_pdl-datastream._tcp"
            let looksLikePrinter = isEpson || isRawPDL || Self.matchesPrinterHint(metadataBlob)

            // Keep all raw port 9100 candidates visible; filter _printer._tcp and _http._tcp to likely printers.
            guard isRawPDL || looksLikePrinter else {
                continue
            }

            let key = "\(serviceType)|\(name)|\(domain)"
            validKeysForService.insert(key)

            let modelName = Self.inferModelName(
                name: name,
                txtDictionary: txtDictionary,
                isTMM30: isTMM30,
                isEpson: isEpson
            )

            discoveredByKey[key] = DiscoveredCandidate(
                key: key,
                name: name,
                serviceType: serviceType,
                domain: domain,
                modelName: modelName,
                isEpson: isEpson,
                isTMM30: isTMM30,
                isRawPDL: isRawPDL,
                lastSeen: Date()
            )

            if resolvedHostsByKey[key] == nil, activeResolveTasks[key] == nil {
                let endpointToResolve = result.endpoint
                let queue = self.browserQueue
                activeResolveTasks[key] = Task { [weak self] in
                    let resolved = await Self.resolveServiceEndpoint(
                        endpointToResolve,
                        serviceType: serviceType,
                        serviceName: name,
                        domain: domain,
                        queue: queue
                    )
                    await self?.storeResolvedHost(resolved, forKey: key, generation: generation)
                }
            }
        }

        // Cancel resolution tasks for entries that disappeared from this service type.
        for (key, task) in activeResolveTasks where key.hasPrefix("\(serviceType)|") && !validKeysForService.contains(key) {
            task.cancel()
            activeResolveTasks.removeValue(forKey: key)
            resolvedHostsByKey.removeValue(forKey: key)
        }

        emitMergedDiscoveryList()
    }

    private func storeResolvedHost(
        _ resolved: (host: String, port: UInt16)?,
        forKey key: String,
        generation: UUID
    ) {
        activeResolveTasks.removeValue(forKey: key)
        guard discoveryGeneration == generation, let resolved else { return }
        resolvedHostsByKey[key] = resolved
        emitMergedDiscoveryList()
    }

    private func emitMergedDiscoveryList() {
        guard let onDiscoveryUpdate else { return }

        struct RankedEndpoint {
            let endpoint: PrinterEndpoint
            let isTMM30: Bool
            let isEpson: Bool
            let isRawPDL: Bool
        }

        var mergedByTarget: [String: RankedEndpoint] = [:]

        for candidate in discoveredByKey.values {
            let resolved = resolvedHostsByKey[candidate.key]
            let host = resolved?.host ?? Self.fallbackHostname(name: candidate.name, domain: candidate.domain)
            // Epson TM-m30 serves raw ESC/POS on 9100 even when discovered via _http._tcp (80) or _printer._tcp (515).
            let port: UInt16
            if candidate.isRawPDL, let resolvedPort = resolved?.port, resolvedPort >= 1 {
                port = resolvedPort
            } else {
                port = 9100
            }

            let dedupKey = "\(host.lowercased()):\(port)"
            let endpoint = PrinterEndpoint(
                id: "lan:\(host.lowercased()):\(port)",
                name: candidate.name,
                transportType: .lanTCP,
                host: host,
                port: port,
                accessoryConnectionID: nil,
                serialNumber: nil,
                modelName: candidate.modelName,
                lastSeen: candidate.lastSeen
            )

            let incoming = RankedEndpoint(
                endpoint: endpoint,
                isTMM30: candidate.isTMM30,
                isEpson: candidate.isEpson,
                isRawPDL: candidate.isRawPDL
            )

            if let existing = mergedByTarget[dedupKey] {
                let incomingScore = (incoming.isTMM30 ? 4 : 0) + (incoming.isEpson ? 2 : 0) + (incoming.isRawPDL ? 1 : 0)
                let existingScore = (existing.isTMM30 ? 4 : 0) + (existing.isEpson ? 2 : 0) + (existing.isRawPDL ? 1 : 0)
                if incomingScore > existingScore {
                    mergedByTarget[dedupKey] = incoming
                }
            } else {
                mergedByTarget[dedupKey] = incoming
            }
        }

        let sorted = mergedByTarget.values.sorted { lhs, rhs in
            if lhs.isTMM30 != rhs.isTMM30 { return lhs.isTMM30 }
            if lhs.isEpson != rhs.isEpson { return lhs.isEpson }
            if lhs.isRawPDL != rhs.isRawPDL { return lhs.isRawPDL }
            let nameOrder = lhs.endpoint.name.localizedCaseInsensitiveCompare(rhs.endpoint.name)
            if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
            return (lhs.endpoint.host ?? "") < (rhs.endpoint.host ?? "")
        }.map(\.endpoint)

        onDiscoveryUpdate(sorted)
    }

    private static func resolveServiceEndpoint(
        _ endpoint: NWEndpoint,
        serviceType: String,
        serviceName: String,
        domain: String,
        queue: DispatchQueue
    ) async -> (host: String, port: UInt16)? {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        if let ipOptions = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ipOptions.version = .v4
        }

        let connection = NWConnection(to: endpoint, using: parameters)

        let resolved: (host: String, port: UInt16)? = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let guardBox = DiscoveryOneShotContinuation<(host: String, port: UInt16)?>(continuation)
                let timeoutWork = DispatchWorkItem {
                    let fallback = extractHostPort(from: connection.currentPath?.remoteEndpoint)
                    guardBox.resume(returning: fallback)
                    connection.cancel()
                }
                guardBox.attachTimeout(timeoutWork)

                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        let result = extractHostPort(from: connection.currentPath?.remoteEndpoint)
                        guardBox.resume(returning: result)
                        connection.cancel()
                    case .failed, .cancelled:
                        guardBox.resume(returning: nil)
                    case .waiting:
                        if let partial = extractHostPort(from: connection.currentPath?.remoteEndpoint) {
                            guardBox.resume(returning: partial)
                            connection.cancel()
                        }
                    default:
                        break
                    }
                }

                queue.asyncAfter(deadline: .now() + 2.0, execute: timeoutWork)
                connection.start(queue: queue)
            }
        } onCancel: {
            connection.cancel()
        }

        if let resolved {
            let finalPort: UInt16 = (serviceType == "_pdl-datastream._tcp" && resolved.port >= 1) ? resolved.port : 9100
            return (resolved.host, finalPort)
        }

        return (fallbackHostname(name: serviceName, domain: domain), 9100)
    }

    private static func extractHostPort(from endpoint: NWEndpoint?) -> (host: String, port: UInt16)? {
        guard case .hostPort(let host, let port) = endpoint else {
            return nil
        }

        let hostString: String
        switch host {
        case .ipv4(let address):
            let raw = address.rawValue
            guard raw.count == 4 else { return nil }
            hostString = "\(raw[raw.startIndex]).\(raw[raw.index(raw.startIndex, offsetBy: 1)]).\(raw[raw.index(raw.startIndex, offsetBy: 2)]).\(raw[raw.index(raw.startIndex, offsetBy: 3)])"
        case .ipv6(let address):
            let raw = address.debugDescription
            hostString = raw.split(separator: "%", maxSplits: 1).first.map(String.init) ?? raw
        case .name(let hostname, _):
            hostString = hostname.hasSuffix(".") ? String(hostname.dropLast()) : hostname
        @unknown default:
            return nil
        }

        guard !hostString.isEmpty else { return nil }
        return (hostString, port.rawValue)
    }

    private static func fallbackHostname(name: String, domain: String) -> String {
        let trimmedDomain = domain.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let sanitizedLabel = name
            .replacingOccurrences(of: " ", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedDomain.isEmpty {
            return "\(sanitizedLabel).local"
        }
        return "\(sanitizedLabel).\(trimmedDomain)"
    }

    private static func matchesTMM30(_ lowercased: String) -> Bool {
        lowercased.contains("tm-m30")
            || lowercased.contains("tm_m30")
            || lowercased.contains("tmm30")
            || lowercased.contains("m335")
            || lowercased.contains("m335b")
    }

    private static func matchesPrinterHint(_ lowercased: String) -> Bool {
        let hints = ["tm-t", "tm-u", "tm-p", "tm-l", "receipt", "thermal", "printer", "escpos", "pdl", "pos"]
        return hints.contains { lowercased.contains($0) }
    }

    private static func inferModelName(
        name: String,
        txtDictionary: [String: String],
        isTMM30: Bool,
        isEpson: Bool
    ) -> String {
        if isTMM30 {
            return "Epson TM-m30"
        }
        for key in ["ty", "product", "mdl", "model"] {
            if let value = txtDictionary[key]?.trimmingCharacters(in: CharacterSet(charactersIn: "() ")),
               !value.isEmpty {
                return value
            }
        }
        if isEpson {
            return "Epson Thermal Printer"
        }
        return name
    }

    private static func probeTCPPort(
        host: String,
        port: UInt16,
        timeoutSeconds: Double,
        queue: DispatchQueue
    ) async -> Bool {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return false }

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.connectionTimeout = 1

        let parameters = NWParameters(tls: nil, tcp: tcpOptions)
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: parameters)

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let guardBox = DiscoveryOneShotContinuation<Bool>(continuation)
                let timeoutWork = DispatchWorkItem {
                    guardBox.resume(returning: false)
                    connection.cancel()
                }
                guardBox.attachTimeout(timeoutWork)

                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        guardBox.resume(returning: true)
                        connection.cancel()
                    case .failed, .cancelled:
                        guardBox.resume(returning: false)
                    case .waiting:
                        // Short-circuit immediately when denied or host unreachable.
                        if connection.currentPath?.unsatisfiedReason == .localNetworkDenied {
                            guardBox.resume(returning: false)
                            connection.cancel()
                        }
                    default:
                        break
                    }
                }

                queue.asyncAfter(deadline: .now() + timeoutSeconds, execute: timeoutWork)
                connection.start(queue: queue)
            }
        } onCancel: {
            connection.cancel()
        }
    }
    #endif

    // MARK: - Local IPv4 interface detection

    #if canImport(Darwin)
    private static func detectLocalWiFiIPv4() -> String? {
        var ifaddrPointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPointer) == 0, let firstAddr = ifaddrPointer else {
            return nil
        }
        defer { freeifaddrs(ifaddrPointer) }

        var fallbackIP: String?
        var current: UnsafeMutablePointer<ifaddrs>? = firstAddr

        while let ptr = current {
            let interface = ptr.pointee
            defer { current = interface.ifa_next }

            guard let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else {
                continue
            }

            let flags = Int32(interface.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            guard isUp && !isLoopback else { continue }

            let name = String(cString: interface.ifa_name)
            var hostnameBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                addr,
                socklen_t(addr.pointee.sa_len),
                &hostnameBuffer,
                socklen_t(hostnameBuffer.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            guard result == 0 else { continue }

            let ipBytes = hostnameBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
            let ip = String(decoding: ipBytes, as: UTF8.self)
            guard !ip.hasPrefix("169.254.") else { continue }

            if name == "en0" {
                return ip
            }
            if fallbackIP == nil && name.hasPrefix("en") {
                fallbackIP = ip
            }
        }

        return fallbackIP
    }
    #endif

    // MARK: - Validation helpers

    private static func isValidIPv4(_ candidate: String) -> Bool {
        let parts = candidate.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        for part in parts {
            guard !part.isEmpty, part.count <= 3, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let value = Int(part), (0...255).contains(value) else {
                return false
            }
        }
        return true
    }

    private static func isValidIPv6(_ candidate: String) -> Bool {
        #if canImport(Darwin) || canImport(Glibc)
        var addr6 = in6_addr()
        return candidate.withCString { cStr in
            inet_pton(AF_INET6, cStr, &addr6) == 1
        }
        #else
        return false
        #endif
    }

    private static func isValidHostname(_ candidate: String) -> Bool {
        var host = candidate
        if host.hasSuffix(".") {
            host.removeLast()
        }
        guard !host.isEmpty, host.count <= 253 else { return false }

        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        // Reject malformed all-numeric strings such as "999.999.999.999" or "192.168.1".
        let allNumeric = labels.allSatisfy { label in
            !label.isEmpty && label.allSatisfy { $0.isASCII && $0.isNumber }
        }
        if allNumeric {
            return false
        }

        for label in labels {
            guard !label.isEmpty, label.count <= 63 else { return false }
            guard let first = label.first, let last = label.last else { return false }
            guard isASCIILetterOrDigit(first), isASCIILetterOrDigit(last) else { return false }
            guard label.allSatisfy({ isASCIILetterOrDigit($0) || $0 == "-" }) else { return false }
        }
        return true
    }

    private static func isASCIILetterOrDigit(_ ch: Character) -> Bool {
        ch.isASCII && (ch.isLetter || ch.isNumber)
    }
}

private final class DiscoveryOneShotContinuation<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Never>?
    private var timeoutWork: DispatchWorkItem?

    init(_ continuation: CheckedContinuation<Value, Never>) {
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

    private func take() -> CheckedContinuation<Value, Never>? {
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
