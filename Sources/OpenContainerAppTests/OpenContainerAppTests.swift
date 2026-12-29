import XCTest
@testable import OpenContainerApp

final class OpenContainerAppTests: XCTestCase {
    func testWorkspaceManagerListFiles() throws {
        let urls = try WorkspaceManager.listFiles()
        XCTAssertNotNil(urls)
    }

    func testWorkspaceResolvePreventsEscapingRoot() {
        let url = WorkspaceManager.resolve(relativePath: "../../etc/passwd")
        let rootPath = WorkspaceManager.currentRoot.standardizedFileURL.path
        XCTAssertTrue(url.standardizedFileURL.path.hasPrefix(rootPath))
        XCTAssertTrue(url.lastPathComponent == "passwd")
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

    func testSandboxCompileAndRunSuccess() {
        let sandbox = SandboxEngine()
        let result = sandbox.compileAndRun(code: "log('hello')")
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.stdout.contains("hello"))
    }

    func testSandboxCompileAndRunError() {
        let sandbox = SandboxEngine()
        let result = sandbox.compileAndRun(code: "undefinedVariable === ???")
        XCTAssertNotEqual(result.exitCode, 0)
        XCTAssertFalse(result.stderr.isEmpty)
    }

    func testAgentLoopAnalyzeFile() throws {
        let filename = "test_analyze_\(UUID().uuidString).txt"
        try WorkspaceManager.writeFile(named: filename, content: "строка 1\nстрока 2 с TODO маркером\n")
        let url = WorkspaceManager.resolve(relativePath: filename)
        let content = try WorkspaceManager.readFile(at: url)
        XCTAssertTrue(content.contains("TODO"))
        try WorkspaceManager.deleteFile(at: url)
    }
}
