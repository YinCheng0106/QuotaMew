import Foundation
import Darwin

// Explicit invocation only. There is no installer, settings discovery or live probing.
func runBridge() -> Int32 {
    let arguments = Array(CommandLine.arguments.dropFirst())
    var downstream: ClaudeBridgeDownstreamCommand?
    var commandGeneration: ClaudeSnapshotGeneration?
    var snapshotURL = ClaudeSnapshotReader.defaultSnapshotURL()
    guard arguments.count % 2 == 0 else { return 64 }
    var seen = Set<String>()
    for offset in stride(from: 0, to: arguments.count, by: 2) {
        guard seen.insert(arguments[offset]).inserted else { return 64 }
        if arguments[offset] == "--snapshot-file" {
            // Explicit synthetic/dev output override. Never inferred from provider input.
            guard arguments[offset + 1].hasPrefix("/") else { return 64 }
            snapshotURL = URL(fileURLWithPath: arguments[offset + 1])
            guard snapshotURL.lastPathComponent == "usage-v1.json" else { return 64 }
            continue
        }
        guard arguments[offset] == "--downstream-file" else { return 64 }
        // Reuse the no-follow opener, then validate a regular, owner-only command file.
        // The file is setup-owned opaque command configuration, not provider data.
        do {
            guard arguments[offset + 1].hasPrefix("/") else { return 64 }
            let handle = try ClaudeSnapshotFileOpener().open(
                at: URL(fileURLWithPath: arguments[offset + 1]), privateDirectory: true)
            defer { try? handle.close() }
            let (data, generation) = try ClaudeSnapshotFileOpener.readStable(handle, limit: 8_192, command: true)
            commandGeneration = generation
            guard let command = String(data: data, encoding: .utf8),
                  !command.isEmpty, !command.utf8.contains(0) else { return 64 }
            downstream = .userAuthoredShell(command)
        } catch { return 64 }
    }
    // Check after parsing both options, including aliases on case-insensitive volumes.
    if let commandGeneration {
        var target = stat()
        if lstat(snapshotURL.path, &target) == 0,
           commandGeneration.device == target.st_dev, commandGeneration.inode == target.st_ino { return 64 }
    }
    let bytes: Data
    do { bytes = try ClaudeBridgeInput.read(descriptor: STDIN_FILENO) }
    catch is CancellationError { return 130 }
    catch { return 3 }
    let result = ClaudeBridgeComposition.execute(
        originalBytes: bytes, bridge: .init(writer: .init(fileURL: snapshotURL, excluding: commandGeneration)),
        downstream: downstream,
        outputDescriptor: STDOUT_FILENO
    )
    return result.exitCode
}

// Keep cancellation cooperative so the renderer's separate process group is
// cleaned up before exit. A caught signal returns to its default on exec.
let bridge = Task { @MainActor in runBridge() }
let cancellationSources = [SIGTERM, SIGINT].map { number in
    signal(number, { _ in })
    let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
    source.setEventHandler { @Sendable [bridge] in bridge.cancel() }
    source.resume()
    return source
}
let result = await bridge.value
cancellationSources.forEach { $0.cancel() }
exit(result)
