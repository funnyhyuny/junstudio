import Foundation
import Testing
@testable import JunStudioCore

private func release(tag: String, assets: String) -> Data {
    Data("""
    {"tag_name":"\(tag)","name":"x","body":"- fix drone","draft":false,"prerelease":false,"assets":[\(assets)]}
    """.utf8)
}

private let zipAsset = """
{"name":"JunStudio.zip","browser_download_url":"https://github.com/funnyhyuny/junstudio/releases/download/v0.1.0-b7/JunStudio.zip","digest":"sha256:ABCDEF"}
"""

@Test func parsesLatestRelease() throws {
    let info = try ReleaseInfo.parse(release(tag: "v0.1.0-b7", assets: zipAsset))
    #expect(info.version == "0.1.0")
    #expect(info.build == 7)
    #expect(info.notes == "- fix drone")
    #expect(info.zipURL.lastPathComponent == "JunStudio.zip")
    #expect(info.sha256 == "abcdef")
}

@Test func rejectsMissingDigest() {
    let asset = #"{"name":"JunStudio.zip","browser_download_url":"https://github.com/funnyhyuny/junstudio/releases/download/v1/JunStudio.zip"}"#
    #expect(throws: ReleaseInfo.ParseError.noDigest) { try ReleaseInfo.parse(release(tag: "v1.2.3-b40", assets: asset)) }
}

@Test func rejectsDownloadOutsideReleasesRepo() {
    for url in ["https://evil.example/funnyhyuny/junstudio/releases/download/v1/JunStudio.zip",
                "http://github.com/funnyhyuny/junstudio/releases/download/v1/JunStudio.zip",
                "https://github.com/other/repo/releases/download/v1/JunStudio.zip",
                "https://github.com/funnyhyuny/junstudio-releases/releases/download/v1/JunStudio.zip"] {
        let asset = #"{"name":"JunStudio.zip","browser_download_url":"\#(url)","digest":"sha256:ab"}"#
        #expect(throws: ReleaseInfo.ParseError.untrustedURL) { try ReleaseInfo.parse(release(tag: "v1.2.3-b40", assets: asset)) }
    }
}

@Test func rejectsReleaseWithoutZip() {
    let other = #"{"name":"notes.txt","browser_download_url":"https://x/notes.txt"}"#
    #expect(throws: ReleaseInfo.ParseError.noZip) { try ReleaseInfo.parse(release(tag: "v0.1.0-b7", assets: other)) }
}

@Test func rejectsUnknownTag() {
    #expect(throws: ReleaseInfo.ParseError.badTag("latest")) { try ReleaseInfo.parse(release(tag: "latest", assets: zipAsset)) }
    #expect(throws: ReleaseInfo.ParseError.badJSON) { try ReleaseInfo.parse(Data("{}".utf8)) }
}

@Test func tagParsing() {
    #expect(ReleaseInfo.parseTag("v0.2.0-b15")! == ("0.2.0", 15))
    #expect(ReleaseInfo.parseTag("v0.2.0-beta-b3")! == ("0.2.0-beta", 3))
    #expect(ReleaseInfo.parseTag("0.2.0-b15") == nil)
    #expect(ReleaseInfo.parseTag("v0.2.0-b0") == nil)
    #expect(ReleaseInfo.parseTag("v-b3") == nil)
}

@Test func newerOnlyWhenBuildIsHigher() throws {
    let info = try ReleaseInfo.parse(release(tag: "v0.1.0-b7", assets: zipAsset))
    #expect(info.isNewer(thanBuild: 6))
    #expect(!info.isNewer(thanBuild: 7))
    #expect(!info.isNewer(thanBuild: 8))
}
