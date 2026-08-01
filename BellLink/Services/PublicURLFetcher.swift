import Darwin
import Foundation

/// Network boundary for the model-driven URL Reader tool.
///
/// Every destination is resolved before use, redirects are followed manually and
/// revalidated, and response bytes are capped before they are retained in memory.
enum PublicURLPolicy {
    static let maximumResponseBytes = 512 * 1024
    static let maximumRedirects = 4

    enum IPAddress: Hashable, Sendable {
        case ipv4([UInt8])
        case ipv6([UInt8])
    }

    enum Violation: LocalizedError, Equatable {
        case invalidURL
        case httpsRequired
        case credentialsNotAllowed
        case missingHost
        case blockedHostname
        case resolutionFailed
        case nonPublicAddress
        case tooManyRedirects
        case responseTooLarge

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "The URL is invalid."
            case .httpsRequired:
                return "URL Reader accepts HTTPS URLs only."
            case .credentialsNotAllowed:
                return "URLs containing credentials are not allowed."
            case .missingHost:
                return "The URL must include a hostname."
            case .blockedHostname:
                return "Local and internal hostnames are blocked."
            case .resolutionFailed:
                return "The hostname could not be resolved."
            case .nonPublicAddress:
                return "Private, local, reserved, and metadata addresses are blocked."
            case .tooManyRedirects:
                return "The URL redirected too many times."
            case .responseTooLarge:
                return "The response exceeded the URL Reader size limit."
            }
        }
    }

    typealias Resolver = @Sendable (String) async throws -> [IPAddress]

    static func validate(
        rawURL: String,
        resolver: Resolver? = nil
    ) async throws -> URL {
        guard var components = URLComponents(string: rawURL) else {
            throw Violation.invalidURL
        }
        guard components.scheme?.lowercased() == "https" else {
            throw Violation.httpsRequired
        }
        guard components.user == nil, components.password == nil else {
            throw Violation.credentialsNotAllowed
        }
        guard let host = components.host?.lowercased(), !host.isEmpty else {
            throw Violation.missingHost
        }
        guard !isBlockedHostname(host) else {
            throw Violation.blockedHostname
        }

        components.scheme = "https"
        components.fragment = nil
        guard let normalizedURL = components.url else {
            throw Violation.invalidURL
        }

        let addresses = try await (resolver ?? resolveHost)(host)
        guard !addresses.isEmpty else {
            throw Violation.resolutionFailed
        }
        guard addresses.allSatisfy(isPublic) else {
            throw Violation.nonPublicAddress
        }
        return normalizedURL
    }

    static func isPublic(_ address: IPAddress) -> Bool {
        switch address {
        case .ipv4(let bytes):
            return isPublicIPv4(bytes)
        case .ipv6(let bytes):
            return isPublicIPv6(bytes)
        }
    }

    private static func isBlockedHostname(_ host: String) -> Bool {
        let blockedNames = [
            "localhost",
            "localhost.localdomain",
            "metadata.google.internal",
        ]
        if blockedNames.contains(host) {
            return true
        }
        return [".localhost", ".local", ".localdomain", ".internal", ".home", ".lan"]
            .contains { host.hasSuffix($0) }
    }

    private static func isPublicIPv4(_ bytes: [UInt8]) -> Bool {
        guard bytes.count == 4 else { return false }
        let value = bytes.reduce(UInt32.zero) { ($0 << 8) | UInt32($1) }

        let blockedRanges: [(UInt32, Int)] = [
            (0x00000000, 8),   // Current network / unspecified
            (0x0A000000, 8),   // Private
            (0x64400000, 10),  // Shared address space
            (0x7F000000, 8),   // Loopback
            (0xA9FE0000, 16),  // Link-local and cloud metadata
            (0xAC100000, 12),  // Private
            (0xC0000000, 24),  // IETF protocol assignments
            (0xC0000200, 24),  // Documentation
            (0xC0586300, 24),  // Deprecated 6to4 relay anycast
            (0xC0A80000, 16),  // Private
            (0xC6120000, 15),  // Benchmarking
            (0xC6336400, 24),  // Documentation
            (0xCB007100, 24),  // Documentation
            (0xE0000000, 4),   // Multicast
            (0xF0000000, 4),   // Reserved / broadcast
        ]
        return !blockedRanges.contains { network, prefix in
            isInIPv4Range(value, network: network, prefixLength: prefix)
        }
    }

    private static func isInIPv4Range(
        _ address: UInt32,
        network: UInt32,
        prefixLength: Int
    ) -> Bool {
        let mask = prefixLength == 0
            ? UInt32.zero
            : UInt32.max << UInt32(32 - prefixLength)
        return (address & mask) == (network & mask)
    }

    private static func isPublicIPv6(_ bytes: [UInt8]) -> Bool {
        guard bytes.count == 16 else { return false }

        // IPv4-mapped IPv6 (::ffff:a.b.c.d).
        if bytes.prefix(10).allSatisfy({ $0 == 0 }),
           bytes[10] == 0xFF,
           bytes[11] == 0xFF {
            return isPublicIPv4(Array(bytes.suffix(4)))
        }

        // Well-known NAT64 prefix (64:ff9b::/96). Validate the embedded IPv4.
        let nat64Prefix: [UInt8] = [0x00, 0x64, 0xFF, 0x9B] + Array(repeating: 0, count: 8)
        if Array(bytes.prefix(12)) == nat64Prefix {
            return isPublicIPv4(Array(bytes.suffix(4)))
        }

        // 6to4 embeds an IPv4 address in bytes 2...5.
        if bytes[0] == 0x20, bytes[1] == 0x02 {
            return isPublicIPv4(Array(bytes[2...5]))
        }

        // Allow only global unicast 2000::/3, then remove reserved sub-ranges.
        guard (bytes[0] & 0xE0) == 0x20 else { return false }

        // Teredo, ORCHID, and documentation ranges are not public destinations.
        if bytes[0...3].elementsEqual([0x20, 0x01, 0x00, 0x00]) {
            return false
        }
        if bytes[0] == 0x20, bytes[1] == 0x01, (bytes[2] & 0xF0) == 0x20 {
            return false
        }
        if bytes[0...3].elementsEqual([0x20, 0x01, 0x0D, 0xB8]) {
            return false
        }
        return true
    }

    private static func resolveHost(_ host: String) async throws -> [IPAddress] {
        try await Task.detached(priority: .utility) {
            try resolveHostBlocking(host)
        }.value
    }

    private static func resolveHostBlocking(_ host: String) throws -> [IPAddress] {
        var hints = addrinfo()
        hints.ai_flags = AI_ADDRCONFIG
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP

        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &result) == 0, let first = result else {
            throw Violation.resolutionFailed
        }
        defer { freeaddrinfo(first) }

        var addresses: [IPAddress] = []
        var cursor: UnsafeMutablePointer<addrinfo>? = first
        while let current = cursor {
            if current.pointee.ai_family == AF_INET,
               let socketAddress = current.pointee.ai_addr {
                let address = socketAddress
                    .withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                        $0.pointee.sin_addr
                    }
                addresses.append(.ipv4(withUnsafeBytes(of: address) { Array($0) }))
            } else if current.pointee.ai_family == AF_INET6,
                      let socketAddress = current.pointee.ai_addr {
                let address = socketAddress
                    .withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                        $0.pointee.sin6_addr
                    }
                addresses.append(.ipv6(withUnsafeBytes(of: address) { Array($0) }))
            }
            cursor = current.pointee.ai_next
        }
        return Array(Set(addresses))
    }
}

struct PublicURLFetchResult {
    let statusCode: Int
    let finalURL: URL
    let data: Data
}

enum PublicURLFetcher {
    static func fetch(rawURL: String) async throws -> PublicURLFetchResult {
        var currentURL = try await PublicURLPolicy.validate(rawURL: rawURL)

        for redirectCount in 0...PublicURLPolicy.maximumRedirects {
            let result = try await fetchOnce(url: currentURL)
            guard (300..<400).contains(result.statusCode),
                  let location = result.redirectLocation else {
                return PublicURLFetchResult(
                    statusCode: result.statusCode,
                    finalURL: currentURL,
                    data: result.data
                )
            }
            guard redirectCount < PublicURLPolicy.maximumRedirects else {
                throw PublicURLPolicy.Violation.tooManyRedirects
            }
            guard let redirectedURL = URL(string: location, relativeTo: currentURL)?.absoluteURL else {
                throw PublicURLPolicy.Violation.invalidURL
            }
            currentURL = try await PublicURLPolicy.validate(rawURL: redirectedURL.absoluteString)
        }
        throw PublicURLPolicy.Violation.tooManyRedirects
    }

    private struct SingleResponse {
        let statusCode: Int
        let redirectLocation: String?
        let data: Data
    }

    private static func fetchOnce(url: URL) async throws -> SingleResponse {
        let delegate = RedirectRejectingDelegate()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 25

        let session = URLSession(
            configuration: configuration,
            delegate: delegate,
            delegateQueue: nil
        )
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.httpMethod = "GET"
        request.setValue("BellLink/1.0 URLReader", forHTTPHeaderField: "User-Agent")
        request.setValue("text/*, application/json, application/xml;q=0.9", forHTTPHeaderField: "Accept")

        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw PublicURLPolicy.Violation.invalidURL
        }
        if response.expectedContentLength > Int64(PublicURLPolicy.maximumResponseBytes) {
            throw PublicURLPolicy.Violation.responseTooLarge
        }

        var data = Data()
        data.reserveCapacity(
            min(
                max(Int(response.expectedContentLength), 0),
                PublicURLPolicy.maximumResponseBytes
            )
        )
        for try await byte in bytes {
            guard data.count < PublicURLPolicy.maximumResponseBytes else {
                throw PublicURLPolicy.Violation.responseTooLarge
            }
            data.append(byte)
        }

        return SingleResponse(
            statusCode: http.statusCode,
            redirectLocation: http.value(forHTTPHeaderField: "Location"),
            data: data
        )
    }
}

private final class RedirectRejectingDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
