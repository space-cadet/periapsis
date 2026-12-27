import Foundation
import Security

func access() -> String {
    guard CommandLine.arguments.count == 3 else { return "ERROR" }
    let operation = CommandLine.arguments[1]
    let slot = CommandLine.arguments[2]
    let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "org.periapsis.asterion.ai",
        kSecAttrAccount as String: slot
    ]
    switch operation {
    case "read":
        var lookup = query
        lookup[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &item)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let bytes = item as? Data else { return "ERROR" }
        return String(data: bytes, encoding: .utf8) ?? "ERROR"
    case "save":
        guard let value = readLine(), !value.isEmpty else { return "ERROR" }
        let fields = [kSecValueData as String: Data(value.utf8)]
        var status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(fields) { _, new in new } as CFDictionary, nil)
        }
        return status == errSecSuccess ? "OK" : "ERROR"
    case "remove":
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound ? "OK" : "ERROR"
    default:
        return "ERROR"
    }
}
print(access())
