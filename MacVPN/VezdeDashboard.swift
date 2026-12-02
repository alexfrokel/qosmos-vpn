import ImageIO
import SwiftUI

struct VezdeDashboard: View {
    @ObservedObject var model: VPNModel
    @ObservedObject var preferences: AppPreferences
    var openSubscription: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingCountries = false

    private let ink = VezdeLayout.ink
    private let muted = VezdeLayout.muted
    private let mint = VezdeLayout.mint
    private var highlighted: Bool { model.state == .connected }
    private var automatic: Bool { model.voxCountry == VPNModel.automaticCountry }
    private var panel: Color { VezdeLayout.panel(connected: highlighted) }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            header
            hero
            if model.voxActivated {
                connectionButton
                countryPicker
                protocolPicker
                statistics
            } else {
                activationButton
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(width: VezdeLayout.width)
        .background(VezdeLayout.background(connected: highlighted))
        .foregroundStyle(ink)
        .tint(mint)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: highlighted)
        .onAppear {
            if model.voxActivated && model.voxCountries.isEmpty { model.loadVoxCountries() }
            model.refreshVoxUsage()
        }
        .task(id: highlighted) {
            guard highlighted else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 60_000_000_000) }
                catch { return }
                model.refreshVoxUsage()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 34, height: 34)
                .saturation(highlighted ? 1 : 0)
                .accessibilityHidden(true)
            VezdeWordmark(connected: highlighted)
            Spacer()
            headerButton("person.crop.circle", title: "Профиль", action: openSubscription)
            headerButton("gearshape", title: "Настройки") {
                preferences.refreshLoginStatus()
                model.showSettings = true
            }
        }
    }

    private func headerButton(_ icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .frame(width: 35, height: 35)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(VezdePress())
        .accessibilityLabel(preferences.text(title))
        .help(preferences.text(title))
    }

    private var hero: some View {
        VStack(spacing: 3) {
            VezdeMascotArt(state: model.state)
                .frame(maxWidth: .infinity)
                .padding(.top, 9)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 7) {
                if highlighted, let exitIP = model.exitIP {
                    HStack(spacing: 7) {
                        Circle().fill(mint).frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                        Text(exitIP)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(mint)
                            .textSelection(.enabled)
                            .accessibilityLabel(preferences.text("IP выхода VPN") + " " + exitIP)
                        if let activeProtocol = model.connectedVoxProtocol {
                            Text(activeProtocol.label)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(mint)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(mint.opacity(0.12), in: Capsule())
                                .accessibilityLabel(preferences.text("Активный протокол") + " " + activeProtocol.label)
                        }
                    }
                }
                Text(preferences.text(model.stateLabel))
                    .font(.system(size: 37, weight: .bold, design: .rounded))
                    .tracking(-1.5)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                if model.isIdle && model.tunnelInUse {
                    Text(preferences.text(model.detail))
                        .font(.system(size: 12))
                        .foregroundStyle(muted)
                    Button(preferences.text("Обновить статус")) {
                        model.refreshTerminal(refreshIP: true)
                    }
                    .buttonStyle(.link)
                } else if model.isIdle && model.internetBlocked {
                    Text(preferences.text(model.detail))
                        .font(.system(size: 12))
                        .foregroundStyle(muted)
                    Button(preferences.text("Вернуть доступ"), action: model.restoreInternet)
                        .buttonStyle(.link)
                } else if model.voxActivated && !["Системный VPN активен.", "VPN отключён."].contains(model.detail) {
                    Text(preferences.text(model.detail))
                        .font(.system(size: 12))
                        .foregroundStyle(muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 17)
        }
        .frame(minHeight: 230)
        .background {
            RadialGradient(
                colors: highlighted ? [Color(red: 0.10, green: 0.27, blue: 0.20), Color(white: 0.075)]
                                    : [Color(white: 0.16), Color(white: 0.075)],
                center: UnitPoint(x: 0.5, y: 0.25),
                startRadius: 8,
                endRadius: 210
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.12)))
    }

    private var connectionButton: some View {
        let busy = model.state == .connecting || model.state == .reconnecting
        return Button(action: model.toggleConnection) {
            HStack(spacing: 10) {
                if busy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "power")
                        .font(.system(size: 16, weight: .semibold))
                }
                Text(preferences.text(model.actionLabel))
                    .font(.system(size: 15, weight: .bold))
            }
            .frame(maxWidth: .infinity, minHeight: 51)
            .foregroundStyle(highlighted ? mint : Color(white: 0.08))
            .background(
                highlighted ? Color(red: 0.15, green: 0.28, blue: 0.22) : Color(white: 0.84),
                in: RoundedRectangle(cornerRadius: 11)
            )
        }
        .buttonStyle(VezdePress())
        .disabled(!model.canToggle)
    }

    private var activationButton: some View {
        Button(action: openSubscription) {
            Label(preferences.text("Активировать подписку"), systemImage: "key")
                .font(.system(size: 15, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 51)
                .foregroundStyle(Color(white: 0.08))
                .background(Color(white: 0.84), in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(VezdePress())
        .disabled(!model.voxAvailable)
    }

    private var selectedCountry: String {
        if automatic { return preferences.text("Авто") }
        return countryName(model.voxCountry) ?? preferences.text("Выбрать страну")
    }

    private func countryName(_ code: String?) -> String? {
        guard let code else { return nil }
        return model.voxCountries.first { $0.code == code }?.label(language: preferences.language)
            ?? Locale(identifier: preferences.language.rawValue).localizedString(forRegionCode: code)
    }

    private var countryPicker: some View {
        Button {
            showingCountries = true
            if model.voxCountries.isEmpty { model.loadVoxCountries() }
        } label: {
            HStack(spacing: 12) {
                VStack { routeIcon(model.voxCountry, automatic: automatic) }
                    .frame(width: 36, height: 36)
                    .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(preferences.text("Локация"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(muted)
                    Text(selectedCountry)
                        .font(.system(size: 16, weight: .semibold))
                }
                Spacer(minLength: 8)
                if automatic && highlighted, let active = countryName(model.connectedVoxCountry) {
                    Text(active)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(mint)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(panel, in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(VezdePress(dimWhenDisabled: false))
        .disabled(!model.isIdle)
        .help(preferences.text(model.isIdle ? "Выбрать страну" : "Отключите VPN, чтобы сменить страну."))
        .popover(isPresented: $showingCountries, arrowEdge: .bottom) {
            VezdeCountryPicker(model: model, preferences: preferences) { code in
                model.chooseVoxCountry(code)
                showingCountries = false
            }
        }
    }

    private var protocolPicker: some View {
        HStack(spacing: 10) {
            Label(preferences.text("Протокол"), systemImage: "network")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(muted)
            Spacer()
            Menu {
                ForEach(VoxProtocol.allCases) { choice in
                    Button {
                        model.chooseVoxProtocol(choice)
                    } label: {
                        if model.voxProtocol == choice {
                            Label(choice.label, systemImage: "checkmark")
                        } else {
                            Text(choice.label)
                        }
                    }
                    .disabled(!model.canChooseVoxProtocol(choice))
                }
            } label: {
                Text(model.voxProtocol.label)
                    .font(.system(size: 13, weight: .semibold))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel(preferences.text("Протокол") + " " + model.voxProtocol.label)
            .disabled(!model.isIdle)
            .help(preferences.text(model.isIdle ? "Выбрать протокол" : "Отключите VPN, чтобы сменить протокол."))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(panel, in: RoundedRectangle(cornerRadius: 13))
    }

    private var statistics: some View {
        HStack(alignment: .top, spacing: 17) {
            metric("Устройства", icon: "laptopcomputer.and.iphone",
                   value: model.voxUsage.map { "\($0.devicesUsed) / \($0.deviceLimit)" } ?? "—")
                .help(preferences.text("Использованные устройства и лимит подписки"))
            Rectangle().fill(.white.opacity(0.1)).frame(width: 1, height: 42)
                .accessibilityHidden(true)
            metric("Трафик за месяц", icon: "arrow.up.arrow.down",
                   value: model.voxUsage.map { ByteCountFormatter.string(fromByteCount: $0.monthlyBytes, countStyle: .decimal) } ?? "—")
            if model.voxUsageUnavailable {
                Button { model.refreshVoxUsage() } label: {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 24, height: 28)
                }
                .buttonStyle(VezdePress())
                .accessibilityLabel(preferences.text("Обновить данные подписки"))
                .help(preferences.text("Данные подписки недоступны. Обновить."))
            }
        }
        .padding(13)
        .background(panel, in: RoundedRectangle(cornerRadius: 13))
    }

    private func metric(_ title: String, icon: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(preferences.text(title), systemImage: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(muted)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct VezdeCountryPicker: View {
    @ObservedObject var model: VPNModel
    @ObservedObject var preferences: AppPreferences
    var choose: (String) -> Void

    @State private var filter = ""
    @FocusState private var searchFocused: Bool

    private var countries: [VoxCountry] {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.voxCountriesForProtocol.filter {
            query.isEmpty || $0.label(language: preferences.language).localizedStandardContains(query)
                || $0.name.localizedStandardContains(query) || $0.code.localizedStandardContains(query)
        }.sorted {
            $0.label(language: preferences.language).localizedStandardCompare($1.label(language: preferences.language))
                == .orderedAscending
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(preferences.text("Выбрать страну"))
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                Spacer()
                Button { model.loadVoxCountries() } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 24, height: 24)
                }
                .buttonStyle(VezdePress())
                .accessibilityLabel(preferences.text("Обновить список стран"))
                .disabled(model.voxBusy)
            }
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(preferences.text("Поиск страны"), text: $filter)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
            }
            .padding(9)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            row(VPNModel.automaticCountry, name: preferences.text("Авто"),
                detail: preferences.text("Подбирает рабочую локацию"))
            Divider()
            if countries.isEmpty {
                if model.voxBusy {
                    ProgressView().controlSize(.small)
                        .frame(maxWidth: .infinity, minHeight: 55)
                } else {
                    Text(preferences.text(filter.isEmpty ? "Страны пока недоступны" : "Страны не найдены"))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 9)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(countries) { country in
                            row(country.code, name: country.label(language: preferences.language))
                        }
                    }
                }
                .frame(height: min(CGFloat(countries.count) * 39, 244))
            }
        }
        .padding(14)
        .frame(width: 315)
        .background(Color(white: 0.115))
        .onAppear { searchFocused = true }
    }

    private func row(_ code: String, name: String, detail: String? = nil) -> some View {
        let selected = code == model.voxCountry
        return Button { choose(code) } label: {
            HStack(spacing: 9) {
                VStack { routeIcon(code, automatic: code == VPNModel.automaticCountry) }
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 13, weight: .semibold))
                    if let detail {
                        Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 7)
            .frame(minHeight: detail == nil ? 36 : 42)
            .background(.white.opacity(selected ? 0.12 : 0.035), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(VezdePress())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

@ViewBuilder
private func routeIcon(_ code: String?, automatic: Bool) -> some View {
    if automatic {
        Image(systemName: "location.north.circle")
            .font(.system(size: 21, weight: .medium))
    } else if let code, code.utf8.count == 2, code.utf8.allSatisfy({ (65...90).contains($0) }) {
        Text(String(String.UnicodeScalarView(code.utf8.compactMap { UnicodeScalar(127397 + Int($0)) })))
            .font(.system(size: 20))
    } else {
        Image(systemName: "globe")
            .font(.system(size: 18, weight: .medium))
    }
}

struct VezdePress: ButtonStyle {
    var dimWhenDisabled = true

    func makeBody(configuration: Configuration) -> some View {
        VezdePressBody(configuration: configuration, dimWhenDisabled: dimWhenDisabled)
    }
}

private struct VezdePressBody: View {
    let configuration: ButtonStyle.Configuration
    let dimWhenDisabled: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    var body: some View {
        configuration.label
            .opacity(enabled || !dimWhenDisabled ? 1 : 0.43)
            .brightness(hovered && enabled ? 0.07 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
            .onHover { hovered = $0 }
    }
}

private struct VezdeWordmark: View {
    let connected: Bool

    // The front edge leans forward while the cut ends share the angle of the V.
    private static let slant = CGAffineTransform(a: 1, b: 0, c: -0.20, d: 1, tx: 5, ty: 0)
    private static let initial = polygon([
        (0, 1), (8.1, 1), (13, 17.1), (22.8, 1), (30, 1), (15.7, 25), (9.8, 25),
    ]).applying(slant)

    private static let letterE = polygon([
        (0, 1), (21.5, 1), (18.2, 6.5), (6.4, 6.5),
        (6.4, 10.1), (17.4, 10.1), (14.5, 15.3), (6.4, 15.3),
        (6.4, 19.5), (21.5, 19.5), (18.2, 25), (0, 25),
    ])

    private static let name = Path { path in
        path.addPath(letterE, transform: CGAffineTransform(translationX: 33.5, y: 0))
        path.addPath(polygon([
            (60, 1), (82, 1), (82, 5.2), (68.8, 19.5), (82.5, 19.5),
            (79, 25), (58, 25), (58, 20.4), (70.8, 6.5), (56.8, 6.5),
        ]))
        path.addPath(polygon([(86, 1), (98, 1), (107.5, 6.8), (107.5, 19), (100, 25), (86, 25)]))
        path.addPath(polygon([(92.5, 6.6), (97.2, 6.6), (101, 9.3), (101, 16.7),
                              (97.4, 19.4), (92.5, 19.4)]))
        path.addPath(letterE, transform: CGAffineTransform(translationX: 111, y: 0))
    }.applying(slant)

    private static let suffix = Path { path in
        path.addLines([CGPoint(x: 143, y: 13), CGPoint(x: 147, y: 23.8), CGPoint(x: 152, y: 13)])
        path.addLines([CGPoint(x: 155, y: 25), CGPoint(x: 155, y: 13), CGPoint(x: 160.3, y: 13),
                       CGPoint(x: 163.1, y: 15.5), CGPoint(x: 160.3, y: 19), CGPoint(x: 155, y: 19)])
        path.addLines([CGPoint(x: 167, y: 25), CGPoint(x: 167, y: 13),
                       CGPoint(x: 175.3, y: 25), CGPoint(x: 175.3, y: 13)])
    }.applying(slant)

    var body: some View {
        Canvas { context, _ in
            let ink = VezdeLayout.ink
            let accent = connected ? VezdeLayout.mint : ink
            context.fill(Self.initial, with: .color(accent))
            context.fill(Self.name, with: .color(ink), style: FillStyle(eoFill: true))
            context.stroke(Self.suffix, with: .color(connected ? accent : VezdeLayout.muted),
                           style: StrokeStyle(lineWidth: 2.2, lineCap: .square, lineJoin: .bevel))
        }
        .frame(width: 181, height: 27)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vezde VPN")
    }

    private static func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            path.closeSubpath()
        }
    }
}

private struct VezdeMascotArt: View {
    private enum Pose: CaseIterable {
        case sleeping, peeking, leaping

        // Pixel bounds of each transparent illustration in yurk-sprites.png.
        var spriteBounds: CGRect {
            switch self {
            case .sleeping: CGRect(x: 61, y: 331, width: 423, height: 376)
            case .peeking: CGRect(x: 558, y: 376, width: 362, height: 302)
            case .leaping: CGRect(x: 1012, y: 327, width: 497, height: 361)
            }
        }
    }

    let state: VPNModel.State
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var alternateTunnel = false

    private static let sprites: [Pose: CGImage] = {
        guard let url = Bundle.main.url(forResource: "yurk-sprites", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let sheet = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return [:] }
        var sprites: [Pose: CGImage] = [:]
        for pose in Pose.allCases {
            sprites[pose] = sheet.cropping(to: pose.spriteBounds)
        }
        return sprites
    }()

    private var pose: Pose {
        switch state {
        case .connecting, .reconnecting: .peeking
        case .connected: .leaping
        default: .sleeping
        }
    }

    private var searchesForTunnel: Bool { state == .reconnecting && !reduceMotion }

    var body: some View {
        ZStack {
            if let sprite = Self.sprites[pose] {
                Image(decorative: sprite, scale: 2)
                    .resizable()
                    .scaledToFit()
                    .saturation(pose == .leaping ? 1 : 0)
                    .frame(width: 216, height: 127)
                    .scaleEffect(x: searchesForTunnel && alternateTunnel ? -1 : 1, y: 1)
                    .offset(x: searchesForTunnel ? (alternateTunnel ? 27 : -27) : 0)
                    .id(searchesForTunnel && alternateTunnel)
                    .transition(.opacity)
            }
        }
        .frame(height: 127)
        .task(id: searchesForTunnel) {
            alternateTunnel = false
            guard searchesForTunnel else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 1_250_000_000) }
                catch { return }
                withAnimation(.easeInOut(duration: 0.22)) { alternateTunnel.toggle() }
            }
        }
    }
}
