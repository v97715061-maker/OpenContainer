import XCTest
@testable import OpenContainerApp

final class AgentV2Tests: XCTestCase {
    func testCodeLanguageDetection() {
        XCTAssertEqual(CodeLanguage.detect(filename: "script.py"), .python)
        XCTAssertEqual(CodeLanguage.detect(filename: "app.js"), .javascript)
        XCTAssertEqual(CodeLanguage.detect(filename: "run.sh"), .shell)
        XCTAssertEqual(CodeLanguage.detect(filename: "index.html"), .html)
        XCTAssertNil(CodeLanguage.detect(filename: "notes.txt"))
    }

    func testPythonRunsLoopAndPrint() {
        let code = """
        x = 2
        for i in range(3):
            print(i, x * i)
        """
        let result = CodeExecutor.run(code: code, language: .python)
        XCTAssertEqual(result.exitCode, 0, result.stderr)
        XCTAssertTrue(result.stdout.contains("0 0"))
        XCTAssertTrue(result.stdout.contains("2 4"))
    }

    func testPythonRunsFunction() {
        let code = """
        def add(a, b):
            return a + b
        print(add(2, 3))
        """
        let result = CodeExecutor.run(code: code, language: .python)
        XCTAssertEqual(result.exitCode, 0, result.stderr)
        XCTAssertTrue(result.stdout.contains("5"))
    }

    func testRunCodeToolWithPython() throws {
        let executor = AgentToolExecutor()
        let execution = executor.execute(ToolCall(
            tool: .runCode,
            arguments: ["code": "print(6 * 7)", "language": "python"]
        ))
        XCTAssertEqual(execution.event.status, .success)
        XCTAssertEqual(execution.event.tool, .runCode)
        XCTAssertTrue(execution.event.output.contains("42"))
    }

    func testRunTerminalPythonFile() throws {
        let filename = "py_test_\(UUID().uuidString).py"
        let url = WorkspaceManager.resolve(relativePath: filename)
        defer { try? FileManager.default.removeItem(at: url) }
        try WorkspaceManager.writeFile(at: url, content: "print('hello from python', 2 + 2)\n")

        let executor = AgentToolExecutor()
        let execution = executor.execute(ToolCall(
            tool: .runTerminal,
            arguments: ["command": "python3 \(filename)"]
        ))
        XCTAssertEqual(execution.event.status, .success)
        XCTAssertTrue(execution.event.output.contains("hello from python 4"))
    }

    func testShellScriptRuns() {
        let result = CodeExecutor.run(code: "echo one\necho two\n", language: .shell)
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.stdout.contains("one"))
        XCTAssertTrue(result.stdout.contains("two"))
    }

    func testPromptContainsRunCodeAndMCP() {
        let prompt = AgentPrompt.build(mcpSummary: "Сервер: test\n  - ping: проверка")
        XCTAssertTrue(prompt.contains("run_code"))
        XCTAssertTrue(prompt.contains("mcp_call"))
        XCTAssertTrue(prompt.contains("ping"))
        XCTAssertTrue(prompt.contains("python"))
    }

    func testAgentProfilePromptAddition() {
        let original = AgentProfileStore.selectedID
        defer { AgentProfileStore.selectedID = original }
        AgentProfileStore.selectedID = "obedient"
        let prompt = AgentPrompt.build()
        XCTAssertTrue(prompt.contains("послушный"))
    }
}
