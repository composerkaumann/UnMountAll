import Foundation

@MainActor
final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case scanning
        case unmounting
        case forcing(String)
        case forcingAll

        var isBusy: Bool { self != .idle }
    }

    private var scanIncomplete = false
    @Published private(set) var targets: [MountTarget] = []
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var statusMessage = "Scanning mounted items…"
    @Published var forceConfirmation: MountTarget?
    @Published var forceAllConfirmation = false
    @Published var finderRefreshConfirmation = false

    var hasActiveConfirmation: Bool {
        forceConfirmation != nil || forceAllConfirmation || finderRefreshConfirmation
    }

    var windowActionsDisabled: Bool {
        phase.isBusy || hasActiveConfirmation
    }

    var hasNormalTargets: Bool {
        targets.contains { $0.failureMessage == nil }
    }

    var hasActionableFailures: Bool {
        targets.contains { $0.failureMessage != nil && !$0.isLeftMounted }
    }

    func scan() async {
        guard !windowActionsDisabled else { return }
        phase = .scanning
        statusMessage = "Scanning mounted items…"
        defer { phase = .idle }

        do {
            let command = try await ScriptRunner.run(arguments: ["--list-machine"])
            guard command.status == 0 || command.status == 2 else {
                targets = []
                statusMessage = command.error.nonEmpty ?? "Scanning failed."
                return
            }
            targets = MachineOutputParser.parse(command.output).compactMap {
                if case let .target(target) = $0 { target } else { nil }
            }
            scanIncomplete = command.status == 2
            if scanIncomplete {
                statusMessage = command.error.nonEmpty ?? String(localized: "Scan incomplete. Rescan to check missing items.")
                return
            }
            statusMessage = targets.isEmpty
                ? "No supported mounted items found."
                : "Found \(targets.count) mounted \(targets.count == 1 ? "item" : "items")."
        } catch {
            targets = []
            statusMessage = error.localizedDescription
        }
    }

    func unmountAll() async {
        guard !windowActionsDisabled, hasNormalTargets else { return }
        let selected = targets.filter { $0.failureMessage == nil && !$0.isLeftMounted }
        phase = .unmounting
        defer { phase = .idle }

        for target in selected {
            await unmountSelected(target)
        }
        let remaining = Set(targets.map(\.id))
        let successes = selected.filter { !remaining.contains($0.id) }.count
        statusMessage = scanIncomplete
            ? String(localized: "Scan incomplete. Unmounted \(successes) of \(selected.count) listed items.")
            : "Unmounted \(successes) of \(selected.count)."
    }

    func unmount(_ target: MountTarget) async {
        guard !windowActionsDisabled, targets.contains(target), !target.isLeftMounted, target.failureMessage == nil else { return }
        phase = .unmounting
        defer { phase = .idle }
        await unmountSelected(target)
    }

    private func unmountSelected(_ target: MountTarget) async {
        statusMessage = "Unmounting \(target.name)…"

        do {
            let command = try await ScriptRunner.run(arguments: [
                "--unmount-machine", target.kind.rawValue, target.target, target.id
            ])
            guard let result = verifiedResult(from: command, for: target) else {
                statusMessage = command.error.nonEmpty ?? "The unmount operation failed."
                return
            }

            if result.state == .success {
                targets.removeAll { $0.id == target.id }
                statusMessage = "\(target.name) was unmounted successfully."
            } else {
                updateFailure(for: target.id, message: result.message)
                statusMessage = "Could not unmount \(target.name). Choose Force or Leave Mounted."
            }
        } catch {
            updateFailure(for: target.id, message: error.localizedDescription)
            statusMessage = error.localizedDescription
        }
    }

    func requestForce(_ target: MountTarget) {
        guard !windowActionsDisabled else { return }
        forceConfirmation = target
    }

    func requestFinderRefresh() {
        guard !windowActionsDisabled else { return }
        finderRefreshConfirmation = true
    }

    func refreshFinderConfirmed() async {
        guard !phase.isBusy else { return }
        finderRefreshConfirmation = false
        phase = .scanning
        statusMessage = "Refreshing Finder…"
        defer { phase = .idle }

        do {
            let command = try await ScriptRunner.run(arguments: ["--refresh-finder"])
            if command.status == 0 {
                statusMessage = "Finder refreshed. Rescan to update mounted items."
            } else {
                statusMessage = command.error.nonEmpty ?? "Finder could not be refreshed."
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func requestForceAll() {
        guard !windowActionsDisabled, hasActionableFailures else { return }
        forceAllConfirmation = true
    }

    func leaveMounted(_ target: MountTarget) {
        guard !windowActionsDisabled,
              let index = targets.firstIndex(where: { $0.id == target.id }) else { return }
        targets[index].isLeftMounted = true
        targets[index].failureMessage = "Left mounted by user."
        statusMessage = "\(target.name) will remain mounted."
    }

    func forceConfirmed(_ target: MountTarget) async {
        guard !phase.isBusy, targets.contains(target),
              target.failureMessage != nil, !target.isLeftMounted else { return }
        forceConfirmation = nil
        phase = .forcing(target.id)
        statusMessage = "Forcing \(target.name)…"
        defer { phase = .idle }

        do {
            let command = try await ScriptRunner.run(arguments: ["--force-machine", target.kind.rawValue, target.target, target.id])
            let result = verifiedResult(from: command, for: target)

            if result?.state == .success {
                targets.removeAll { $0.id == target.id }
                statusMessage = "\(target.name) was forcibly removed."
            } else {
                let message = result?.message ?? command.error.nonEmpty ?? "Force operation failed."
                if let index = targets.firstIndex(where: { $0.id == target.id }) {
                    targets[index].failureMessage = message
                }
                statusMessage = "Could not remove \(target.name)."
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func forceAllConfirmed() async {
        guard !phase.isBusy else { return }
        let failures = targets.filter { $0.failureMessage != nil && !$0.isLeftMounted }
        guard !failures.isEmpty else { return }

        forceAllConfirmation = false
        phase = .forcingAll
        var successCount = 0

        for target in failures {
            statusMessage = "Forcing \(target.name)…"
            do {
                let command = try await ScriptRunner.run(arguments: [
                    "--force-machine", target.kind.rawValue, target.target, target.id
                ])
                if let result = verifiedResult(from: command, for: target), result.state == .success {
                    targets.removeAll { $0.id == target.id }
                    successCount += 1
                } else {
                    let message = verifiedResult(from: command, for: target)?.message
                        ?? command.error.nonEmpty
                        ?? "Force operation failed."
                    updateFailure(for: target.id, message: message)
                }
            } catch {
                updateFailure(for: target.id, message: error.localizedDescription)
            }
        }

        phase = .idle
        let failureCount = failures.count - successCount
        statusMessage = failureCount == 0
            ? "All \(successCount) remaining items were forcibly removed."
            : "Forcibly removed \(successCount) of \(failures.count); \(failureCount) still failed."
    }

    func shortcutNumber(for target: MountTarget) -> Int? {
        guard let index = targets.firstIndex(where: { $0.id == target.id }), index < 9 else {
            return nil
        }
        return index + 1
    }

    func targetForShortcut(_ number: Int) -> MountTarget? {
        guard (1...9).contains(number), targets.indices.contains(number - 1) else { return nil }
        let target = targets[number - 1]
        return target.isLeftMounted ? nil : target
    }

    private func verifiedResult(from command: CommandResult, for target: MountTarget) -> ActionResult? {
        let records = MachineOutputParser.parse(command.output)
        guard records.count == 1, case let .result(result) = records[0],
              result.target.id == target.id, result.target.kind == target.kind,
              result.target.target == target.target,
              result.state == .failure || (result.state == .success && command.status == 0)
        else { return nil }
        return result
    }

    private func updateFailure(for id: String, message: String) {
        if let index = targets.firstIndex(where: { $0.id == id }) {
            targets[index].failureMessage = message
        }
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
