import XCTest
@testable import OpenContainerApp

/// Провайдер-заглушка для проверки AgentLoop без реальной модели.
private final class MockProvider: LLMProvider {
    let name = "mock"
    let isLocal = true
    private var responses: [String]
    private(set) var calls: [[LLMMessage]] = []

    init(responses: [String]) { self.responses = responses }

    func generate(messages: [LLMMessage], onToken: ((String) -> Void)?) async throws -> String {
        calls.append(messages)
        let response = responses.isEmpty ? "" : responses.removeFirst()
        onToken?(response)
        return response
    }
}

final class NewFeaturesTests: XCTestCase {
    // MARK: - Linux shell

    func testShellBasics() throws {
        let shell = LinuxShell()
        XCTAssertTrue(shell.run("pwd").text.contains("/"))
        XCTAssertEqual(shell.run("whoami").text, "user")
        XCTAssertTrue(shell.run("uname -a").text.contains("Linux"))

        let name = "shell_test_\(UUID().uuidString)"
        let mkdir = shell.run("mkdir \(name)")
        XCTAssertEqual(mkdir.exitCode, 0)
        let cd = shell.run("cd \(name)")
        XCTAssertEqual(cd.exitCode, 0)
        XCTAssertTrue(shell.cwd.hasSuffix("/\(name)"))

        let write = shell.run("echo 'hello linux' > note.txt")
        XCTAssertEqual(write.exitCode, 0)
        XCTAssertTrue(shell.run("ls").text.contains("note.txt"))
        XCTAssertTrue(shell.run("cat note.txt").text.contains("hello linux"))
        XCTAssertEqual(shell.run("echo 'second' >> note.txt").exitCode, 0)
        XCTAssertTrue(shell.run("cat note.txt").text.contains("second"))
        XCTAssertTrue(shell.run("grep second note.txt").text.contains("second"))
        XCTAssertEqual(shell.run("wc -l note.txt").text.trimmingCharacters(in: .whitespaces), "2")
        XCTAssertEqual(shell.run("rm note.txt").exitCode, 0)
        XCTAssertEqual(shell.run("cd /").exitCode, 0)
        XCTAssertEqual(shell.run("rm -r \(name)").exitCode, 0)
    }

    func testShellPipelineAndNode() {
        let shell = LinuxShell()
        let js = shell.run("js \"console.log(6 * 7)\"")
        XCTAssertEqual(js.exitCode, 0)
        XCTAssertTrue(js.text.contains("42"))

        let piped = shell.run("echo 'alpha beta' | wc")
        XCTAssertEqual(piped.exitCode, 0)
        XCTAssertTrue(piped.text.contains("2"))
    }

    func testShellErrors() {
        let shell = LinuxShell()
        let missing = shell.run("cat no_such_file_xyz")
        XCTAssertNotEqual(missing.exitCode, 0)
        XCTAssertTrue(missing.text.contains("No such file"))
        let unknown = shell.run("definitely-not-a-command")
        XCTAssertNotEqual(unknown.exitCode, 0)
        XCTAssertTrue(unknown.text.contains("command not found"))
    }

    // MARK: - Каталог и профиль устройства

    func testCatalogIsValid() {
        XCTAssertGreaterThanOrEqual(ModelCatalog.all.count, 10)
        let ids = Set(ModelCatalog.all.map(\.id))
        let files = Set(ModelCatalog.all.map(\.fileName))
        XCTAssertEqual(ids.count, ModelCatalog.all.count)
        XCTAssertEqual(files.count, ModelCatalog.all.count)
        for model in ModelCatalog.all {
            XCTAssertTrue(model.fileName.hasSuffix(".gguf"))
            XCTAssertEqual(model.downloadURL.scheme, "https")
            XCTAssertTrue(model.downloadURL.absoluteString.contains(model.repo))
            XCTAssertGreaterThan(model.sizeBytes, 0)
        }
    }

    func testDeviceProfileRecommendationRespectsBudget() {
        let profile = DeviceProfile(
            totalRAM: 6 * 1024 * 1024 * 1024,
            currentFootprint: 200 * 1024 * 1024,
            availableBeforeJetsam: 2 * 1024 * 1024 * 1024,
            estimatedJetsamLimit: 2_200 * 1024 * 1024,
            deviceIdentifier: "iPhone15,2",
            deviceName: "iPhone 14 Pro",
            cpuCount: 6
        )
        guard let recommended = profile.recommendedModel else {
            return XCTFail("Должна быть рекомендованная модель")
        }
        XCTAssertLessThanOrEqual(DeviceProfile.requiredMemory(for: recommended), profile.memoryBudget)
        XCTAssertEqual(profile.verdict(for: recommended), .recommended)

        // Самая большая 7B-модель не должна помещаться в бюджет 1.6 ГБ.
        let big = ModelCatalog.all.max { $0.sizeBytes < $1.sizeBytes }!
        XCTAssertEqual(profile.verdict(for: big), .tooBig)
    }

    func testHeuristicJetsamLimitScalesWithRAM() {
        let small = DeviceProfile.heuristicJetsamLimit(totalRAM: 3 * 1024 * 1024 * 1024)
        let large = DeviceProfile.heuristicJetsamLimit(totalRAM: 8 * 1024 * 1024 * 1024)
        XCTAssertLessThan(small, large)
        XCTAssertGreaterThan(small, 0)
    }

    func testGGUFMagicValidation() throws {
        let dir = FileManager.default.temporaryDirectory
        let valid = dir.appendingPathComponent("valid_\(UUID().uuidString).gguf")
        let invalid = dir.appendingPathComponent("invalid_\(UUID().uuidString).gguf")
        try Data("GGUF".utf8).write(to: valid)
        try Data("<html>error</html>".utf8).write(to: invalid)
        defer {
            try? FileManager.default.removeItem(at: valid)
            try? FileManager.default.removeItem(at: invalid)
        }
        XCTAssertTrue(HubManager.hasGGUFMagic(valid))
        XCTAssertFalse(HubManager.hasGGUFMagic(invalid))
    }

    // MARK: - AgentLoop

    func testParseToolCallFromMarkdownFence() {
        let text = "```json\n{\"tool\":\"read_file\",\"arguments\":{\"filename\":\"a.txt\"}}\n```"
        let call = AgentLoop.parseToolCall(text)
        XCTAssertEqual(call?.tool, .readFile)
        XCTAssertEqual(call?.arguments["filename"], "a.txt")
        XCTAssertNil(AgentLoop.parseToolCall("Обычный текстовый ответ без JSON"))
    }

    func testAgentLoopExecutesToolFromMockProvider() async throws {
        let filename = "agent_test_\(UUID().uuidString).txt"
        let url = WorkspaceManager.resolve(relativePath: filename)
        defer { try? FileManager.default.removeItem(at: url) }

        let toolJSON = "{\"tool\":\"create_file\",\"arguments\":{\"filename\":\"\(filename)\",\"content\":\"привет от агента\"}}"
        let provider = MockProvider(responses: [toolJSON])
        let agent = AgentLoop(llmProvider: provider)
        let result = try await agent.handleRequest(messages: [.user("создай файл")])
        XCTAssertTrue(result.contains("создан"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "привет от агента")
        XCTAssertEqual(provider.calls.first?.first?.role, "system")
    }

    func testParseTruncatedToolCallFromScreenshot() {
        // Как в реальном ответе маленькой модели: JSON обрезан посреди строки.
        let text = "{\"tool\":\"create_file\",\"arguments\":{\"filename\":\"hello.txt\",\"content\":\"Привет"
        let call = AgentLoop.parseToolCall(text)
        XCTAssertEqual(call?.tool, .createFile)
        XCTAssertEqual(call?.arguments["filename"], "hello.txt")
        XCTAssertEqual(call?.arguments["content"], "Привет")
    }

    func testParseToolCallWithRawNewlinesAndMultipleCalls() {
        let text = """
        {"tool":"create_file","arguments":{"filename":"a.txt","content":"line1
        line2"}}
        {"tool":"run_terminal","arguments":{"command":"ls"}}
        """
        let calls = AgentLoop.parseToolCalls(text)
        XCTAssertEqual(calls.count, 2)
        XCTAssertEqual(calls.first?.tool, .createFile)
        XCTAssertEqual(calls.first?.arguments["content"], "line1\nline2")
        XCTAssertEqual(calls.last?.tool, .runTerminal)
        XCTAssertEqual(calls.last?.arguments["command"], "ls")
    }

    func testAgentLoopMultiStepSummaryAndStats() async throws {
        let filename = "agent_multi_\(UUID().uuidString).txt"
        let url = WorkspaceManager.resolve(relativePath: filename)
        defer { try? FileManager.default.removeItem(at: url) }

        let toolJSON = "{\"tool\":\"create_file\",\"arguments\":{\"filename\":\"\(filename)\",\"content\":\"данные\"}}"
        let provider = MockProvider(responses: [toolJSON, "Готово!"])
        let agent = AgentLoop(llmProvider: provider)
        let result = try await agent.handleRequest(
            messages: [.user("создай файл")],
            onToken: nil,
            onEvent: nil
        )
        XCTAssertTrue(result.text.contains("Готово!"))
        XCTAssertTrue(result.text.contains(filename))
        XCTAssertTrue(result.text.contains("создан"))
        XCTAssertEqual(result.changes.first?.kind, .created)
        XCTAssertEqual(result.events.count, 1)
        XCTAssertGreaterThan(result.stats.completionTokens, 0)
    }

    func testAgentTerminalToolProducesTerminalEvent() async throws {
        let toolJSON = "{\"tool\":\"run_terminal\",\"arguments\":{\"command\":\"echo hi\"}}"
        let provider = MockProvider(responses: [toolJSON, "ok"])
        let agent = AgentLoop(llmProvider: provider)
        let result = try await agent.handleRequest(
            messages: [.user("проверь терминал")],
            onToken: nil,
            onEvent: nil
        )
        let event = try XCTUnwrap(result.events.first)
        XCTAssertEqual(event.tool, .runTerminal)
        XCTAssertTrue(event.isTerminal)
        XCTAssertEqual(event.status, .success)
        XCTAssertTrue(result.text.contains("Проверено через среду"))
    }

    func testParseToolCallRepairsTrailingCommaAndInvalidEscape() {
        let text = #"{"tool":"create_file","arguments":{"filename":"re.txt","content":"\d+",},}"#
        let call = AgentLoop.parseToolCall(text)
        XCTAssertEqual(call?.tool, .createFile)
        XCTAssertEqual(call?.arguments["filename"], "re.txt")
        XCTAssertEqual(call?.arguments["content"], #"\d+"#)
    }

    func testAgentRetriesMalformedToolCallInsteadOfReturningIt() async throws {
        let filename = "agent_retry_\(UUID().uuidString).txt"
        let url = WorkspaceManager.resolve(relativePath: filename)
        defer { try? FileManager.default.removeItem(at: url) }

        let broken = "{\"tool\":\"create_file\",\"arguments\": BROKEN}"
        let toolJSON = "{\"tool\":\"create_file\",\"arguments\":{\"filename\":\"\(filename)\",\"content\":\"ok\"}}"
        let provider = MockProvider(responses: [broken, toolJSON, "Готово!"])
        let agent = AgentLoop(llmProvider: provider)
        let result = try await agent.handleRequest(messages: [.user("создай файл")], onToken: nil, onEvent: nil)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(result.text.contains("Готово!"))
        XCTAssertEqual(provider.calls.count, 3)
    }

    func testMarkdownSegmentsParseCodeBlocks() {
        let segments = MessageSegment.parse("Привет:\n```js\nconsole.log(1)\n```\nГотово")
        XCTAssertEqual(segments.count, 3)
        if case .code(let language, let code) = segments[1] {
            XCTAssertEqual(language, "js")
            XCTAssertTrue(code.contains("console.log(1)"))
        } else {
            XCTFail("Ожидался блок кода")
        }
    }
}
