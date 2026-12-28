import Foundation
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

        let remote = OpenAICompatibleProvider(
            name: "remote",
            apiEndpoint: URL(string: "https://api.example.com")!,
            apiKey: nil
        )
        XCTAssertFalse(remote.isLocal)
    }

    func testAgentToolCodable() throws {
        let call = ToolCall(tool: .listFiles, arguments: [:])
        let data = try JSONEncoder().encode(call)
        let decoded = try JSONDecoder().decode(ToolCall.self, from: data)
        XCTAssertEqual(decoded.tool, .listFiles)
    }

    func testSandboxEngineReturnsResult() {
        let sandbox = SandboxEngine()
        let result = sandbox.run(code: "1 + 2")
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertFalse(result.stdout.isEmpty)
    }
}
