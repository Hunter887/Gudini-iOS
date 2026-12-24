# Gudini 1.8.3 для iOS

Нативный клиент VPN для iOS (SwiftUI + `NetworkExtension` / `NEPacketTunnelProvider`) на базе конфигурации **sing-box (`Libbox`)**, оформленный в стиле Windows-версии **Gudini 1.8.3**.

[Версия для Windows](https://github.com/Hunter887/GudiniVPN) · [Сборки iOS](https://github.com/Hunter887/Gudini-iOS/actions/workflows/ios-build.yml)

**Статус проекта.** В этом репозитории можно проверить интерфейс. Для рабочего VPN нужно подключить Libbox и настроить подпись приложения и расширения.

<img src="Preview/Start.png" width="270" alt="Первый запуск"> <img src="Preview/Gudini.png" width="270" alt="Тестовые серверы">

Для интерактивного предпросмотра скачайте проект и откройте `Preview/index.html` в браузере. Серверы, пинг и подключение имитируются.

## Структура проекта

- `project.yml` — спецификация **XcodeGen** для автоматической генерации `Gudini.xcodeproj` (приложение `Gudini` + расширение `GudiniTunnel`).
- `.github/workflows/ios-build.yml` — CI-сборка на `macos-15` (позволяет компилировать и проверять проект без Mac).
- `Shared/` — общий код приложения и туннеля:
  - `Models.swift` — модели серверов, подписок, правил, DNS, настроек и логов.
  - `URIParser.swift` — парсер ссылок `vless://`, `vmess://`, `trojan://`, `ss://`, `hy2://` (`hysteria2://`), `wg://` (`wireguard://`), `socks5://`, `http://`.
  - `SingBoxConfigBuilder.swift` — генератор JSON-конфига `sing-box`, настроенный под лимит памяти iOS Packet Tunnel (~50 МБ RAM).
  - `SharedStore.swift` — общее хранилище App Group (`group.com.gudini.vpn`).
- `GudiniApp/` — SwiftUI-интерфейс в тёмно-фиолетовой теме Gudini:
  - `ContentView.swift` — главный экран с кнопкой подключения, таймером, поиском, сортировкой и пингом серверов.
  - `Sheets/` — экраны «Подписки», «Правила», «Настройки», «Журнал».
  - `VPNManager.swift` — управление `NETunnelProviderManager`, TCP-пинг серверов, подписки.
  - `SubscriptionService.swift` — загрузка подписок (Base64 и обычный список URI) с поддержкой `x-hwid`.
- `GudiniTunnel/` — расширение `PacketTunnelProvider.swift` для работы `sing-box` (`Libbox`) внутри `NEPacketTunnelProvider`.

## Поддерживаемые протоколы (iOS MVP)

| Протокол | Статус | Примечание |
| --- | --- | --- |
| VLESS (TLS / Reality / TCP / WS / gRPC / HTTPUpgrade) | Поддерживается | Через `sing-box` (`Libbox`) |
| VMess | Поддерживается | Base64 JSON |
| Trojan | Поддерживается | TLS / WS / gRPC |
| Shadowsocks | Поддерживается | SIP002 и legacy Base64 |
| Hysteria2 | Поддерживается | QUIC + obfs |
| WireGuard | Поддерживается | Стандартный `wg://` |
| SOCKS5 / HTTP | Поддерживается | Прокси-серверы |
| XHTTP / SplitHTTP | Не в базовой сборке | Требует отдельное Xray-ядро |
| AmneziaWG | Не в базовой сборке | Требует отдельный backend (awg) |

## Как собрать без Mac (через GitHub Actions)

1. При отправке изменений в `main` GitHub Actions запускает **Build Gudini iOS**. Запуск также доступен вручную во вкладке **Actions**.
2. Откройте нужный запуск. Одно задание проверяет компиляцию приложения для iOS Simulator, второе собирает интерфейс для устройства.
3. После успешной сборки интерфейса скачайте артефакт **Gudini-UI-ipa**. Внутри находится неподписанный файл `Gudini-UI.ipa` без VPN-расширения.

## Что нужно для реального запуска на iPhone

1. **Apple Developer Account (\$99/год)** — для подписи расширения `NetworkExtension` (`com.apple.developer.networking.networkextension` → `packet-tunnel-provider`) и App Group (`group.com.gudini.vpn`). Бесплатный Apple ID это право не выдаёт.
2. **Подключить `Libbox.xcframework`** (официальная iOS-библиотека `sing-box`) в папку `Frameworks/` и добавить её в зависимости `GudiniTunnel` в `project.yml`. В `PacketTunnelProvider.swift` уже подготовлен блок `#if canImport(Libbox)` для запуска и остановки сервиса.
3. **Иконка приложения** — положить PNG `1024×1024` в `GudiniApp/Assets.xcassets/AppIcon.appiconset/` и указать имя файла в `Contents.json`.
