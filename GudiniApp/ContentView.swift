import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vpn: VPNManager

    @State private var searchText = ""
    @State private var sortByPing = true
    @State private var activeSheet: SheetKind?

    enum SheetKind: Identifiable {
        case rules, subscriptions, settings, logs
        var id: Int { hashValue }
    }

    private var filteredServers: [ServerNode] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = vpn.servers.filter { node in
            if query.isEmpty { return true }
            return node.name.lowercased().contains(query) ||
                   node.host.lowercased().contains(query) ||
                   node.proto.displayName.lowercased().contains(query)
        }
        return list.sorted { a, b in
            if sortByPing {
                let pa = a.pingMs ?? Int.max
                let pb = b.pingMs ?? Int.max
                if pa != pb { return pa < pb }
            }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    var body: some View {
        ZStack {
            GudiniTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    headerBar
                    if let error = vpn.bannerError {
                        errorBanner(error)
                    }
                    heroCard
                    serverSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .rules:
                RulesView().environmentObject(vpn)
            case .subscriptions:
                SubscriptionsView().environmentObject(vpn)
            case .settings:
                SettingsView().environmentObject(vpn)
            case .logs:
                LogsView().environmentObject(vpn)
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(GudiniTheme.accentGradient)
                        .frame(width: 30, height: 30)
                    Image(systemName: "sparkle")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color(hex: 0x211437))
                }
                Text("Gudini")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(GudiniTheme.textPrimary)
                Text("1.8.3")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(GudiniTheme.accentLight)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(GudiniTheme.surfaceElevated)
                    .cornerRadius(6)
            }

            Spacer()

            HStack(spacing: 6) {
                headerIconButton("list.bullet.rectangle", label: "Правила") { activeSheet = .rules }
                headerIconButton("creditcard", label: "Подписки") { activeSheet = .subscriptions }
                headerIconButton("gearshape", label: "Настройки") { activeSheet = .settings }
                headerIconButton("waveform.path.ecg", label: "Журнал") { activeSheet = .logs }
            }
        }
    }

    private func headerIconButton(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(GudiniTheme.accentLight)
                .frame(width: 34, height: 34)
                .background(GudiniTheme.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(GudiniTheme.borderSoft, lineWidth: 1)
                )
                .cornerRadius(10)
        }
        .accessibilityLabel(label)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(GudiniTheme.danger)
            Text(message)
                .font(.system(size: 13))
                .foregroundColor(GudiniTheme.textPrimary)
                .lineLimit(3)
            Spacer()
            Button {
                vpn.bannerError = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(GudiniTheme.textMuted)
            }
        }
        .padding(12)
        .background(GudiniTheme.danger.opacity(0.14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(GudiniTheme.danger.opacity(0.4), lineWidth: 1)
        )
        .cornerRadius(14)
    }

    // MARK: - Hero Connect Card

    private var heroCard: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                GudiniTheme.accent.opacity(vpn.phase == .connected ? 0.52 : 0.25),
                                GudiniTheme.accentDeep.opacity(0.18),
                                .clear
                            ],
                            center: .center,
                            startRadius: 16,
                            endRadius: 108
                        )
                    )
                    .frame(width: 210, height: 210)

                Circle()
                    .stroke(GudiniTheme.accentLight.opacity(0.28), lineWidth: 1)
                    .frame(width: 176, height: 176)

                Circle()
                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 7]))
                    .foregroundColor(GudiniTheme.accentLight.opacity(0.32))
                    .frame(width: 152, height: 152)

                Button {
                    vpn.toggleConnection()
                } label: {
                    ZStack {
                        Circle()
                            .fill(
                                vpn.phase == .connected
                                    ? AnyShapeStyle(GudiniTheme.accentGradient)
                                    : AnyShapeStyle(
                                        RadialGradient(
                                            colors: [Color(hex: 0x6C52AB), Color(hex: 0x291E4C)],
                                            center: .top,
                                            startRadius: 10,
                                            endRadius: 100
                                        )
                                    )
                            )
                            .frame(width: 118, height: 118)
                            .overlay(
                                Circle()
                                    .stroke(GudiniTheme.accentLight.opacity(0.75), lineWidth: 1.5)
                            )
                            .shadow(color: GudiniTheme.accent.opacity(0.55), radius: vpn.phase == .connected ? 26 : 16)

                        if vpn.phase == .connecting || vpn.phase == .disconnecting {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(GudiniTheme.textPrimary)
                                .scaleEffect(1.4)
                        } else {
                            Image(systemName: "power")
                                .font(.system(size: 42, weight: .semibold))
                                .foregroundColor(vpn.phase == .connected ? Color(hex: 0x211437) : GudiniTheme.textPrimary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 6)

            VStack(spacing: 4) {
                Text(vpn.phase.title)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(GudiniTheme.textPrimary)

                if let since = vpn.connectedSince, vpn.phase == .connected {
                    TimelineView(.periodic(from: since, by: 1)) { context in
                        Text(formatDuration(context.date.timeIntervalSince(since)))
                            .font(.system(size: 14, weight: .medium).monospacedDigit())
                            .foregroundColor(GudiniTheme.accentLight)
                    }
                } else {
                    Text(vpn.selectedServer == nil ? "Добавьте сервер в подписках" : "Нажмите кнопку для подключения")
                        .font(.system(size: 13))
                        .foregroundColor(GudiniTheme.textMuted)
                }
            }

            if let server = vpn.selectedServer {
                activeServerBox(server)
            } else {
                Button {
                    activeSheet = .subscriptions
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("Добавить подписку или ключ")
                            .fontWeight(.semibold)
                    }
                    .foregroundColor(Color(hex: 0x211437))
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(GudiniTheme.accentGradient)
                    .cornerRadius(14)
                }
            }
        }
        .padding(18)
        .background(GudiniTheme.heroGradient)
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(GudiniTheme.border, lineWidth: 1)
        )
        .cornerRadius(24)
    }

    private func activeServerBox(_ server: ServerNode) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(server.flagEmoji)
                    .font(.system(size: 24))
                Text(server.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(GudiniTheme.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
            Divider()
                .overlay(Color(hex: 0x342C49))
            HStack {
                Text(server.subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(GudiniTheme.textSecondary)
                Spacer()
                Text(server.pingMs.map { "\($0) мс" } ?? "—")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundColor(GudiniTheme.accentLight)
            }
        }
        .padding(14)
        .background(Color(hex: 0x100E1D, alpha: 0.65))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(GudiniTheme.borderSoft, lineWidth: 1)
        )
        .cornerRadius(16)
    }

    // MARK: - Servers List

    private var serverSection: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Серверы")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(GudiniTheme.textPrimary)
                Text("\(vpn.servers.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(GudiniTheme.accentLight)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: 0x30254B))
                    .cornerRadius(8)

                Spacer()

                Button {
                    Task { await vpn.pingAllServers() }
                } label: {
                    HStack(spacing: 5) {
                        if vpn.isPinging {
                            ProgressView()
                                .scaleEffect(0.7)
                                .tint(GudiniTheme.accentLight)
                        } else {
                            Image(systemName: "waveform.path")
                        }
                        Text("Пинг")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(GudiniTheme.accentLight)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(GudiniTheme.surfaceElevated)
                    .cornerRadius(10)
                }

                Button {
                    Task { await vpn.updateAllSubscriptions() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(GudiniTheme.accentLight)
                        .frame(width: 34, height: 32)
                        .background(GudiniTheme.surfaceElevated)
                        .cornerRadius(10)
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(GudiniTheme.textMuted)
                    TextField("Поиск по названию или адресу", text: $searchText)
                        .font(.system(size: 14))
                        .foregroundColor(GudiniTheme.textPrimary)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(GudiniTheme.textMuted)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(GudiniTheme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(GudiniTheme.borderSoft, lineWidth: 1)
                )
                .cornerRadius(12)

                Button {
                    sortByPing.toggle()
                } label: {
                    Text(sortByPing ? "Пинг ↑" : "Имя ↑")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(GudiniTheme.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(GudiniTheme.surfaceElevated)
                        .cornerRadius(12)
                }
            }

            if filteredServers.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 28))
                        .foregroundColor(GudiniTheme.textMuted)
                    Text(vpn.servers.isEmpty ? "Список серверов пуст" : "Ничего не найдено")
                        .font(.system(size: 14))
                        .foregroundColor(GudiniTheme.textMuted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .background(GudiniTheme.surface.opacity(0.6))
                .cornerRadius(16)
            } else {
                LazyVStack(spacing: 9) {
                    ForEach(filteredServers) { server in
                        serverRow(server)
                    }
                }
            }
        }
    }

    private func serverRow(_ server: ServerNode) -> some View {
        let isSelected = vpn.selectedServer?.id == server.id
        return Button {
            vpn.selectServer(server)
        } label: {
            HStack(spacing: 12) {
                Text(server.flagEmoji)
                    .font(.system(size: 26))

                VStack(alignment: .leading, spacing: 3) {
                    Text(server.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(GudiniTheme.textPrimary)
                        .lineLimit(1)
                    Text(server.subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(GudiniTheme.textMuted)
                        .lineLimit(1)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(GudiniTheme.accentLight)
                        .font(.system(size: 18))
                }

                Text(server.pingMs.map { "\($0) мс" } ?? "—")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundColor(pingColor(server.pingMs))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(GudiniTheme.background.opacity(0.8))
                    .cornerRadius(8)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(isSelected ? Color(hex: 0x261E41) : GudiniTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSelected ? GudiniTheme.accentLight.opacity(0.75) : GudiniTheme.borderSoft, lineWidth: isSelected ? 1.4 : 1)
            )
            .cornerRadius(14)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                vpn.deleteServer(server)
            } label: {
                Label("Удалить сервер", systemImage: "trash")
            }
        }
    }

    private func pingColor(_ ping: Int?) -> Color {
        guard let ping else { return GudiniTheme.textMuted }
        if ping < 90 { return GudiniTheme.success }
        if ping < 180 { return GudiniTheme.accentLight }
        return GudiniTheme.danger
    }

    private func formatDuration(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}
