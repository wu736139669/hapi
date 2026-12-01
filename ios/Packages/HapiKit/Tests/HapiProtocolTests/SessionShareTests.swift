import Foundation
import HapiProtocol
import Testing

@Suite("Session shares")
struct SessionShareTests {
    @Test func shareLinkUsesTheHubOriginAndWebRoute() throws {
        let base = try #require(URL(string: "https://hub.example.com:8443/some/path"))
        let url = try #require(SessionShareLink.url(baseURL: base, shareToken: "tok-123"))
        #expect(url.absoluteString == "https://hub.example.com:8443/shared-session/tok-123")
    }

    @Test func shareLinkRequiresAnAbsoluteHubURL() {
        let fileURL = URL(fileURLWithPath: "/tmp/hub")
        #expect(SessionShareLink.url(baseURL: fileURL, shareToken: "tok") == nil)
    }

    @Test func createAndEnvelopeDecode() throws {
        let create = try JSONDecoder().decode(
            SessionShareCreateResponse.self,
            from: Data("""
                {"share":{"id":"sh-1","sessionId":"s-1","shareToken":"tok","createdAt":1,"updatedAt":2},\
                "accessCode":"123456"}
                """.utf8)
        )
        #expect(create.share.id == "sh-1")
        #expect(create.share.shareToken == "tok")
        #expect(create.accessCode == "123456")

        let empty = try JSONDecoder().decode(
            SessionShareEnvelope.self,
            from: Data(#"{"share":null}"#.utf8)
        )
        #expect(empty.share == nil)
    }
}
