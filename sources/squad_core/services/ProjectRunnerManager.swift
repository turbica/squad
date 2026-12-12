import Foundation
import Darwin

/// Runs and monitors project servers/commands completely decoupled from terminal agent sessions.
public final class ProjectRunnerManager: @unchecked Sendable {
    private struct ActiveProcessEntry {
        let pid: pid_t
        let readSource: DispatchSourceRead
        let readFD: Int32
        var partialLine: String
        var stopRequested: Bool
    }

    private let lock = NSLock()
    private let ioQueue = DispatchQueue(label: "com.squad.runner.io", qos: .utility)
    private var states: [UUID: RunnerRuntimeState] = [:]
    private var activeProcesses: [UUID: ActiveProcessEntry] = [:]
    private var pendingEmitWork: DispatchWorkItem?
    private let maxLogLines: Int

    public var onStatesChanged: (([UUID: RunnerRuntimeState]) -> Void)?

    public init(maxLogLines: Int = 2000) {
        self.maxLogLines = maxLogLines
    }

    deinit {
        stopAll()
    }

    public func snapshotStates() -> [UUID: RunnerRuntimeState] {
        lock.lock()
        defer { lock.unlock() }
        return states
    }

    public func start(_ command: ProjectRunCommand, shellPath: String = "/bin/zsh") {
        stop(commandID: command.id)

        let expandedDir = (command.projectDirectory as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        let validDir = (FileManager.default.fileExists(atPath: expandedDir, isDirectory: &isDir) && isDir.boolValue)
            ? expandedDir
            : FileManager.default.homeDirectoryForCurrentUser.path

        let resolvedShell = FileManager.default.isExecutableFile(atPath: shellPath) ? shellPath : "/bin/zsh"

        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let existingPath = env["PATH"] ?? "/usr/bin:/bin"
        env["PATH"] = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:\(existingPath)"
        env["FORCE_COLOR"] = "0"
        env["NO_COLOR"] = "1"
        for (k, v) in command.environment {
            env[k] = v
        }

        var pipeFDs: [Int32] = [0, 0]
        guard Darwin.pipe(&pipeFDs) == 0 else {
            markStartFailure(command, message: "Failed to create output pipe (\(errno))")
            return
        }
        let readFD = pipeFDs[0]
        let writeFD = pipeFDs[1]

        let currentFlags = fcntl(readFD, F_GETFL, 0)
        if currentFlags >= 0 {
            _ = fcntl(readFD, F_SETFL, currentFlags | O_NONBLOCK)
        }
        _ = fcntl(readFD, F_SETFD, FD_CLOEXEC)

        var fileActions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&fileActions)
        defer { posix_spawn_file_actions_destroy(&fileActions) }
        posix_spawn_file_actions_adddup2(&fileActions, writeFD, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&fileActions, writeFD, STDERR_FILENO)
        posix_spawn_file_actions_addclose(&fileActions, writeFD)
        posix_spawn_file_actions_addclose(&fileActions, readFD)

        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP))
        posix_spawnattr_setpgroup(&attr, 0)

        let script = "cd \(Self.shellSingleQuote(validDir)) || exit 1\n\(command.command)"
        let argStrings = [resolvedShell, "-l", "-c", script]
        let cArgs: [UnsafeMutablePointer<CChar>?] = argStrings.map { strdup($0) } + [nil]
        defer {
            for ptr in cArgs where ptr != nil { free(ptr) }
        }

        let envStrings = env.map { "\($0.key)=\($0.value)" }
        let cEnv: [UnsafeMutablePointer<CChar>?] = envStrings.map { strdup($0) } + [nil]
        defer {
            for ptr in cEnv where ptr != nil { free(ptr) }
        }

        var childPID: pid_t = 0
        let spawnResult = posix_spawn(&childPID, resolvedShell, &fileActions, &attr, cArgs, cEnv)
        Darwin.close(writeFD)

        guard spawnResult == 0, childPID > 1 else {
            Darwin.close(readFD)
            let reason = String(cString: strerror(spawnResult))
            markStartFailure(command, message: "Failed to start: \(reason)")
            return
        }

        let readSource = DispatchSource.makeReadSource(fileDescriptor: readFD, queue: ioQueue)
        readSource.setEventHandler { [weak self, weak readSource] in
            guard let self else { return }
            let eof = self.drainPipeNonBlocking(fd: readFD, commandID: command.id)
            if eof, let readSource, !readSource.isCancelled {
                readSource.cancel()
            }
        }
        readSource.setCancelHandler {
            Darwin.close(readFD)
        }

        let initialState = RunnerRuntimeState(
            command: command,
            status: .running,
            pid: childPID,
            startedAt: Date(),
            stoppedAt: nil,
            lastExitCode: nil,
            detectedURLs: [],
            logLines: ["$ \(command.command)"]
        )

        lock.lock()
        states[command.id] = initialState
        activeProcesses[command.id] = ActiveProcessEntry(
            pid: childPID,
            readSource: readSource,
            readFD: readFD,
            partialLine: "",
            stopRequested: false
        )
        lock.unlock()

        readSource.resume()
        scheduleEmit(immediate: true)

        DispatchQueue.global(qos: .utility).async { [weak self] in
            var rawStatus: Int32 = 0
            while true {
                let waited = waitpid(childPID, &rawStatus, 0)
                if waited == -1 && errno == EINTR {
                    continue
                }
                break
            }

            let exitCode: Int32
            if (rawStatus & 0x7F) == 0 {
                exitCode = (rawStatus >> 8) & 0xFF
            } else {
                exitCode = 128 + (rawStatus & 0x7F)
            }

            guard let self else { return }
            self.ioQueue.asyncAfter(deadline: .now() + 0.04) { [weak self] in
                guard let self else { return }
                if !readSource.isCancelled {
                    _ = self.drainPipeNonBlocking(fd: readFD, commandID: command.id)
                    readSource.cancel()
                }
                self.handleTermination(commandID: command.id, pid: childPID, exitCode: exitCode)
            }
        }
    }

    public func stop(commandID: UUID) {
        lock.lock()
        guard var entry = activeProcesses[commandID] else {
            lock.unlock()
            return
        }
        entry.stopRequested = true
        activeProcesses[commandID] = entry
        let pid = entry.pid
        lock.unlock()

        guard pid > 1 else { return }

        Darwin.kill(-pid, SIGTERM)
        Darwin.kill(pid, SIGTERM)

        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let stillSameProcess = (self.activeProcesses[commandID]?.pid == pid)
            self.lock.unlock()
            if stillSameProcess {
                Darwin.kill(-pid, SIGKILL)
                Darwin.kill(pid, SIGKILL)
            }
        }
    }

    public func forceKill(commandID: UUID) {
        lock.lock()
        guard var entry = activeProcesses[commandID] else {
            lock.unlock()
            return
        }
        entry.stopRequested = true
        activeProcesses[commandID] = entry
        let pid = entry.pid
        lock.unlock()

        guard pid > 1 else { return }
        Darwin.kill(-pid, SIGKILL)
        Darwin.kill(pid, SIGKILL)
    }

    public func removeState(commandID: UUID) {
        stop(commandID: commandID)
        lock.lock()
        states.removeValue(forKey: commandID)
        lock.unlock()
        scheduleEmit(immediate: true)
    }

    public func restart(_ command: ProjectRunCommand, shellPath: String = "/bin/zsh") {
        stop(commandID: command.id)
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.start(command, shellPath: shellPath)
        }
    }

    public func clearLogs(commandID: UUID) {
        lock.lock()
        states[commandID]?.logLines.removeAll()
        lock.unlock()
        scheduleEmit(immediate: true)
    }

    public func stopAll() {
        lock.lock()
        let ids = Array(activeProcesses.keys)
        lock.unlock()
        for id in ids {
            stop(commandID: id)
        }
    }

    // MARK: - Output & Termination Handling

    private func markStartFailure(_ command: ProjectRunCommand, message: String) {
        lock.lock()
        activeProcesses.removeValue(forKey: command.id)
        states[command.id] = RunnerRuntimeState(
            command: command,
            status: .failed,
            pid: nil,
            startedAt: nil,
            lastExitCode: nil,
            detectedURLs: [],
            logLines: ["$ \(command.command)", message]
        )
        lock.unlock()
        scheduleEmit(immediate: true)
    }

    /// Drains any immediately available bytes from a non-blocking pipe FD.
    /// Returns `true` when EOF is observed.
    private func drainPipeNonBlocking(fd: Int32, commandID: UUID) -> Bool {
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let bytesRead = Darwin.read(fd, &buffer, buffer.count)
            if bytesRead > 0 {
                let data = Data(buffer[0..<bytesRead])
                appendOutput(data, for: commandID)
            } else if bytesRead == 0 {
                return true
            } else {
                if errno == EINTR {
                    continue
                }
                if errno == EAGAIN || errno == EWOULDBLOCK {
                    return false
                }
                return true
            }
        }
    }

    private func appendOutput(_ data: Data, for commandID: UUID) {
        guard let raw = String(data: data, encoding: .utf8), !raw.isEmpty else { return }
        let cleaned = AgentHeuristicClassifier.stripANSI(raw)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        lock.lock()
        guard var state = states[commandID], var entry = activeProcesses[commandID] else {
            lock.unlock()
            return
        }

        let combined = entry.partialLine + cleaned
        var parts = combined.components(separatedBy: "\n")
        if !combined.hasSuffix("\n") {
            entry.partialLine = parts.removeLast()
        } else {
            entry.partialLine = ""
            if parts.last == "" { parts.removeLast() }
        }

        for line in parts where !line.isEmpty {
            state.logLines.append(line)
            for url in RunnerURLDetector.extractURLs(from: line) where !state.detectedURLs.contains(url) {
                state.detectedURLs.append(url)
            }
        }
        if !entry.partialLine.isEmpty {
            for url in RunnerURLDetector.extractURLs(from: entry.partialLine) where !state.detectedURLs.contains(url) {
                state.detectedURLs.append(url)
            }
        }

        if state.logLines.count > maxLogLines {
            state.logLines.removeFirst(state.logLines.count - maxLogLines)
        }

        activeProcesses[commandID] = entry
        states[commandID] = state
        lock.unlock()

        scheduleEmit(immediate: false)
    }

    private func handleTermination(commandID: UUID, pid: pid_t, exitCode: Int32) {
        lock.lock()
        guard let currentEntry = activeProcesses[commandID], currentEntry.pid == pid else {
            lock.unlock()
            return
        }
        activeProcesses.removeValue(forKey: commandID)

        if var state = states[commandID] {
            if !currentEntry.partialLine.isEmpty {
                state.logLines.append(currentEntry.partialLine)
            }
            let wasStopped = currentEntry.stopRequested
            state.status = (wasStopped || exitCode == 0) ? .stopped : .failed
            state.pid = nil
            state.stoppedAt = Date()
            state.lastExitCode = exitCode
            state.logLines.append(wasStopped ? "[Stopped]" : "[Exited with code \(exitCode)]")
            if state.logLines.count > maxLogLines {
                state.logLines.removeFirst(state.logLines.count - maxLogLines)
            }
            states[commandID] = state
        }
        lock.unlock()
        scheduleEmit(immediate: true)
    }

    private func scheduleEmit(immediate: Bool) {
        lock.lock()
        if immediate {
            pendingEmitWork?.cancel()
            pendingEmitWork = nil
            let snapshot = states
            let callback = onStatesChanged
            lock.unlock()
            DispatchQueue.main.async {
                callback?(snapshot)
            }
            return
        }

        if pendingEmitWork != nil {
            lock.unlock()
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.pendingEmitWork = nil
            let snapshot = self.states
            let callback = self.onStatesChanged
            self.lock.unlock()
            DispatchQueue.main.async {
                callback?(snapshot)
            }
        }
        pendingEmitWork = work
        lock.unlock()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private static func shellSingleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
