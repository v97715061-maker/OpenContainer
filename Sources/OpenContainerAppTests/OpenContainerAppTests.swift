import XCTest
@testable import OpenContainerApp

final class OpenContainerAppTests: XCTestCase {
    func testWorkspaceManagerListFiles() throws {
        let urls = try WorkspaceManager.listFiles()
        XCTAssertNotNil(urls)
    }

    func testLLMProviderLocalFlag() {
        let local = LocalLlamaProvider(name: "test", modelURL: URL(fileURLWithPath: "/tmp/test.gguf"))
        XCTAssertTrue(local.isLocal)

        let remote = OpenAICompatibleProvider(name: "remote", apiEndpoint: URL(string: "https://api.example.com")!, apiKey: nil)
        XCTAssertFalse(remote.isLocal)
    }
}
