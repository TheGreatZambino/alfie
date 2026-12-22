import Foundation
import SwiftData
import CoreData

/// Keeps first-launch seeding and iCloud sync from fighting each other.
///
/// Problem: every device seeds default categories/exercises/goals when its local store is
/// empty. A freshly installed second device is empty until CloudKit delivers the first
/// device's records, so it would seed its own copies and the account ends up with duplicates.
///
/// 1. `waitForInitialSync` holds seeding back (briefly, once per install) until synced data
///    shows up, or until it's clear there is none.
/// 2. `removeDuplicates` is the safety net that merges any duplicates that still slip through.
@MainActor
enum SyncCoordinator {
    private static let settledKey = "sync.initialSyncSettled"
    private static let cloudSeededKey = "sync.defaultsSeeded"

    static var iCloudAvailable: Bool { FileManager.default.ubiquityIdentityToken != nil }

    // MARK: - Seed gate

    /// Returns when it is safe to seed default data on this device.
    static func waitForInitialSync(context: ModelContext, timeout: TimeInterval = 12) async {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: settledKey) { return }
        guard iCloudAvailable else { return } // local-only: nothing to wait for, and don't mark settled

        let cloud = NSUbiquitousKeyValueStore.default
        cloud.synchronize()

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if hasSyncedData(in: context) { break }
            // Another device already seeded but its records haven't arrived yet: keep waiting.
            // Otherwise (nothing seeded anywhere) a short grace period is enough.
            let someoneSeeded = cloud.bool(forKey: cloudSeededKey)
            let graceOver = Date() > deadline.addingTimeInterval(-(timeout - 4))
            if !someoneSeeded && graceOver { break }
            try? await Task.sleep(for: .milliseconds(500))
        }

        defaults.set(true, forKey: settledKey)
        cloud.set(true, forKey: cloudSeededKey)
        cloud.synchronize()
    }

    private static func hasSyncedData(in context: ModelContext) -> Bool {
        let categories = (try? context.fetchCount(FetchDescriptor<Category>())) ?? 0
        let exercises = (try? context.fetchCount(FetchDescriptor<Exercise>())) ?? 0
        let goals = (try? context.fetchCount(FetchDescriptor<NutritionGoals>())) ?? 0
        return categories > 0 || exercises > 0 || goals > 0
    }

    // MARK: - Remote change observation

    private static var observer: NSObjectProtocol?
    private static var pendingCleanup: Task<Void, Never>?

    /// Dedupe shortly after launch and whenever CloudKit imports changes.
    static func startMonitoring() {
        guard observer == nil else { return }
        scheduleCleanup()
        observer = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in scheduleCleanup() }
        }
    }

    /// Debounced, with random jitter so two devices rarely dedupe in the same instant
    /// (each deletes a different copy and both vanish).
    private static func scheduleCleanup() {
        pendingCleanup?.cancel()
        pendingCleanup = Task { @MainActor in
            let jitter = Double.random(in: 3...7)
            try? await Task.sleep(for: .seconds(jitter))
            guard !Task.isCancelled else { return }
            // Fetch the context here rather than capturing one (ModelContext isn't Sendable).
            removeDuplicates(in: AppModelContainer.shared.mainContext)
        }
    }

    // MARK: - Duplicate cleanup

    static func removeDuplicates(in context: ModelContext) {
        var changed = false
        changed = mergeCategories(in: context) || changed
        changed = mergeExercises(in: context) || changed
        changed = keepOne(NutritionGoals.self, in: context, score: { Int($0.updatedAt.timeIntervalSince1970) }) || changed
        changed = keepOne(WorkoutGoals.self, in: context, score: { Int($0.updatedAt.timeIntervalSince1970) }) || changed
        changed = keepOne(Income.self, in: context, score: { _ in 0 }) || changed
        changed = keepOne(RetirementPlan.self, in: context, score: { $0.isSetupComplete ? 1 : 0 }) || changed
        changed = mergeSavingsAccounts(in: context) || changed
        if changed { try? context.save() }
    }

    private static func mergeCategories(in context: ModelContext) -> Bool {
        guard let all = try? context.fetch(FetchDescriptor<Category>()) else { return false }
        var changed = false
        for (_, group) in Dictionary(grouping: all, by: { $0.name.lowercased() }) where group.count > 1 {
            let ranked = group.sorted { ($0.transactions?.count ?? 0) + ($0.bills?.count ?? 0) > ($1.transactions?.count ?? 0) + ($1.bills?.count ?? 0) }
            let keeper = ranked[0]
            for extra in ranked.dropFirst() {
                for transaction in extra.transactions ?? [] { transaction.category = keeper }
                for bill in extra.bills ?? [] { bill.category = keeper }
                context.delete(extra)
                changed = true
            }
        }
        return changed
    }

    private static func mergeExercises(in context: ModelContext) -> Bool {
        guard let all = try? context.fetch(FetchDescriptor<Exercise>()) else { return false }
        var changed = false
        for (_, group) in Dictionary(grouping: all, by: { $0.name.lowercased() }) where group.count > 1 {
            let ranked = group.sorted { ($0.loggedSets?.count ?? 0) + ($0.templateEntries?.count ?? 0) > ($1.loggedSets?.count ?? 0) + ($1.templateEntries?.count ?? 0) }
            let keeper = ranked[0]
            for extra in ranked.dropFirst() {
                for set in extra.loggedSets ?? [] { set.exercise = keeper }
                for entry in extra.templateEntries ?? [] { entry.exercise = keeper }
                context.delete(extra)
                changed = true
            }
        }
        return changed
    }

    private static func mergeSavingsAccounts(in context: ModelContext) -> Bool {
        guard let all = try? context.fetch(FetchDescriptor<SavingsAccount>()) else { return false }
        var changed = false
        for (_, group) in Dictionary(grouping: all, by: { $0.name.lowercased() }) where group.count > 1 {
            // Prefer the copy the user has actually put money into.
            let ranked = group.sorted { ($0.balance, $0.allocationPerPaycheck) > ($1.balance, $1.allocationPerPaycheck) }
            for extra in ranked.dropFirst() {
                context.delete(extra)
                changed = true
            }
        }
        return changed
    }

    /// For single-instance settings objects: keep the best-scoring copy, delete the rest.
    private static func keepOne<T: PersistentModel>(_ type: T.Type, in context: ModelContext, score: (T) -> Int) -> Bool {
        guard let all = try? context.fetch(FetchDescriptor<T>()), all.count > 1 else { return false }
        let ranked = all.sorted { score($0) > score($1) }
        for extra in ranked.dropFirst() { context.delete(extra) }
        return true
    }
}
