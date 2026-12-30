import Foundation
import SwiftData

/// Adds, edits and deletes children, keeping the cloud copy in step with the phone.
@MainActor
@Observable
final class ChildrenViewModel {
    var isDeleting = false
    var errorMessage: String?

    private static var saveTasks: [UUID: Task<Void, Never>] = [:]
    private static let supabaseService = SupabaseService.shared

    func add(name: String, accountID: UUID?, context: ModelContext) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let child = Child(name: trimmed)
        context.insert(child)
        try? context.save()
        Self.save(child, accountID: accountID)
    }

    /// Sends the child's name and colour. A failure leaves the child marked for the next launch.
    static func save(_ child: Child, accountID: UUID?) {
        guard let accountID, child.needsCloudSave else { return }
        let id = child.id
        let previous = saveTasks[id]
        saveTasks[id] = Task {
            await previous?.value
            guard !Task.isCancelled, child.modelContext != nil, child.needsCloudSave else { return }
            let name = child.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let color = child.colorIndex
            guard !name.isEmpty else { return }
            do {
                try await supabaseService.saveChild(
                    id: id,
                    profileID: accountID,
                    name: name,
                    colorIndex: color,
                    createdAt: child.createdAt
                )
                // Edited again while this was sending: the newer save still has to go.
                guard child.modelContext != nil,
                      child.name.trimmingCharacters(in: .whitespacesAndNewlines) == name,
                      child.colorIndex == color else { return }
                child.needsCloudSave = false
                try? child.modelContext?.save()
            } catch {
                return
            }
        }
    }

    /// Stops every save and waits until none can still write to the cloud.
    static func stopSaves() async {
        let tasks = Array(saveTasks.values)
        for task in tasks { task.cancel() }
        for task in tasks { await task.value }
    }

    static func saveWaiting(accountID: UUID, context: ModelContext) {
        let waiting = FetchDescriptor<Child>(predicate: #Predicate { $0.needsCloudSave })
        for child in (try? context.fetch(waiting)) ?? [] {
            save(child, accountID: accountID)
        }
    }

    /// Deletes the child from the cloud first, so a failure leaves everything on the phone.
    func delete(_ child: Child, accountID: UUID?, context: ModelContext) async {
        guard !isDeleting else { return }
        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false }

        let id = child.id
        let name = child.name
        var removedEveryFile = true
        if accountID != nil {
            // A late save or upload would create the child again.
            await Self.saveTasks[id]?.value
            await CaptureViewModel.stopUploads(for: child.artworks.map(\.id))
            do {
                removedEveryFile = try await Self.supabaseService.deleteChild(id: id)
            } catch {
                errorMessage = "\(name) couldn't be deleted. Check your connection and try again."
                return
            }
        }

        let localPaths = child.artworks.flatMap { [$0.localImagePath, $0.originalLocalImagePath] }
            + child.wallpapers.map(\.localImagePath)
        context.delete(child)
        do {
            try context.save()
        } catch {
            context.rollback()
            errorMessage = "\(name) couldn't be removed from this phone. Please try again."
            return
        }
        Self.saveTasks[id] = nil
        for path in localPaths.compactMap({ $0 }) where !path.isEmpty {
            try? FileManager.default.removeItem(at: URL.documentsDirectory.appendingPathComponent(path))
        }
        if !removedEveryFile {
            errorMessage = "\(name) was deleted, but some photos couldn't be removed from the cloud."
        }
    }
}
