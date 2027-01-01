import Foundation

extension LinuxShell {
    static let osRelease = """
    NAME="OpenContainer Linux"
    ID=opencontainer
    ID_LIKE=linux
    VERSION_ID="1.2"
    PRETTY_NAME="OpenContainer Linux 1.2 (sandbox)"
    HOME_URL="https://github.com/v97715061-maker/OpenContainer"
    """

    func runCommand(_ command: String, args: [String], stdin: String) -> ShellOutput {
        switch command {
        case "help", "man": return helpOutput()
        case "clear": return ShellOutput(text: "", exitCode: 0, shouldClear: true)
        case "pwd": return .ok(cwd)
        case "cd": return cmdCd(args)
        case "ls", "dir": return cmdLs(args)
        case "cat": return cmdCat(args, stdin: stdin)
        case "echo": return cmdEcho(args)
        case "mkdir": return cmdMkdir(args)
        case "touch": return cmdTouch(args)
        case "rm": return cmdRm(args)
        case "cp": return cmdCopy(args, move: false)
        case "mv": return cmdCopy(args, move: true)
        case "head": return cmdHeadTail(args, stdin: stdin, isHead: true)
        case "tail": return cmdHeadTail(args, stdin: stdin, isHead: false)
        case "wc": return cmdWc(args, stdin: stdin)
        case "grep": return cmdGrep(args, stdin: stdin)
        case "find": return cmdFind(args)
        case "tree": return cmdTree(args)
        case "js", "node": return cmdJS(args, stdin: stdin)
        case "python", "python3", "py": return cmdPython(args, stdin: stdin)
        case "bash", "sh": return cmdShell(args, stdin: stdin)
        case "uname": return .ok(uname(args))
        case "whoami": return .ok(user)
        case "hostname": return .ok(host)
        case "date": return .ok(Date().formatted(date: .abbreviated, time: .standard))
        case "env", "printenv": return .ok(env.keys.sorted().map { "\($0)=\(env[$0] ?? "")" }.joined(separator: "\n"))
        case "history":
            return .ok(history.enumerated().map { "\($0.offset + 1)  \($0.element)" }.joined(separator: "\n"))
        case "fetch", "neofetch": return fetchOutput()
        case "free": return freeOutput()
        case "df": return dfOutput()
        case "models": return modelsOutput()
        case "exit", "logout": return .ok("Выход из сессии не предусмотрен: это встроенное Linux-окружение.")
        default:
            return .error("ocsh: command not found: \(command)\nВведите help, чтобы увидеть доступные команды.")
        }
    }

    // MARK: - Файловые команды

    private func cmdCd(_ args: [String]) -> ShellOutput {
        let target = args.first ?? "/"
        let resolved = ShellFS.normalize(target, cwd: cwd)
        guard fs.isDirectory(resolved, cwd: "/") else {
            return .error("ocsh: cd: \(target): No such file or directory")
        }
        cwd = resolved
        return .ok()
    }

    private func cmdLs(_ args: [String]) -> ShellOutput {
        var flags = Set<Character>()
        var paths: [String] = []
        for arg in args {
            if arg.hasPrefix("-") && arg.count > 1 && arg != "-" {
                flags.formUnion(arg.dropFirst())
            } else {
                paths.append(arg)
            }
        }
        if paths.isEmpty { paths = ["."] }
        var chunks: [String] = []
        for path in paths {
            do {
                let normalized = ShellFS.normalize(path, cwd: cwd)
                var entries: [ShellEntry]
                if normalized == "/etc" {
                    entries = [ShellEntry(name: "os-release", isDirectory: false, size: Int64(Self.osRelease.utf8.count))]
                } else {
                    entries = try fs.list(path, cwd: cwd)
                }
                if !flags.contains("a") {
                    entries = entries.filter { !$0.name.hasPrefix(".") }
                }
                let lines: [String]
                if flags.contains("l") {
                    lines = entries.map { entry in
                        let type = entry.isDirectory ? "drwxr-xr-x" : "-rw-r--r--"
                        let size = String(format: "%8lld", entry.size)
                        return "\(type) 1 user user \(size) \(entry.name)\(entry.isDirectory ? "/" : "")"
                    }
                } else {
                    lines = [entries.map { $0.name + ($0.isDirectory ? "/" : "") }.joined(separator: "  ")]
                }
                if paths.count > 1 { chunks.append("\(path):\n" + (lines.isEmpty ? "" : lines.joined(separator: "\n"))) }
                else { chunks.append(lines.joined(separator: "\n")) }
            } catch {
                chunks.append("ls: \(error.localizedDescription)")
            }
        }
        return .ok(chunks.joined(separator: "\n\n"))
    }

    private func cmdCat(_ args: [String], stdin: String) -> ShellOutput {
        let files = args.filter { !$0.hasPrefix("-") }
        if files.isEmpty { return .ok(stdin) }
        var parts: [String] = []
        for file in files {
            if ShellFS.normalize(file, cwd: cwd) == "/etc/os-release" {
                parts.append(Self.osRelease)
                continue
            }
            do { parts.append(try fs.read(file, cwd: cwd)) }
            catch { return .error("cat: \(error.localizedDescription)") }
        }
        return .ok(parts.joined(separator: ""))
    }

    private func cmdEcho(_ args: [String]) -> ShellOutput {
        var words = args
        if words.first == "-n" { words.removeFirst() }
        return .ok(words.joined(separator: " "))
    }

    private func cmdMkdir(_ args: [String]) -> ShellOutput {
        let recursive = args.contains("-p")
        let paths = args.filter { !$0.hasPrefix("-") }
        guard !paths.isEmpty else { return .error("mkdir: missing operand") }
        for path in paths {
            do { try fs.mkdir(path, cwd: cwd, recursive: recursive) }
            catch { return .error("mkdir: \(error.localizedDescription)") }
        }
        return .ok()
    }

    private func cmdTouch(_ args: [String]) -> ShellOutput {
        let paths = args.filter { !$0.hasPrefix("-") }
        guard !paths.isEmpty else { return .error("touch: missing operand") }
        for path in paths {
            do { if !fs.exists(path, cwd: cwd) { try fs.write(path, content: "", cwd: cwd) } }
            catch { return .error("touch: \(error.localizedDescription)") }
        }
        return .ok()
    }

    private func cmdRm(_ args: [String]) -> ShellOutput {
        let flags = Set(args.filter { $0.hasPrefix("-") }.joined())
        let recursive = flags.contains("r") || flags.contains("R")
        let force = flags.contains("f")
        let paths = args.filter { !$0.hasPrefix("-") }
        guard !paths.isEmpty else { return .error("rm: missing operand") }
        for path in paths {
            do { try fs.remove(path, cwd: cwd, recursive: recursive) }
            catch ShellError.notFound where force { continue }
            catch { return .error("rm: \(error.localizedDescription)") }
        }
        return .ok()
    }

    private func cmdCopy(_ args: [String], move: Bool) -> ShellOutput {
        let recursive = args.contains("-r") || args.contains("-R")
        let paths = args.filter { !$0.hasPrefix("-") }
        let name = move ? "mv" : "cp"
        guard paths.count >= 2, let destination = paths.last else {
            return .error("\(name): missing destination file operand")
        }
        for source in paths.dropLast() {
            do {
                if move { try fs.move(source, to: destination, cwd: cwd) }
                else { try fs.copy(source, to: destination, cwd: cwd, recursive: recursive) }
            } catch { return .error("\(name): \(error.localizedDescription)") }
        }
        return .ok()
    }

    // MARK: - Текст и поиск

    private func cmdHeadTail(_ args: [String], stdin: String, isHead: Bool) -> ShellOutput {
        var count = 10
        var rest = args
        if let flagIndex = rest.firstIndex(of: "-n"), flagIndex + 1 < rest.count, let value = Int(rest[flagIndex + 1]) {
            count = max(0, value)
            rest.removeSubrange(flagIndex...(flagIndex + 1))
        }
        let file = rest.first { !$0.hasPrefix("-") }
        let text: String
        if let file {
            do { text = try fs.read(file, cwd: cwd) } catch { return .error("\(isHead ? "head" : "tail"): \(error.localizedDescription)") }
        } else { text = stdin }
        let lines = text.isEmpty ? [] : text.components(separatedBy: "\n")
        let selected = isHead ? Array(lines.prefix(count)) : Array(lines.suffix(count))
        return .ok(selected.joined(separator: "\n"))
    }

    private func cmdWc(_ args: [String], stdin: String) -> ShellOutput {
        let countLinesOnly = args.contains("-l")
        let file = args.first { !$0.hasPrefix("-") }
        let text: String
        if let file {
            do { text = try fs.read(file, cwd: cwd) } catch { return .error("wc: \(error.localizedDescription)") }
        } else { text = stdin }
        let lines = text.isEmpty ? 0 : text.components(separatedBy: "\n").count - 1
        if countLinesOnly { return .ok("\(lines)") }
        let words = text.split { $0.isWhitespace }.count
        let bytes = text.utf8.count
        let counts = "\(pad(String(lines), 7)) \(pad(String(words), 7)) \(pad(String(bytes), 7))"
        return .ok(counts + (file.map { " \($0)" } ?? ""))
    }

    /// Дополняет строку пробелами справа до заданной ширины.
    func pad(_ value: String, _ width: Int) -> String {
        value.count >= width ? value : value + String(repeating: " ", count: width - value.count)
    }

    private func cmdGrep(_ args: [String], stdin: String) -> ShellOutput {
        let flags = args.filter { $0.hasPrefix("-") && $0 != "-" }
        let caseInsensitive = flags.contains("-i")
        let showNumbers = flags.contains("-n")
        let positional = args.filter { !$0.hasPrefix("-") || $0 == "-" }
        guard let pattern = positional.first else { return .error("grep: missing pattern") }
        var lines: [String] = []
        let files = Array(positional.dropFirst())
        if files.isEmpty {
            lines = stdin.isEmpty ? [] : stdin.components(separatedBy: "\n")
        } else {
            for file in files {
                if ShellFS.normalize(file, cwd: cwd) == "/etc/os-release" {
                    lines.append(contentsOf: Self.osRelease.components(separatedBy: "\n"))
                    continue
                }
                do { lines.append(contentsOf: try fs.read(file, cwd: cwd).components(separatedBy: "\n")) }
                catch { return .error("grep: \(error.localizedDescription)") }
            }
        }
        var matched: [String] = []
        for (index, line) in lines.enumerated() {
            let contains = caseInsensitive
                ? line.range(of: pattern, options: .caseInsensitive) != nil
                : line.contains(pattern)
            if contains { matched.append(showNumbers ? "\(index + 1):\(line)" : line) }
        }
        return ShellOutput(text: matched.joined(separator: "\n"), exitCode: matched.isEmpty ? 1 : 0, shouldClear: false)
    }

    private func cmdFind(_ args: [String]) -> ShellOutput {
        let start = args.first { !$0.hasPrefix("-") } ?? "."
        let startURL = fs.url(for: start, cwd: cwd)
        guard FileManager.default.fileExists(atPath: startURL.path) else {
            return .error("find: '\(start)': No such file or directory")
        }
        guard let enumerator = FileManager.default.enumerator(at: startURL, includingPropertiesForKeys: [.isDirectoryKey]) else {
            return .ok(start)
        }
        var result: [String] = [ShellFS.normalize(start, cwd: cwd)]
        for case let url as URL in enumerator {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let virtual = fs.virtualPath(for: url)
            result.append(virtual + (isDir ? "/" : ""))
        }
        return .ok(result.sorted().joined(separator: "\n"))
    }

    private func cmdTree(_ args: [String]) -> ShellOutput {
        let start = args.first { !$0.hasPrefix("-") } ?? "."
        let startURL = fs.url(for: start, cwd: cwd)
        guard FileManager.default.fileExists(atPath: startURL.path) else {
            return .error("tree: '\(start)': No such file or directory")
        }
        var output = [ShellFS.normalize(start, cwd: cwd) + "/"]
        var dirs = 0
        var files = 0
        func walk(_ url: URL, prefix: String) {
            let items = ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for (index, item) in items.enumerated() {
                let isLast = index == items.count - 1
                let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                output.append(prefix + (isLast ? "└── " : "├── ") + item.lastPathComponent + (isDir ? "/" : ""))
                if isDir {
                    dirs += 1
                    walk(item, prefix: prefix + (isLast ? "    " : "│   "))
                } else {
                    files += 1
                }
            }
        }
        walk(startURL, prefix: "")
        output.append("\n\(dirs) директорий, \(files) файлов")
        return .ok(output.joined(separator: "\n"))
    }

    // MARK: - JS / система

    private func cmdJS(_ args: [String], stdin: String) -> ShellOutput {
        var code = ""
        if args.first == "-e" {
            code = args.dropFirst().joined(separator: " ")
        } else if let first = args.first, fs.exists(first, cwd: cwd), !fs.isDirectory(first, cwd: cwd) {
            do { code = try fs.read(first, cwd: cwd) } catch { return .error("node: \(error.localizedDescription)") }
        } else if !args.isEmpty {
            code = args.joined(separator: " ")
        } else if !stdin.isEmpty {
            code = stdin
        }
        guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .error("node: используйте: js \"console.log(2 + 2)\" или node script.js")
        }
        let result = sandboxEngine.run(code: code)
        let combined = [result.stdout, result.stderr].filter { !$0.isEmpty }.joined(separator: "\n")
        return ShellOutput(text: combined, exitCode: result.exitCode == 0 ? 0 : 1, shouldClear: false)
    }

    private func cmdPython(_ args: [String], stdin: String) -> ShellOutput {
        var code = ""
        if args.first == "-c" {
            code = args.dropFirst().joined(separator: " ")
        } else if let first = args.first, fs.exists(first, cwd: cwd), !fs.isDirectory(first, cwd: cwd) {
            do { code = try fs.read(first, cwd: cwd) } catch { return .error("python: \(error.localizedDescription)") }
        } else if !args.isEmpty {
            code = args.joined(separator: " ")
        } else if !stdin.isEmpty {
            code = stdin
        }
        guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .error("python: используйте python script.py, python -c \"print(2+2)\" или передайте код через stdin")
        }
        let result = sandboxEngine.run(code: code, language: .python)
        let combined = [result.stdout, result.stderr].filter { !$0.isEmpty }.joined(separator: "\n")
        return ShellOutput(text: combined, exitCode: result.exitCode == 0 ? 0 : 1, shouldClear: false)
    }

    private func cmdShell(_ args: [String], stdin: String) -> ShellOutput {
        var script = ""
        if args.first == "-c" {
            script = args.dropFirst().joined(separator: " ")
        } else if let first = args.first, fs.exists(first, cwd: cwd), !fs.isDirectory(first, cwd: cwd) {
            do { script = try fs.read(first, cwd: cwd) } catch { return .error("sh: \(error.localizedDescription)") }
        } else if !stdin.isEmpty {
            script = stdin
        } else {
            script = args.joined(separator: " ")
        }
        guard !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .error("sh: пустой скрипт")
        }
        var last = ShellOutput.ok()
        for line in script.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            last = run(trimmed)
            if last.exitCode != 0 { break }
        }
        return last
    }

    private func uname(_ args: [String]) -> String {
        if args.contains("-a") {
            return "Linux opencontainer 6.1.1-opencontainer #1 SMP PREEMPT aarch64 GNU/Linux"
        }
        if args.contains("-r") { return "6.1.1-opencontainer" }
        if args.contains("-m") { return "aarch64" }
        if args.contains("-n") { return host }
        return "Linux"
    }

    private func fetchOutput() -> ShellOutput {
        let profile = DeviceProfile.current()
        let art = #"""
           ___                 ___         _             _
          / _ \ _ __  ___     / __\__ _ __| |_ _ _ _  __| |_ _ _ ___ _ _
         | (_) | '_ \/ -_)   / /  / _` / _` | ' \ ' \/ _` | '_/ -_) _ \ '_|
          \___/| .__/\___|   \/   \__,_\__,_|_||_|_||_\__,_|_| \___\___/_|
               |_|
        """#
        let lines = [
            art,
            "\(user)@\(host)",
            "----------------------",
            "OS:        OpenContainer Linux 1.2 (sandbox)",
            "Host:      \(profile.deviceName) (\(profile.deviceIdentifier))",
            "Kernel:    aarch64 6.1.1-opencontainer",
            "Shell:     ocsh (встроенный, без Process/QEMU)",
            "CPU:       \(profile.cpuCount) ядер",
            "Memory:    \(SizeFormat.text(profile.totalRAM)) RAM, доступно \(SizeFormat.text(profile.memoryBudget)) под модель",
            "Jetsam:    ~\(SizeFormat.text(profile.estimatedJetsamLimit)) (оценка лимита приложения)",
            "Workspace: \(fs.root.path)"
        ]
        return .ok(lines.joined(separator: "\n"))
    }

    private func freeOutput() -> ShellOutput {
        let profile = DeviceProfile.current()
        let total = profile.totalRAM
        let used = profile.currentFootprint
        let available = total > used ? total - used : 0
        let rows = [
            "Mem:     total \(SizeFormat.text(total))   used \(SizeFormat.text(used))   free \(SizeFormat.text(available))",
            "Jetsam:  ~\(SizeFormat.text(profile.estimatedJetsamLimit)) (оценка лимита на процесс)",
            "Доступно приложению: \(SizeFormat.text(profile.availableBeforeJetsam))"
        ]
        return .ok(rows.joined(separator: "\n"))
    }

    private func dfOutput() -> ShellOutput {
        let fsValue = fs.freeDiskSpace().map { SizeFormat.text($0) } ?? "н/д"
        let rows = [
            "Filesystem      Avail    Mounted on",
            "workspace       \(pad(fsValue, 8)) \(cwd)"
        ]
        return .ok(rows.joined(separator: "\n"))
    }

    private func modelsOutput() -> ShellOutput {
        let installed = ModelsDirectory.installedModels()
        guard !installed.isEmpty else {
            return .ok("Установленных моделей нет. Откройте вкладку «Модели» и скачайте рекомендованную.")
        }
        let active = ProviderFactory.activeLocalModel()?.lastPathComponent
        let lines = installed.map { url -> String in
            let mark = url.lastPathComponent == active ? "*" : " "
            return "\(mark) \(pad(url.lastPathComponent, 46)) \(SizeFormat.text(ModelsDirectory.size(of: url)))"
        }
        return .ok((["Активная модель отмечена *:"] + lines).joined(separator: "\n"))
    }

    private func helpOutput() -> ShellOutput {
        let rows = [
            "OpenContainer Linux — встроенный shell (без Process, system, popen, QEMU).",
            "",
            "Файлы:      ls [-l] [-a] [путь]   cd [путь]   pwd   cat <файл>   mkdir [-p] <dir>",
            "            touch <файл>   rm [-rf] <путь>   cp [-r] <откуда> <куда>   mv <откуда> <куда>",
            "            head/tail [-n N] <файл>   wc [-l] <файл>   grep [-in] <шаблон> [файл]",
            "            find [путь]   tree [путь]   echo <текст> > файл   echo <текст> >> файл",
            "Код:        js \"console.log('привет')\"   node script.js   cat script.js | node",
            "Система:    uname -a   whoami   hostname   date   env   history   free   df   fetch",
            "Модели:     models",
            "Прочее:     clear   help",
            "",
            "Примеры:  echo 'console.log(6 * 7)' > app.js && node app.js",
            "          echo 'привет' >> notes.txt   ls -l   cat notes.txt"
        ]
        return .ok(rows.joined(separator: "\n"))
    }
}
