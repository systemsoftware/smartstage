import Foundation
import Security

nonisolated struct RemoteCredentials: Codable, Sendable {
    let username: String
    let token: String

    var isValid: Bool {
        !username.isEmpty && !username.contains(":") && !token.isEmpty && !token.contains(where: \.isWhitespace)
    }
}

nonisolated enum RemoteCredentialStore {

    private static let legacyService = "com.systemsoftware.SmartStage.git-token"

    enum Selection: Hashable {
        case anonymous
        case previous
        case saved(String)
        case new
    }

    private static func service(for address: String) -> String {
        let url = URLComponents(string: address)
        let host = url?.host?.lowercased() ?? ""
        return "com.systemsoftware.SmartStage.accounts.\(host):\(url?.port ?? 443)"
    }

    private static func selectionKey(repository: URL, remote: String, address: String) -> String {
        "remoteAccount.\(repository.standardizedFileURL.path)\n\(remote)\n\(address)"
    }

    static func selection(repository: URL, remote: String, address: String) -> Selection {
        let key = selectionKey(repository: repository, remote: remote, address: address)
        if let name = UserDefaults.standard.string(forKey: key) {
            return name.isEmpty ? .anonymous : .saved(name)
        }
        return hasPrevious(for: address) ? .previous : .anonymous
    }

    static func select(_ selection: Selection, repository: URL, remote: String, address: String) {
        let key = selectionKey(repository: repository, remote: remote, address: address)
        switch selection {
        case .anonymous: UserDefaults.standard.set("", forKey: key)
        case .saved(let name): UserDefaults.standard.set(name, forKey: key)
        case .previous: UserDefaults.standard.removeObject(forKey: key)
        case .new: break
        }
    }

    static func names(for address: String) throws -> [String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service(for: address),
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        let items = result as? [[String: Any]] ?? []
        return items.compactMap { $0[kSecAttrAccount as String] as? String }.sorted()
    }

    static func hasPrevious(for address: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecAttrAccount as String: address
        ]
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    static func account(for address: String) -> String? {
        guard var url = URLComponents(string: address),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty else { return nil }

        url.user = nil
        url.password = nil
        return url.string
    }

    static func defaultUsername(for address: String) -> String {
        let url = URLComponents(string: address)
        if url?.host?.lowercased() == "github.com" { return "x-access-token" }
        return url?.user ?? ""
    }

    static func save(_ credentials: RemoteCredentials, name: String, address: String, replacing: Bool = false) throws {
        let data = try JSONEncoder().encode(credentials)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service(for: address),
            kSecAttrAccount as String: name
        ]

        let status: OSStatus
        if replacing {
            status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        } else {
            var attributes = query
            attributes[kSecValueData as String] = data
            status = SecItemAdd(attributes as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    static func load(_ selection: Selection, address: String) throws -> RemoteCredentials? {
        let service: String
        let account: String
        switch selection {
        case .anonymous, .new: return nil
        case .previous:
            service = legacyService
            account = address
        case .saved(let name):
            service = self.service(for: address)
            account = name
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            throw NSError(domain: "SmartStage", code: Int(status), userInfo: [
                NSLocalizedDescriptionKey: "Account missing from Keychain. Choose an account in Remotes."
            ])
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        if let credentials = try? JSONDecoder().decode(RemoteCredentials.self, from: data) {
            guard credentials.isValid else { throw CocoaError(.fileReadCorruptFile) }
            return credentials
        }
        guard selection == .previous, URLComponents(string: address)?.host?.lowercased() == "github.com" else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return RemoteCredentials(username: "x-access-token", token: String(decoding: data, as: UTF8.self))
    }
}
