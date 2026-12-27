import Foundation
import Security

/// Kleiner gemeinsamer Speicher von App und Widget im Schlüsselbund (add-widget.rb kopiert diese Datei auch ins Widget).
/// Schlüsselbund statt App Group: Eine App Group müsste man bei Apple von Hand anlegen, die automatische Signierung kann das nicht.
/// Die Werte bleiben auf dem Gerät und kommen in kein Backup.
enum SharedStore {
    /// Steht mit Team-Kennung in der Info.plist von App und Widget
    private static let group = Bundle.main.object(forInfoDictionaryKey: "MCSharedGroup") as? String

    private static func query(_ key: String? = nil) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "mc.widget"]
        if let group { q[kSecAttrAccessGroup as String] = group }
        if let key { q[kSecAttrAccount as String] = key }
        return q
    }
    static func get(_ key: String) -> String? {
        var q = query(key), out: CFTypeRef?
        q[kSecReturnData as String] = true
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    @discardableResult static func set(_ key: String, _ value: String) -> Bool {
        let d = Data(value.utf8)
        let s = SecItemUpdate(query(key) as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        guard s == errSecItemNotFound else { return s == errSecSuccess }
        var q = query(key)
        q[kSecValueData as String] = d
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly   // auch auf dem Sperrbildschirm lesbar
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    static func remove(_ key: String) { SecItemDelete(query(key) as CFDictionary) }
    static func all(prefix: String) -> [String: String] {
        var q = query(), out: CFTypeRef?
        q[kSecReturnAttributes as String] = true
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitAll
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let list = out as? [[String: Any]] else { return [:] }
        var r: [String: String] = [:]
        for i in list {
            guard let k = i[kSecAttrAccount as String] as? String, k.hasPrefix(prefix), let d = i[kSecValueData as String] as? Data else { continue }
            r[k] = String(data: d, encoding: .utf8)
        }
        return r
    }
}
