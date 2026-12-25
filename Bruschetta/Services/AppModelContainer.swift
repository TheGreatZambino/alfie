import Foundation
import SwiftData

/// Single source of truth for the app's `ModelContainer`, shared by the main app and
/// by App Intents (which run in-process but outside the SwiftUI environment, so they
/// can't reach `.modelContainer(_:)`).
///
/// The store syncs through the user's private CloudKit database, so every device signed
/// into the same iCloud account sees the same data. Models must stay CloudKit-compatible:
/// defaults on every attribute, optional relationships with inverses, no `.unique`.
enum AppModelContainer {
    static let cloudKitContainerID = "iCloud.alfiebit.bruschetta"

    static let shared: ModelContainer = makeContainer()

    private static func makeContainer() -> ModelContainer {
        let schema = Schema(AppSchema.models)
        // CloudKit traps (uncatchably) when the process lacks the iCloud entitlement, as in the
        // unit-test host, so tests run local-only.
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let modelConfiguration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: isRunningTests ? .none : .private(cloudKitContainerID)
        )

        do {
            return try ModelContainer(
                for: schema,
                configurations: [modelConfiguration]
            )
        } catch {
            // CloudKit setup failed (e.g. schema rejected): run local-only against the same
            // store instead of failing. Only treat it as a store problem if that fails too.
            let localOnly = ModelConfiguration(
                    schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            if let local = try? ModelContainer(for: schema, configurations: [localOnly]) {
                return local
            }

            // Incompatible on-disk store (failed migration). Rather than crash on every launch,
            // move the old store aside (kept as a backup, never deleted) and start fresh; with
            // iCloud on, the data re-syncs down from CloudKit.
            moveStoreAside(at: modelConfiguration.url)

            if let retried = (try? ModelContainer(for: schema, configurations: [modelConfiguration]))
                ?? (try? ModelContainer(for: schema, configurations: [localOnly])) {
                return retried
            }
            fatalError("Could not create ModelContainer: \(error)")
        }
    }

    private static func moveStoreAside(at storeURL: URL) {
        let fileManager = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: storeURL.path + suffix)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            let backup = URL(fileURLWithPath: storeURL.path + suffix + ".backup-\(stamp)")
            try? fileManager.moveItem(at: source, to: backup)
        }
    }
}
