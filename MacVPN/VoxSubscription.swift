import Foundation
import Security

enum VoxActivationMethod: CaseIterable {
    case code, link

    var invalidMessage: String {
        switch self {
        case .code: "Код активации недействителен."
        case .link: "Ссылка подписки недействительна."
        }
    }

    func credential(from input: String) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if self == .code {
            return value.range(of: #"\Aqv_[A-Za-z0-9_-]{43}\z"#, options: .regularExpression) == nil ? nil : value
        }
        let subscriptionHosts = ["webhook.mostgate.pro", "vibetomail.store", "vezdesim.pro"]
        guard let url = URLComponents(string: value),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(), subscriptionHosts.contains(host),
              url.user == nil, url.password == nil, url.port == nil || url.port == 443,
              url.query == nil, url.fragment == nil,
              url.percentEncodedPath.range(of: #"\A/vpn/sub/[A-Za-z0-9_-]{43}\z"#, options: .regularExpression) != nil else {
            return nil
        }
        return "qh_" + url.percentEncodedPath.dropFirst("/vpn/sub/".count)
    }
}

enum VoxProtocol: String, Codable, CaseIterable, Identifiable {
    case vless, wireguard, amneziawg

    var id: Self { self }

    var label: String {
        switch self {
        case .vless: "VLESS + REALITY"
        case .wireguard: "WireGuard"
        case .amneziawg: "AmneziaWG"
        }
    }
}

enum ConnectionProfile: Encodable, Equatable {
    case manual(Profile)
    case voxUDP(VoxUDPProfile)

    struct VoxUDPProfile: Encodable, Equatable {
        let voxProtocol: VoxProtocol
        let config: String
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case let .manual(profile): try value.encode(profile)
        case let .voxUDP(profile): try value.encode(profile)
        }
    }
}

struct VoxCountry: Decodable, Identifiable {
    let code: String
    let name: String
    let protocols: [String]?
    var id: String { code }

    func supports(_ choice: VoxProtocol) -> Bool {
        protocols?.contains(choice.rawValue) ?? (choice == .vless)
    }

    func label(language: AppLanguage) -> String {
        Locale(identifier: language.rawValue).localizedString(forRegionCode: code) ?? name
    }
}

struct VoxUsage: Decodable {
    let devicesUsed: Int
    let deviceLimit: Int
    let monthlyBytes: Int64
    let demo: Bool?
    let trafficLimitGB: Double?
    let trafficUnlimited: Bool?
    let email: String?
    let expiresAt: String?
    let subscriptionStatus: String?

    enum CodingKeys: String, CodingKey {
        case devicesUsed = "devices_used"
        case deviceLimit = "device_limit"
        case monthlyBytes = "monthly_bytes"
        case demo, email
        case trafficLimitGB = "traffic_limit_gb"
        case trafficUnlimited = "traffic_unlimited"
        case expiresAt = "expires_at"
        case subscriptionStatus = "subscription_status"
    }
}

struct VoxRegisteredDevice: Decodable, Identifiable {
    let slot: Int
    let online: Bool
    let lastSeenAt: String?
    let shared: Bool
    let current: Bool
    var id: Int { slot }

    enum CodingKeys: String, CodingKey {
        case slot, online, shared, current
        case lastSeenAt = "last_seen_at"
    }
}

struct VoxDeviceList: Decodable {
    let devices: [VoxRegisteredDevice]
    let canReset: Bool

    enum CodingKeys: String, CodingKey {
        case devices
        case canReset = "can_reset"
    }
}

private final class VoxNoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

final class VoxSubscription {
    struct TemporaryError: LocalizedError {
        let retryAfter: UInt64
        var errorDescription: String? { "Сервер подписки недоступен. Повторите попытку." }
    }

    private struct Locations: Decodable {
        let countries: [VoxCountry]
        let protocol_countries: [VoxCountry]?
    }

    private struct Configuration: Decodable {
        let protocolName: VoxProtocol?
        let link: String?
        let config: String?

        enum CodingKeys: String, CodingKey {
            case protocolName = "protocol"
            case link, config
        }
    }
    private struct Rejection: Decodable { let error: String }
    private struct Device: Encodable {
        let country: String
        let device_id: UUID
        let protocolName: VoxProtocol

        enum CodingKeys: String, CodingKey {
            case country, device_id
            case protocolName = "protocol"
        }
    }

    private let origin: URL
    private let session: URLSession

    init?(url: String) {
        guard let components = URLComponents(string: url),
              let host = components.host, !host.isEmpty,
              components.scheme == "https" || (components.scheme == "http" && host == "127.0.0.1"),
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              let origin = components.url else { return nil }
        self.origin = origin
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 45
        session = URLSession(configuration: config, delegate: VoxNoRedirects(), delegateQueue: nil)
    }

    func countries(token: String) async throws -> [VoxCountry] {
        let locations: Locations = try await request("locations", token: token)
        let countries = AppBuild.isVezde ? locations.protocol_countries ?? locations.countries : locations.countries
        guard !countries.isEmpty else {
            throw AppError(message: "В подписке пока нет доступных стран.")
        }
        return countries
    }

    func usage(token: String) async throws -> VoxUsage {
        try await request("subscription", token: token)
    }

    func devices(token: String, deviceID: UUID?) async throws -> VoxDeviceList {
        let query = deviceID.map { [URLQueryItem(name: "device_id", value: $0.uuidString)] } ?? []
        return try await request("devices", token: token, query: query)
    }

    func resetDevice(token: String, slot: Int) async throws {
        struct Result: Decodable { let reset: Bool }
        let body = try JSONEncoder().encode(["slot": slot])
        let response: Result = try await request("devices/reset", token: token, body: body)
        guard response.reset else { throw AppError(message: "Не удалось сбросить устройство.") }
    }

    func config(token: String, country: String, deviceID: UUID, choice: VoxProtocol) async throws -> String {
        let body = try JSONEncoder().encode(Device(country: country, device_id: deviceID, protocolName: choice))
        let response: Configuration = try await request("config", token: token, body: body)
        let config = choice == .vless ? response.link : response.config
        guard (response.protocolName ?? .vless) == choice,
              let config, config.utf8.count <= 16_384 else {
            throw AppError(message: "Сервер выдал некорректный профиль VPN.")
        }
        if choice == .vless {
            guard config.hasPrefix("vless://"), config.rangeOfCharacter(from: .newlines) == nil else {
                throw AppError(message: "Сервер выдал некорректный профиль VPN.")
            }
        }
        return config
    }

    private func request<T: Decodable>(_ path: String, token: String, body: Data? = nil,
                                       query: [URLQueryItem] = []) async throws -> T {
        let endpoint = path.split(separator: "/").reduce(origin.appendingPathComponent("v1")) {
            $0.appendingPathComponent(String($1))
        }
        var target = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        if !query.isEmpty { target?.queryItems = query }
        guard let url = target?.url else { throw AppError(message: "Сервер подписки недоступен. Повторите попытку.") }
        var request = URLRequest(url: url)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await session.data(for: request) }
        catch {
            try Task.checkCancellation()
            if let error = error as? URLError,
               [.timedOut, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost,
                .dnsLookupFailed, .notConnectedToInternet, .resourceUnavailable].contains(error.code) {
                throw TemporaryError(retryAfter: 0)
            }
            throw AppError(message: "Сервер подписки недоступен. Повторите попытку.")
        }
        guard let http = response as? HTTPURLResponse, data.count <= 1_048_576 else {
            throw AppError(message: "Сервер подписки вернул некорректный ответ.")
        }
        if http.statusCode == 401 {
            let method: VoxActivationMethod = token.hasPrefix("qh_") ? .link : .code
            throw AppError(message: method.invalidMessage)
        }
        if http.statusCode != 200 {
            let code = (try? JSONDecoder().decode(Rejection.self, from: data))?.error
            let message: String
            switch code {
            case "device_limit": message = "Достигнут лимит устройств подписки."
            case "account_inactive": message = "Доступ по подписке приостановлен."
            case "subscription_expired": message = "Срок подписки истёк."
            case "device_not_found": message = "Этот слот уже свободен."
            case "reset_requires_code": message = "Для сброса устройств войдите по коду активации."
            case "invalid_profile": message = "Сервер выдал некорректный профиль VPN."
            case "country_unavailable": message = "Эта страна сейчас недоступна для выбранного протокола."
            case "demo_required": message = "Сервер подписки недоступен. Повторите попытку."
            default:
                if [408, 429, 500, 502, 503, 504].contains(http.statusCode) {
                    let retryAfter = http.value(forHTTPHeaderField: "Retry-After") ?? "0"
                    if let seconds = UInt64(retryAfter), seconds <= 10 {
                        throw TemporaryError(retryAfter: seconds)
                    }
                }
                message = "Сервер подписки недоступен. Повторите попытку."
            }
            throw AppError(message: message)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw AppError(message: "Сервер подписки вернул некорректный ответ.") }
    }

    private var keychainQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "local.vlessvpn.mac") + ".vox",
         kSecAttrAccount as String: origin.absoluteString]
    }

    func token() -> String? {
        var query = keychainQuery
        query[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func save(token: String) throws {
        let fields = [kSecValueData as String: Data(token.utf8)]
        var status = SecItemUpdate(keychainQuery as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            let query = keychainQuery.merging(fields, uniquingKeysWith: { _, new in new })
            status = SecItemAdd(query as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw AppError(message: "Не удалось сохранить код активации в Связке ключей.")
        }
    }

    func clear() throws {
        let status = SecItemDelete(keychainQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AppError(message: "Не удалось удалить код активации из Связки ключей.")
        }
    }
}
