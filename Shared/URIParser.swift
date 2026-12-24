import Foundation

public enum URIParserError: LocalizedError {
    case invalidFormat
    case unsupportedProtocol(String)
    case unsupportedTransport(String)
    case missingField(String)
    case invalidPort
    case invalidBase64

    public var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "Проверьте формат ссылки подключения."
        case .unsupportedProtocol(let scheme):
            return "Протокол \(scheme) пока не поддерживается в iOS-ядре sing-box."
        case .unsupportedTransport(let transport):
            return "Транспорт \(transport) требует Xray-ядро и недоступен в текущей iOS-сборке."
        case .missingField(let field):
            return "Отсутствует обязательный параметр: \(field)."
        case .invalidPort:
            return "Некорректный порт сервера."
        case .invalidBase64:
            return "Не удалось декодировать Base64."
        }
    }
}

public struct ParsedOutbound {
    public let node: ServerNode
    public let outbound: [String: Any]
}

public enum URIParser {
    public static func parseNode(_ rawURI: String, subscriptionID: UUID? = nil) throws -> ServerNode {
        return try parse(rawURI, subscriptionID: subscriptionID).node
    }

    public static func parse(_ rawURI: String, subscriptionID: UUID? = nil) throws -> ParsedOutbound {
        let trimmed = rawURI.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let schemeEnd = trimmed.range(of: "://") else {
            throw URIParserError.invalidFormat
        }
        let scheme = String(trimmed[..<schemeEnd.lowerBound]).lowercased()

        switch scheme {
        case "vless":
            return try parseVLESS(trimmed, subscriptionID: subscriptionID)
        case "vmess":
            return try parseVMess(trimmed, subscriptionID: subscriptionID)
        case "trojan":
            return try parseTrojan(trimmed, subscriptionID: subscriptionID)
        case "ss":
            return try parseShadowsocks(trimmed, subscriptionID: subscriptionID)
        case "hy2", "hysteria2":
            return try parseHysteria2(trimmed, subscriptionID: subscriptionID)
        case "wg", "wireguard":
            return try parseWireGuard(trimmed, subscriptionID: subscriptionID)
        case "socks5", "socks":
            return try parseProxy(trimmed, proto: .socks, subscriptionID: subscriptionID)
        case "http":
            return try parseProxy(trimmed, proto: .http, subscriptionID: subscriptionID)
        case "awg", "amneziawg":
            throw URIParserError.unsupportedProtocol("AmneziaWG")
        default:
            throw URIParserError.unsupportedProtocol(scheme)
        }
    }

    // MARK: - VLESS

    private static func parseVLESS(_ raw: String, subscriptionID: UUID?) throws -> ParsedOutbound {
        guard let components = URLComponents(string: raw),
              let host = components.host, !host.isEmpty,
              let port = components.port, port > 0 && port <= 65535 else {
            throw URIParserError.invalidFormat
        }
        guard let uuid = components.user, !uuid.isEmpty else {
            throw URIParserError.missingField("UUID")
        }

        let query = queryDictionary(components)
        let rawType = (query["type"] ?? query["network"] ?? "tcp").lowercased()
        let transport = (rawType == "raw" || rawType.isEmpty) ? "tcp" : rawType
        if transport == "xhttp" || transport == "splithttp" {
            throw URIParserError.unsupportedTransport(transport.uppercased())
        }

        let security = (query["security"] ?? "none").lowercased()
        var outbound: [String: Any] = [
            "type": "vless",
            "tag": "vpn",
            "server": host,
            "server_port": port,
            "uuid": uuid
        ]

        if let flow = query["flow"], !flow.isEmpty {
            outbound["flow"] = flow
        }

        if let tls = buildTLS(query: query, host: host, security: security) {
            outbound["tls"] = tls
        }

        if let tx = buildTransport(query: query, host: host, transport: transport) {
            outbound["transport"] = tx
        }

        let name = decodedFragment(components) ?? host
        let node = ServerNode(
            name: name,
            rawURI: raw,
            proto: .vless,
            host: host,
            port: port,
            transport: transport.uppercased(),
            security: security.uppercased(),
            countryCode: guessCountryCode(from: name),
            subscriptionID: subscriptionID
        )
        return ParsedOutbound(node: node, outbound: outbound)
    }

    // MARK: - VMess

    private static func parseVMess(_ raw: String, subscriptionID: UUID?) throws -> ParsedOutbound {
        let body = String(raw.dropFirst("vmess://".count))
        let payload = body.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? body
        let data = try decodeBase64(payload)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URIParserError.invalidFormat
        }
        guard let host = stringValue(json["add"]), !host.isEmpty,
              let port = intValue(json["port"]), port > 0 && port <= 65535,
              let uuid = stringValue(json["id"]), !uuid.isEmpty else {
            throw URIParserError.missingField("add/port/id")
        }

        let alterId = intValue(json["aid"]) ?? 0
        let cipher = stringValue(json["scy"]) ?? "auto"
        let net = (stringValue(json["net"]) ?? "tcp").lowercased()
        let tlsFlag = (stringValue(json["tls"]) ?? "").lowercased()
        let security = (tlsFlag == "tls") ? "tls" : "none"

        var outbound: [String: Any] = [
            "type": "vmess",
            "tag": "vpn",
            "server": host,
            "server_port": port,
            "uuid": uuid,
            "alter_id": alterId,
            "security": cipher
        ]

        var query: [String: String] = [:]
        if let sni = stringValue(json["sni"]), !sni.isEmpty { query["sni"] = sni }
        if let wsHost = stringValue(json["host"]), !wsHost.isEmpty { query["host"] = wsHost }
        if let path = stringValue(json["path"]), !path.isEmpty { query["path"] = path }
        if let alpn = stringValue(json["alpn"]), !alpn.isEmpty { query["alpn"] = alpn }
        if let fp = stringValue(json["fp"]), !fp.isEmpty { query["fp"] = fp }

        if let tls = buildTLS(query: query, host: host, security: security) {
            outbound["tls"] = tls
        }
        if let tx = buildTransport(query: query, host: host, transport: net) {
            outbound["transport"] = tx
        }

        let name = stringValue(json["ps"]) ?? host
        let node = ServerNode(
            name: name,
            rawURI: raw,
            proto: .vmess,
            host: host,
            port: port,
            transport: net.uppercased(),
            security: security.uppercased(),
            countryCode: guessCountryCode(from: name),
            subscriptionID: subscriptionID
        )
        return ParsedOutbound(node: node, outbound: outbound)
    }

    // MARK: - Trojan

    private static func parseTrojan(_ raw: String, subscriptionID: UUID?) throws -> ParsedOutbound {
        guard let components = URLComponents(string: raw),
              let host = components.host, !host.isEmpty,
              let port = components.port, port > 0 && port <= 65535 else {
            throw URIParserError.invalidFormat
        }
        guard let password = components.user, !password.isEmpty else {
            throw URIParserError.missingField("password")
        }

        let query = queryDictionary(components)
        let transport = (query["type"] ?? query["network"] ?? "tcp").lowercased()
        let security = (query["security"] ?? "tls").lowercased()

        var outbound: [String: Any] = [
            "type": "trojan",
            "tag": "vpn",
            "server": host,
            "server_port": port,
            "password": password
        ]

        if let tls = buildTLS(query: query, host: host, security: security) {
            outbound["tls"] = tls
        }
        if let tx = buildTransport(query: query, host: host, transport: transport) {
            outbound["transport"] = tx
        }

        let name = decodedFragment(components) ?? host
        let node = ServerNode(
            name: name,
            rawURI: raw,
            proto: .trojan,
            host: host,
            port: port,
            transport: transport.uppercased(),
            security: security.uppercased(),
            countryCode: guessCountryCode(from: name),
            subscriptionID: subscriptionID
        )
        return ParsedOutbound(node: node, outbound: outbound)
    }

    // MARK: - Shadowsocks

    private static func parseShadowsocks(_ raw: String, subscriptionID: UUID?) throws -> ParsedOutbound {
        let stripped = String(raw.dropFirst("ss://".count))
        let hashSplit = stripped.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        let mainPart = String(hashSplit[0])
        let name = hashSplit.count > 1 ? (String(hashSplit[1]).removingPercentEncoding ?? String(hashSplit[1])) : ""

        let querySplit = mainPart.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        var userAndHost = String(querySplit[0]).trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        if !userAndHost.contains("@") {
            let decoded = try decodeBase64(userAndHost)
            guard let text = String(data: decoded, encoding: .utf8) else {
                throw URIParserError.invalidBase64
            }
            userAndHost = text
        }

        guard let atIdx = userAndHost.lastIndex(of: "@") else {
            throw URIParserError.invalidFormat
        }
        var auth = String(userAndHost[..<atIdx]).removingPercentEncoding ?? String(userAndHost[..<atIdx])
        let serverPart = String(userAndHost[userAndHost.index(after: atIdx)...])

        if !auth.contains(":") {
            let decoded = try decodeBase64(auth)
            guard let text = String(data: decoded, encoding: .utf8) else {
                throw URIParserError.invalidBase64
            }
            auth = text
        }

        let authParts = auth.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard authParts.count == 2 else { throw URIParserError.missingField("method:password") }
        var method = String(authParts[0]).lowercased()
        if method == "chacha20-poly1305" { method = "chacha20-ietf-poly1305" }
        let password = String(authParts[1])

        let (host, port) = try splitHostPort(serverPart)
        let outbound: [String: Any] = [
            "type": "shadowsocks",
            "tag": "vpn",
            "server": host,
            "server_port": port,
            "method": method,
            "password": password
        ]

        let displayName = name.isEmpty ? host : name
        let node = ServerNode(
            name: displayName,
            rawURI: raw,
            proto: .shadowsocks,
            host: host,
            port: port,
            transport: "TCP/UDP",
            security: "AEAD",
            countryCode: guessCountryCode(from: displayName),
            subscriptionID: subscriptionID
        )
        return ParsedOutbound(node: node, outbound: outbound)
    }

    // MARK: - Hysteria2

    private static func parseHysteria2(_ raw: String, subscriptionID: UUID?) throws -> ParsedOutbound {
        guard let components = URLComponents(string: raw),
              let host = components.host, !host.isEmpty,
              let port = components.port, port > 0 && port <= 65535 else {
            throw URIParserError.invalidFormat
        }
        guard let password = components.user, !password.isEmpty else {
            throw URIParserError.missingField("password")
        }

        let query = queryDictionary(components)
        let insecure = (query["insecure"] == "1" || query["insecure"]?.lowercased() == "true")
        let sni = query["sni"] ?? host

        var outbound: [String: Any] = [
            "type": "hysteria2",
            "tag": "vpn",
            "server": host,
            "server_port": port,
            "password": password,
            "tls": [
                "enabled": true,
                "server_name": sni,
                "insecure": insecure
            ]
        ]

        if let obfs = query["obfs"], !obfs.isEmpty {
            var obfsDict: [String: Any] = ["type": obfs]
            if let obfsPass = query["obfs-password"], !obfsPass.isEmpty {
                obfsDict["password"] = obfsPass
            }
            outbound["obfs"] = obfsDict
        }

        let name = decodedFragment(components) ?? host
        let node = ServerNode(
            name: name,
            rawURI: raw,
            proto: .hysteria2,
            host: host,
            port: port,
            transport: "QUIC",
            security: "TLS",
            countryCode: guessCountryCode(from: name),
            subscriptionID: subscriptionID
        )
        return ParsedOutbound(node: node, outbound: outbound)
    }

    // MARK: - WireGuard

    private static func parseWireGuard(_ raw: String, subscriptionID: UUID?) throws -> ParsedOutbound {
        guard let components = URLComponents(string: raw),
              let host = components.host, !host.isEmpty,
              let port = components.port, port > 0 && port <= 65535 else {
            throw URIParserError.invalidFormat
        }
        guard let privateKey = components.user, !privateKey.isEmpty else {
            throw URIParserError.missingField("privateKey")
        }

        let query = queryDictionary(components)
        guard let publicKey = query["publickey"] ?? query["peer_public_key"], !publicKey.isEmpty else {
            throw URIParserError.missingField("publickey")
        }

        let addresses = (query["address"] ?? "172.16.0.2/32")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var outbound: [String: Any] = [
            "type": "wireguard",
            "tag": "vpn",
            "server": host,
            "server_port": port,
            "local_address": addresses,
            "private_key": privateKey,
            "peer_public_key": publicKey
        ]

        if let psk = query["presharedkey"] ?? query["psk"], !psk.isEmpty {
            outbound["pre_shared_key"] = psk
        }
        if let mtuStr = query["mtu"], let mtu = Int(mtuStr), mtu >= 576 && mtu <= 1500 {
            outbound["mtu"] = mtu
        }

        let name = decodedFragment(components) ?? host
        let node = ServerNode(
            name: name,
            rawURI: raw,
            proto: .wireguard,
            host: host,
            port: port,
            transport: "UDP",
            security: "NOISE",
            countryCode: guessCountryCode(from: name),
            subscriptionID: subscriptionID
        )
        return ParsedOutbound(node: node, outbound: outbound)
    }

    // MARK: - SOCKS5 / HTTP

    private static func parseProxy(_ raw: String, proto: VPNProtocol, subscriptionID: UUID?) throws -> ParsedOutbound {
        guard let components = URLComponents(string: raw),
              let host = components.host, !host.isEmpty,
              let port = components.port, port > 0 && port <= 65535 else {
            throw URIParserError.invalidFormat
        }

        var outbound: [String: Any] = [
            "type": proto == .socks ? "socks" : "http",
            "tag": "vpn",
            "server": host,
            "server_port": port
        ]
        if proto == .socks { outbound["version"] = "5" }
        if let user = components.user, !user.isEmpty { outbound["username"] = user }
        if let pass = components.password, !pass.isEmpty { outbound["password"] = pass }

        let name = decodedFragment(components) ?? host
        let node = ServerNode(
            name: name,
            rawURI: raw,
            proto: proto,
            host: host,
            port: port,
            transport: "TCP",
            security: "NONE",
            countryCode: guessCountryCode(from: name),
            subscriptionID: subscriptionID
        )
        return ParsedOutbound(node: node, outbound: outbound)
    }

    // MARK: - Helpers

    private static func buildTLS(query: [String: String], host: String, security: String) -> [String: Any]? {
        guard security == "tls" || security == "reality" else { return nil }
        var tls: [String: Any] = [
            "enabled": true,
            "server_name": query["sni"] ?? query["peer"] ?? host
        ]

        if let alpn = query["alpn"], !alpn.isEmpty {
            tls["alpn"] = alpn.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }

        let insecure = (query["allowInsecure"] == "1" || query["insecure"] == "1" || query["allowInsecure"]?.lowercased() == "true")
        if insecure {
            tls["insecure"] = true
        }

        if let fp = query["fp"], !fp.isEmpty {
            tls["utls"] = [
                "enabled": true,
                "fingerprint": fp
            ]
        }

        if security == "reality" {
            var reality: [String: Any] = ["enabled": true]
            if let pbk = query["pbk"], !pbk.isEmpty { reality["public_key"] = pbk }
            if let sid = query["sid"], !sid.isEmpty { reality["short_id"] = sid }
            tls["reality"] = reality
        }

        return tls
    }

    private static func buildTransport(query: [String: String], host: String, transport: String) -> [String: Any]? {
        switch transport {
        case "ws":
            var ws: [String: Any] = [
                "type": "ws",
                "path": query["path"] ?? "/"
            ]
            if let wsHost = query["host"], !wsHost.isEmpty {
                ws["headers"] = ["Host": wsHost]
            }
            return ws
        case "grpc":
            var grpc: [String: Any] = ["type": "grpc"]
            if let service = query["serviceName"] ?? query["path"], !service.isEmpty {
                grpc["service_name"] = service
            }
            return grpc
        case "httpupgrade":
            var hu: [String: Any] = [
                "type": "httpupgrade",
                "path": query["path"] ?? "/"
            ]
            if let h = query["host"], !h.isEmpty { hu["host"] = h }
            return hu
        default:
            return nil
        }
    }

    private static func queryDictionary(_ components: URLComponents) -> [String: String] {
        var result: [String: String] = [:]
        for item in components.queryItems ?? [] {
            if let value = item.value {
                result[item.name] = value
            }
        }
        return result
    }

    private static func decodedFragment(_ components: URLComponents) -> String? {
        guard let fragment = components.fragment, !fragment.isEmpty else { return nil }
        return fragment.removingPercentEncoding ?? fragment
    }

    private static func decodeBase64(_ input: String) throws -> Data {
        var cleaned = input
            .filter { !$0.isWhitespace }
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = cleaned.count % 4
        if remainder != 0 {
            cleaned += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: cleaned) else {
            throw URIParserError.invalidBase64
        }
        return data
    }

    private static func splitHostPort(_ value: String) throws -> (String, Int) {
        if value.hasPrefix("["), let close = value.firstIndex(of: "]") {
            let host = String(value[value.index(after: value.startIndex)..<close])
            let rest = value[value.index(after: close)...]
            guard rest.hasPrefix(":"), let port = Int(rest.dropFirst()), port > 0 && port <= 65535 else {
                throw URIParserError.invalidPort
            }
            return (host, port)
        }
        guard let colon = value.lastIndex(of: ":") else {
            throw URIParserError.invalidPort
        }
        let host = String(value[..<colon])
        let portString = String(value[value.index(after: colon)...])
        guard !host.isEmpty, let port = Int(portString), port > 0 && port <= 65535 else {
            throw URIParserError.invalidPort
        }
        return (host, port)
    }

    private static func stringValue(_ any: Any?) -> String? {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return nil
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let s = any as? String { return Int(s) }
        if let n = any as? NSNumber { return n.intValue }
        return nil
    }

    public static func guessCountryCode(from name: String) -> String? {
        let lower = name.lowercased()
        let map: [(String, [String])] = [
            ("FI", ["finland", "финлянд", "helsinki", "хельсинки", "🇫🇮"]),
            ("SE", ["sweden", "швеци", "stockholm", "стокгольм", "🇸🇪"]),
            ("DE", ["germany", "герман", "frankfurt", "франкфурт", "berlin", "берлин", "🇩🇪"]),
            ("NL", ["netherlands", "нидерланд", "amsterdam", "амстердам", "🇳🇱"]),
            ("PL", ["poland", "польш", "warsaw", "варшав", "🇵🇱"]),
            ("US", ["usa", "united states", "сша", "new york", "нью-йорк", "los angeles", "🇺🇸"]),
            ("GB", ["uk", "britain", "великобритан", "london", "лондон", "🇬🇧"]),
            ("FR", ["france", "франц", "paris", "париж", "🇫🇷"]),
            ("CH", ["switzerland", "швейцар", "zurich", "цюрих", "🇨🇭"]),
            ("TR", ["turkey", "турц", "istanbul", "стамбул", "🇹🇷"]),
            ("KZ", ["kazakhstan", "казахстан", "almaty", "алматы", "🇰🇿"]),
            ("JP", ["japan", "япони", "tokyo", "токио", "🇯🇵"]),
            ("SG", ["singapore", "сингапур", "🇸🇬"]),
            ("EE", ["estonia", "эстони", "tallinn", "таллин", "🇪🇪"]),
            ("LV", ["latvia", "латви", "riga", "рига", "🇱🇻"]),
            ("LT", ["lithuania", "литв", "vilnius", "вильнюс", "🇱🇹"]),
            ("RU", ["russia", "росси", "moscow", "москв", "🇷🇺"])
        ]
        for (code, keywords) in map {
            if keywords.contains(where: { lower.contains($0) }) {
                return code
            }
        }
        return nil
    }
}
