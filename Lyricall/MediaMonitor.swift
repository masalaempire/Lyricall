import Foundation
import LyricCore

/// The helper streams full snapshots. No polling or per-frame calls into the player.
@MainActor
final class MediaMonitor {
    private var process: Process?
    private var listener: Task<Void, Never>?
    private var retry: Task<Void, Never>?
    private var failures = 0
    var onUpdate: (NowPlaying?) -> Void = { _ in }
    var onFailure: () -> Void = {}

    func start() {
        stop()
        guard let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              let framework = Bundle.main.privateFrameworksURL?.appendingPathComponent("MediaRemoteAdapter.framework")
        else { onFailure(); return }

        let child = Process()
        let output = Pipe()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        child.arguments = [script.path, framework.path, "stream", "--no-diff", "--micros", "--debounce=75"]
        child.standardOutput = output
        child.standardInput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        do { try child.run() } catch { failed(); return }
        process = child
        let reader = output.fileHandleForReading
        listener = Task.detached(priority: .userInitiated) { [weak self] in
            defer { try? reader.close() }
            var pending = Data()
            while !Task.isCancelled {
                let block = reader.availableData
                guard !block.isEmpty else { break }
                pending.append(block)
                while let newline = pending.firstIndex(of: 10) {
                    let message = pending.prefix(upTo: newline)
                    pending.removeSubrange(...newline)
                    do {
                        let snapshot = try NowPlaying.decode(message)
                        await self?.received(snapshot, from: child)
                    } catch {
                        #if DEBUG
                        if case DecodingError.typeMismatch(_, let context) = error {
                            print("Unexpected field:", context.codingPath.map(\.stringValue))
                        } else { print("Invalid adapter frame") }
                        #endif
                        continue
                    }
                }
                if pending.count > 24_000_000 { break }
            }
            await self?.ended(child)
        }
    }

    func stop() {
        retry?.cancel()
        listener?.cancel()
        if let process, process.isRunning { process.terminate() }
        process = nil
    }

    private func received(_ snapshot: NowPlaying?, from child: Process) {
        guard child === process else { return }
        failures = 0
        onUpdate(snapshot)
    }

    private func ended(_ child: Process) {
        guard child === process else { return }
        stop()
        failed()
    }

    private func failed() {
        onFailure()
        failures += 1
        let delay = min(60, 1 << min(6, failures))
        retry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            self?.start()
        }
    }
}
