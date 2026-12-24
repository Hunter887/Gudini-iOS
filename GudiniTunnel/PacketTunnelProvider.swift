import Foundation
import NetworkExtension

#if canImport(Libbox)
import Libbox
#endif

public final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let store = SharedStore.shared

    #if canImport(Libbox)
    private var boxService: LibboxBoxService?
    #endif

    public override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        guard let configJSON = store.loadActiveConfigJSON(), !configJSON.isEmpty else {
            let error = NSError(
                domain: TunnelConstants.tunnelBundleID,
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Отсутствует активная конфигурация sing-box."]
            )
            store.appendLog("Tunnel: отсутствует активный конфиг", level: "ERROR")
            completionHandler(error)
            return
        }

        let settings = store.loadSettings()
        let tunnelSettings = buildNetworkSettings(settings: settings)

        setTunnelNetworkSettings(tunnelSettings) { [weak self] error in
            guard let self else { return }
            if let error {
                self.store.appendLog("Tunnel: ошибка setTunnelNetworkSettings: \(error.localizedDescription)", level: "ERROR")
                completionHandler(error)
                return
            }

            #if canImport(Libbox)
            do {
                let err = NSErrorPointer(nilLiteral: ())
                guard let service = LibboxNewService(configJSON, nil, err) else {
                    throw err?.pointee ?? NSError(
                        domain: TunnelConstants.tunnelBundleID,
                        code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "Не удалось создать LibboxBoxService."]
                    )
                }
                try service.start()
                self.boxService = service
                self.store.appendLog("Tunnel: Libbox успешно запущен")
                completionHandler(nil)
            } catch {
                self.store.appendLog("Tunnel: ошибка запуска Libbox: \(error.localizedDescription)", level: "ERROR")
                completionHandler(error)
            }
            #else
            self.store.appendLog("Tunnel: сборка без Libbox.xcframework (подключите sing-box Libbox для реального трафика)", level: "WARN")
            let stubError = NSError(
                domain: TunnelConstants.tunnelBundleID,
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Libbox.xcframework не встроен в эту сборку."]
            )
            completionHandler(stubError)
            #endif
        }
    }

    public override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        #if canImport(Libbox)
        if let service = boxService {
            try? service.close()
            boxService = nil
        }
        #endif
        store.appendLog("Tunnel: остановлен (причина: \(reason.rawValue))")
        completionHandler()
    }

    public override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        completionHandler?(nil)
    }

    public override func sleep(completionHandler: @escaping () -> Void) {
        #if canImport(Libbox)
        boxService?.pause()
        #endif
        completionHandler()
    }

    public override func wake() {
        #if canImport(Libbox)
        boxService?.wake()
        #endif
    }

    private func buildNetworkSettings(settings: AppSettings) -> NEPacketTunnelNetworkSettings {
        let network = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        network.mtu = NSNumber(value: TunnelConstants.tunMTU)

        let ipv4 = NEIPv4Settings(addresses: ["172.19.0.1"], subnetMasks: ["255.255.255.252"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        if settings.bypassLAN {
            ipv4.excludedRoutes = [
                NEIPv4Route(destinationAddress: "10.0.0.0", subnetMask: "255.0.0.0"),
                NEIPv4Route(destinationAddress: "172.16.0.0", subnetMask: "255.240.0.0"),
                NEIPv4Route(destinationAddress: "192.168.0.0", subnetMask: "255.255.0.0"),
                NEIPv4Route(destinationAddress: "127.0.0.0", subnetMask: "255.0.0.0")
            ]
        }
        network.ipv4Settings = ipv4

        let dns = NEDNSSettings(servers: [settings.dnsResolver.plainIPv4])
        dns.matchDomains = [""]
        network.dnsSettings = dns

        return network
    }
}
