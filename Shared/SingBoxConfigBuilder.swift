import Foundation

public enum SingBoxConfigBuilder {
    public static func buildConfigJSON(
        server: ServerNode,
        settings: AppSettings,
        rules: [CustomRule]
    ) throws -> String {
        let parsed = try URIParser.parse(server.rawURI, subscriptionID: server.subscriptionID)

        var dnsServers: [[String: Any]] = [
            [
                "tag": "remote-dns",
                "address": settings.dnsResolver.address,
                "detour": "vpn"
            ],
            [
                "tag": "local-dns",
                "address": "local",
                "detour": "direct"
            ]
        ]

        if settings.dnsResolver == .system {
            dnsServers[0]["address"] = "https://1.1.1.1/dns-query"
        }

        var routeRules: [[String: Any]] = [
            ["protocol": "dns", "outbound": "dns-out"]
        ]

        if settings.bypassLAN || settings.routingMode == .bypassLAN || settings.routingMode == .bypassRU {
            routeRules.append(["ip_is_private": true, "outbound": "direct"])
        }

        if settings.routingMode == .bypassRU {
            routeRules.append([
                "domain_suffix": [".ru", ".xn--p1ai", ".su"],
                "outbound": "direct"
            ])
        }

        for rule in rules where rule.enabled {
            let trimmed = rule.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            routeRules.append([
                rule.matchType.rawValue: [trimmed],
                "outbound": rule.action.rawValue
            ])
        }

        let config: [String: Any] = [
            "log": [
                "level": "info",
                "timestamp": true
            ],
            "dns": [
                "servers": dnsServers,
                "rules": [
                    ["outbound": "any", "server": "local-dns"]
                ],
                "final": "remote-dns",
                "strategy": "prefer_ipv4"
            ],
            "inbounds": [
                [
                    "type": "tun",
                    "tag": "tun-in",
                    "inet4_address": TunnelConstants.tunAddress,
                    "mtu": TunnelConstants.tunMTU,
                    "auto_route": true,
                    "strict_route": settings.killSwitch,
                    "stack": "system",
                    "sniff": true,
                    "sniff_override_destination": true
                ]
            ],
            "outbounds": [
                parsed.outbound,
                ["type": "direct", "tag": "direct"],
                ["type": "block", "tag": "block"],
                ["type": "dns", "tag": "dns-out"]
            ],
            "route": [
                "rules": routeRules,
                "auto_detect_interface": true,
                "final": "vpn"
            ]
        ]

        let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
        guard let text = String(data: data, encoding: .utf8) else {
            throw URIParserError.invalidFormat
        }
        return text
    }
}
