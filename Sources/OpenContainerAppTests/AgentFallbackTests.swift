import XCTest
@testable import OpenContainerApp

/// Заглушка провайдера для тестов страховочного создания файлов.
private final class FallbackMockProvider: LLMProvider {
    let name = "mock"
    let isLocal = true
    private var responses: [String]
    private(set) var calls = 0

    init(responses: [String]) { self.responses = responses }

    func generate(messages: [LLMMessage], onToken: ((String) -> Void)?) async throws -> String {
        calls += 1
        let response = responses.isEmpty ? "" : responses.removeFirst()
        onToken?(response)
        return response
    }
}

final class AgentFallbackTests: XCTestCase {
    func testLooseParserHandlesUnescapedQuotesInContent() throws {
        let text = #"{"tool":"create_file","arguments":{"filename":"loose.txt","content":"console.log("hi");"}}"#
        let call = try XCTUnwrap(AgentLoop.parseToolCall(text))
        XCTAssertEqual(call.tool, .createFile)
        XCTAssertEqual(call.arguments["filename"], "loose.txt")
        XCTAssertEqual(call.arguments["content"], "console.log(\"hi\");")
    }

    func testAgentCreatesFileWhenModelAnswersWithCodeBlock() async throws {
        let provider = FallbackMockProvider(responses: [
            "Вот код:\n```js\nconsole.log('hi');\n```",
            "Готово!"
        ])
        let agent = AgentLoop(llmProvider: provider)
        let url = WorkspaceManager.resolve(relativePath: "main.js")
        defer { try? FileManager.default.removeItem(at: url) }

        let result = try await agent.handleRequest(
            messages: [.user("Напиши функцию на JavaScript")],
            onToken: nil,
            onEvent: nil
        )
        XCTAssertEqual(provider.calls, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .newlines), "console.log('hi');")
        XCTAssertEqual(result.changes.first?.kind, .created)
        XCTAssertEqual(result.events.first?.tool, .createFile)
        XCTAssertTrue(result.text.contains("Готово!"))
    }

    func testAgentCreatesFileWithFilenameFromRequest() async throws {
        let name = "fallback_\(UUID().uuidString).txt"
        let url = WorkspaceManager.resolve(relativePath: name)
        defer { try? FileManager.default.removeItem(at: url) }

        let provider = FallbackMockProvider(responses: ["Привет, мир!", "Файл создан."])
        let agent = AgentLoop(llmProvider: provider)
        let result = try await agent.handleRequest(
            messages: [.user("Создай файл \(name) с приветствием")],
            onToken: nil,
            onEvent: nil
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(try String(contentsOf: url, encoding: .utf8).contains("Привет, мир!"))
        XCTAssertEqual(result.changes.first?.path, name)
    }

    func testAgentDoesNotCreateFileForQuestion() async throws {
        let provider = FallbackMockProvider(responses: ["```swift\nlet x = 1\n```"])
        let agent = AgentLoop(llmProvider: provider)
        let result = try await agent.handleRequest(
            messages: [.user("Как создать файл в Swift?")],
            onToken: nil,
            onEvent: nil
        )
        XCTAssertTrue(result.changes.isEmpty)
        XCTAssertTrue(result.events.isEmpty)
        XCTAssertEqual(provider.calls, 1)
    }
}
