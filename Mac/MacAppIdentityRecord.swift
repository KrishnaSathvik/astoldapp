import Foundation

/// The only local record of a verified Mac `AppTransaction`: bundle id, store environment, and
/// Apple's numeric app id. The signed transaction itself stays in memory and is sent only to the
/// relay. This file never contains the JWS, the account transaction id, or device verification.
enum MacAppIdentityRecord {
    static let fileName = "mac-app-identity.txt"

    /// Three lines, or nil when a field is not a public identity value.
    static func text(bundleID: String, environment: String, appID: UInt64?) -> String? {
        guard bundleID.range(of: #"^[A-Za-z0-9.-]+$"#, options: .regularExpression) != nil else { return nil }
        guard environment.range(of: #"^[A-Za-z]+$"#, options: .regularExpression) != nil else { return nil }
        let id: String
        if let appID {
            guard appID > 0 else { return nil }
            id = String(appID)
        } else {
            id = ""
        }
        return "bundleID=\(bundleID)\nenvironment=\(environment)\nappID=\(id)\n"
    }

    /// Writes the redacted identity into Application Support. A failure here must not block registration.
    static func store(bundleID: String, environment: String, appID: UInt64?, directory: URL? = nil) {
        guard let text = text(bundleID: bundleID, environment: environment, appID: appID) else { return }
        let folder = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        guard let folder else { return }
        let url = folder.appendingPathComponent("AsTold", isDirectory: true).appendingPathComponent(fileName)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url, options: .atomic)
        } catch {
            return
        }
    }
}
