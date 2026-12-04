import Foundation

public enum ConfigSyncError: Error, LocalizedError {
    case syncDisabled
    case invalidDestination(String)
    case networkError(String)
    case decodeFailed

    public var errorDescription: String? {
        switch self {
        case .syncDisabled: return "云同步未开启"
        case .invalidDestination(let msg): return "同步目标无效: \(msg)"
        case .networkError(let msg): return "WebDAV 网络同步失败: \(msg)"
        case .decodeFailed: return "远端配置文件格式无法解析"
        }
    }
}

/// Open, vendor-free config synchronization (PixPin Pro feature, without proprietary cloud lock-in).
/// Supports local/Git/Dropbox/Syncthing folders, macOS iCloud Drive, and WebDAV (Nutstore/Nextcloud).
public final class ConfigSyncEngine {
    public static let shared = ConfigSyncEngine()

    public init() {}

    public func pushConfig(_ config: KachaConfig, includeSecrets: Bool = false) async throws {
        var payloadConfig = config
        if !includeSecrets {
            payloadConfig.providers = payloadConfig.providers.map { p in
                var copy = p
                copy.apiKey = ""
                return copy
            }
            payloadConfig.sync.webDAVPassword = ""
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(payloadConfig)

        switch config.sync.mode {
        case .disabled:
            throw ConfigSyncError.syncDisabled
        case .localFolder:
            let dest = try resolvedFolderFileURL(path: config.sync.folderPath)
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: dest, options: .atomic)
        case .iCloudDrive:
            let dest = iCloudDriveSyncFileURL()
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: dest, options: .atomic)
        case .webDAV:
            try await uploadWebDAV(data: data, sync: config.sync)
        }
    }

    public func pullConfig(using current: KachaConfig) async throws -> KachaConfig {
        let data: Data
        switch current.sync.mode {
        case .disabled:
            throw ConfigSyncError.syncDisabled
        case .localFolder:
            let src = try resolvedFolderFileURL(path: current.sync.folderPath)
            guard FileManager.default.fileExists(atPath: src.path) else {
                throw ConfigSyncError.invalidDestination("未找到同步文件: \(src.path)")
            }
            data = try Data(contentsOf: src)
        case .iCloudDrive:
            let src = iCloudDriveSyncFileURL()
            guard FileManager.default.fileExists(atPath: src.path) else {
                throw ConfigSyncError.invalidDestination("iCloud Drive 中尚未上传配置")
            }
            data = try Data(contentsOf: src)
        case .webDAV:
            data = try await downloadWebDAV(sync: current.sync)
        }

        guard var imported = try? JSONDecoder().decode(KachaConfig.self, from: data) else {
            throw ConfigSyncError.decodeFailed
        }

        // Preserve local API keys if remote config stripped them for safety
        let localKeyMap = Dictionary(uniqueKeysWithValues: current.providers.map { ($0.name, $0.apiKey) })
        imported.providers = imported.providers.map { p in
            var copy = p
            if copy.apiKey.isEmpty, let existing = localKeyMap[copy.name], !existing.isEmpty {
                copy.apiKey = existing
            }
            return copy
        }
        if imported.sync.webDAVPassword.isEmpty {
            imported.sync.webDAVPassword = current.sync.webDAVPassword
        }
        imported.sync.lastSyncedAt = Date()
        return imported
    }

    private func resolvedFolderFileURL(path: String) throws -> URL {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ConfigSyncError.invalidDestination("请先选择同步目录")
        }
        let expanded = (trimmed as NSString).expandingTildeInPath
        let dir = URL(fileURLWithPath: expanded, isDirectory: true)
        return dir.appendingPathComponent("kacha-config.json")
    }

    public func iCloudDriveSyncFileURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Kacha", isDirectory: true)
            .appendingPathComponent("kacha-config.json")
    }

    private func uploadWebDAV(data: Data, sync: SyncConfig) async throws {
        guard let url = webDAVTargetURL(from: sync.webDAVURL) else {
            throw ConfigSyncError.invalidDestination("WebDAV URL 格式无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.httpBody = data
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyBasicAuth(to: &request, username: sync.webDAVUsername, password: sync.webDAVPassword)

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw ConfigSyncError.networkError("HTTP \(code)")
        }
    }

    private func downloadWebDAV(sync: SyncConfig) async throws -> Data {
        guard let url = webDAVTargetURL(from: sync.webDAVURL) else {
            throw ConfigSyncError.invalidDestination("WebDAV URL 格式无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyBasicAuth(to: &request, username: sync.webDAVUsername, password: sync.webDAVPassword)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw ConfigSyncError.networkError("HTTP \(code)")
        }
        return data
    }

    private func webDAVTargetURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var url = URL(string: trimmed) else { return nil }
        if !url.lastPathComponent.hasSuffix(".json") {
            url = url.appendingPathComponent("kacha-config.json")
        }
        return url
    }

    private func applyBasicAuth(to request: inout URLRequest, username: String, password: String) {
        guard !username.isEmpty else { return }
        let creds = "\(username):\(password)"
        if let data = creds.data(using: .utf8) {
            request.setValue("Basic \(data.base64EncodedString())", forHTTPHeaderField: "Authorization")
        }
    }
}
