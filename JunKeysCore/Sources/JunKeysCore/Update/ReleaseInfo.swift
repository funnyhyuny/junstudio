import Foundation

/// One published build from the public releases repo (spec 5.7.2).
/// CI tags each push to main as `v<version>-b<build>` and attaches `JunStudio.zip`.
public struct ReleaseInfo: Equatable, Sendable {
    public let version: String
    public let build: Int
    public let notes: String
    public let zipURL: URL
    /// Lower-case hex SHA-256 from the asset's `digest` field. Required: the download is checked against it.
    public let sha256: String

    public static let assetName = "JunStudio.zip"
    /// Only zips served from this repo's release downloads are accepted.
    public static let downloadPrefix = "/funnyhyuny/junkeys-releases/releases/download/"

    public enum ParseError: Error, Equatable { case badJSON, badTag(String), noZip, untrustedURL, noDigest }

    /// Parses the GitHub `GET /repos/{owner}/{repo}/releases/latest` response.
    public static func parse(_ data: Data) throws -> ReleaseInfo {
        guard let json = try? JSONDecoder().decode(GitHubRelease.self, from: data) else { throw ParseError.badJSON }
        guard let (version, build) = parseTag(json.tag_name) else { throw ParseError.badTag(json.tag_name) }
        guard let asset = json.assets.first(where: { $0.name == assetName }),
              let url = URL(string: asset.browser_download_url) else { throw ParseError.noZip }
        guard url.scheme == "https", url.host == "github.com", url.path.hasPrefix(downloadPrefix) else { throw ParseError.untrustedURL }
        guard let digest = asset.digest.flatMap({ $0.hasPrefix("sha256:") ? String($0.dropFirst(7)).lowercased() : nil }) else { throw ParseError.noDigest }
        return ReleaseInfo(version: version, build: build, notes: json.body ?? "", zipURL: url, sha256: digest)
    }

    /// `v0.1.0-b12` → ("0.1.0", 12).
    public static func parseTag(_ tag: String) -> (String, Int)? {
        guard tag.hasPrefix("v"), let dash = tag.range(of: "-b", options: .backwards),
              let build = Int(tag[dash.upperBound...]), build > 0 else { return nil }
        let version = String(tag[tag.index(after: tag.startIndex)..<dash.lowerBound])
        return version.isEmpty ? nil : (version, build)
    }

    /// Build numbers only go up (CI run number), so a higher build is always newer.
    public func isNewer(thanBuild local: Int) -> Bool { build > local }
}

private struct GitHubRelease: Decodable {
    let tag_name: String
    let body: String?
    let assets: [Asset]
    struct Asset: Decodable {
        let name: String
        let browser_download_url: String
        let digest: String?
    }
}
