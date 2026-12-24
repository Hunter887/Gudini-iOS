import Foundation

public enum TunnelConstants {
    public static let appBundleID = "com.gudini.vpn"
    public static let tunnelBundleID = "com.gudini.vpn.tunnel"
    public static let appGroupID = "group.com.gudini.vpn"
    public static let tunnelLocalizedDescription = "Gudini VPN"

    // Safe defaults tuned for iOS NEPacketTunnelProvider (~50 MB RAM limit)
    public static let tunAddress = "172.19.0.1/30"
    public static let tunMTU = 1408
    public static let localMixedPort = 10808
    public static let maxLogLines = 300
}

public enum VPNProtocol: String, Codable, CaseIterable {
    case vless
    case vmess
    case trojan
    case shadowsocks
    case hysteria2
    case wireguard
    case socks
    case http

    public var displayName: String {
        switch self {
        case .vless: return "VLESS"
        case .vmess: return "VMess"
        case .trojan: return "Trojan"
        case .shadowsocks: return "Shadowsocks"
        case .hysteria2: return "Hysteria2"
        case .wireguard: return "WireGuard"
        case .socks: return "SOCKS5"
        case .http: return "HTTP"
        }
    }
}

public struct ServerNode: Identifiable, Codable, Equatable, Hashable {
    public let id: UUID
    public var name: String
    public var rawURI: String
    public var proto: VPNProtocol
    public var host: String
    public var port: Int
    public var transport: String
    public var security: String
    public var countryCode: String?
    public var pingMs: Int?
    public var subscriptionID: UUID?

    public init(
        id: UUID = UUID(),
        name: String,
        rawURI: String,
        proto: VPNProtocol,
        host: String,
        port: Int,
        transport: String = "TCP",
        security: String = "TLS",
        countryCode: String? = nil,
        pingMs: Int? = nil,
        subscriptionID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.rawURI = rawURI
        self.proto = proto
        self.host = host
        self.port = port
        self.transport = transport
        self.security = security
        self.countryCode = countryCode
        self.pingMs = pingMs
        self.subscriptionID = subscriptionID
    }

    public var subtitle: String {
        var parts = [proto.displayName]
        if !transport.isEmpty { parts.append(transport.uppercased()) }
        if !security.isEmpty && security.lowercased() != "none" {
            parts.append(security.uppercased())
        }
        return parts.joined(separator: " · ")
    }

    public var flagEmoji: String {
        guard let code = countryCode?.uppercased(), code.count == 2 else {
            return "🌐"
        }
        let base: UInt32 = 127397
        var scalarView = String.UnicodeScalarView()
        for scalar in code.unicodeScalars {
            guard scalar.value >= 65 && scalar.value <= 90,
                  let flag = UnicodeScalar(base + scalar.value) else {
                return "🌐"
            }
            scalarView.append(flag)
        }
        return String(scalarView)
    }
}

public struct Subscription: Identifiable, Codable, Equatable {
    public let id: UUID
    public var name: String
    public var url: String
    public var lastUpdated: Date?
    public var serverCount: Int
    public var autoUpdate: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        url: String,
        lastUpdated: Date? = nil,
        serverCount: Int = 0,
        autoUpdate: Bool = true
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.lastUpdated = lastUpdated
        self.serverCount = serverCount
        self.autoUpdate = autoUpdate
    }
}

public enum DNSResolver: Int, Codable, CaseIterable, Identifiable {
    case cloudflare = 0
    case google = 1
    case quad9 = 2
    case system = 3

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .cloudflare: return "Cloudflare (1.1.1.1)"
        case .google: return "Google (8.8.8.8)"
        case .quad9: return "Quad9 (9.9.9.9)"
        case .system: return "Системный DNS"
        }
    }

    public var address: String {
        switch self {
        case .cloudflare: return "https://1.1.1.1/dns-query"
        case .google: return "https://8.8.8.8/dns-query"
        case .quad9: return "https://9.9.9.9/dns-query"
        case .system: return "local"
        }
    }

    public var plainIPv4: String {
        switch self {
        case .cloudflare: return "1.1.1.1"
        case .google: return "8.8.8.8"
        case .quad9: return "9.9.9.9"
        case .system: return "1.1.1.1"
        }
    }
}

public enum RoutingMode: String, Codable, CaseIterable, Identifiable {
    case global
    case bypassLAN
    case bypassRU

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .global: return "Весь трафик"
        case .bypassLAN: return "Кроме локальной сети"
        case .bypassRU: return "Обход РФ (.ru / .рф)"
        }
    }
}

public struct CustomRule: Identifiable, Codable, Equatable {
    public enum Action: String, Codable, CaseIterable {
        case proxy = "vpn"
        case direct = "direct"
        case block = "block"

        public var title: String {
            switch self {
            case .proxy: return "Через VPN"
            case .direct: return "Напрямую"
            case .block: return "Блокировать"
            }
        }
    }

    public enum MatchType: String, Codable, CaseIterable {
        case domainSuffix = "domain_suffix"
        case domainKeyword = "domain_keyword"
        case ipCIDR = "ip_cidr"

        public var title: String {
            switch self {
            case .domainSuffix: return "Домен"
            case .domainKeyword: return "Ключевое слово"
            case .ipCIDR: return "IP / CIDR"
            }
        }
    }

    public let id: UUID
    public var matchType: MatchType
    public var value: String
    public var action: Action
    public var enabled: Bool

    public init(
        id: UUID = UUID(),
        matchType: MatchType = .domainSuffix,
        value: String,
        action: Action = .direct,
        enabled: Bool = true
    ) {
        self.id = id
        self.matchType = matchType
        self.value = value
        self.action = action
        self.enabled = enabled
    }
}

public struct AppSettings: Codable, Equatable {
    public var dnsResolver: DNSResolver
    public var routingMode: RoutingMode
    public var killSwitch: Bool
    public var autoConnectOnDemand: Bool
    public var sendHWID: Bool
    public var bypassLAN: Bool

    public init(
        dnsResolver: DNSResolver = .cloudflare,
        routingMode: RoutingMode = .bypassLAN,
        killSwitch: Bool = false,
        autoConnectOnDemand: Bool = false,
        sendHWID: Bool = true,
        bypassLAN: Bool = true
    ) {
        self.dnsResolver = dnsResolver
        self.routingMode = routingMode
        self.killSwitch = killSwitch
        self.autoConnectOnDemand = autoConnectOnDemand
        self.sendHWID = sendHWID
        self.bypassLAN = bypassLAN
    }
}

public struct TunnelLogEntry: Identifiable, Codable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let level: String
    public let message: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), level: String = "INFO", message: String) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.message = message
    }
}
