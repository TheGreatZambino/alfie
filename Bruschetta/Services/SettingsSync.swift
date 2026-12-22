import Foundation

/// Mirrors the user's preferences between `UserDefaults` and iCloud key-value storage so a
/// second device picks up tracked modules, layouts, goals and calculator inputs.
///
/// Device-specific values (app lock, sign-in state, reminder toggles, which depend on
/// per-device notification permission) are deliberately not synced.
final class SettingsSync {
    static let shared = SettingsSync()

    static let syncedKeys: [String] = [
        "hasCompletedOnboarding",
        "appearanceMode",
        TrackedModule.storageKey,
        TabLayout.storageKey,
        OverviewLayout.storageKey,
        RestTimerSound.storageKey,
        BookGoalKeys.yearly,
        BookGoalKeys.monthly,
        "bookSort", "recipeSort", "restaurantSort",
        TrainingProfile.sexKey, TrainingProfile.ageKey, TrainingProfile.heightFeetKey,
        TrainingProfile.heightInchesKey, TrainingProfile.weightKey,
        "calorieCalc.activityLevel", "calorieCalc.goal",
        "salaryCalc.cadence", "salaryCalc.current", "salaryCalc.filing", "salaryCalc.hsa",
        "salaryCalc.insurance", "salaryCalc.matchCap", "salaryCalc.matchRate", "salaryCalc.new",
        "salaryCalc.roth", "salaryCalc.state", "salaryCalc.trad"
    ]

    private let defaults = UserDefaults.standard
    private let cloud = NSUbiquitousKeyValueStore.default
    private var started = false
    private var applyingRemote = false

    /// Call once at launch.
    func start() {
        guard !started else { return }
        started = true

        NotificationCenter.default.addObserver(
            self, selector: #selector(cloudDidChange(_:)),
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(defaultsDidChange),
            name: UserDefaults.didChangeNotification, object: nil
        )

        cloud.synchronize()
        // Reconcile at launch: iCloud wins where it has a value, otherwise push the local one up.
        for key in Self.syncedKeys {
            if let remote = cloud.object(forKey: key) {
                applyRemote(remote, for: key)
            } else if let local = defaults.object(forKey: key) {
                cloud.set(local, forKey: key)
            }
        }
    }

    /// Removes synced values from iCloud (used when the user wipes their data).
    func clearCloudValues() {
        for key in Self.syncedKeys { cloud.removeObject(forKey: key) }
        cloud.synchronize()
    }

    @objc private func cloudDidChange(_ note: Notification) {
        let changed = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? Self.syncedKeys
        for key in changed where Self.syncedKeys.contains(key) {
            if let remote = cloud.object(forKey: key) {
                applyRemote(remote, for: key)
            } else if defaults.object(forKey: key) != nil {
                applyingRemote = true
                defaults.removeObject(forKey: key)
                applyingRemote = false
            }
        }
    }

    @objc private func defaultsDidChange() {
        guard !applyingRemote else { return }
        var pushed = false
        for key in Self.syncedKeys {
            guard let local = defaults.object(forKey: key) else {
                if cloud.object(forKey: key) != nil { cloud.removeObject(forKey: key); pushed = true }
                continue
            }
            if !Self.equal(local, cloud.object(forKey: key)) {
                cloud.set(local, forKey: key)
                pushed = true
            }
        }
        if pushed { cloud.synchronize() }
    }

    private func applyRemote(_ value: Any, for key: String) {
        guard !Self.equal(defaults.object(forKey: key), value) else { return }
        applyingRemote = true
        defaults.set(value, forKey: key)
        applyingRemote = false
    }

    private static func equal(_ a: Any?, _ b: Any?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (a?, b?): return (a as AnyObject).isEqual(b)
        default: return false
        }
    }
}
