import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case overview
    case finances
    case workouts
    case nutrition
    /// Routing only: Retirement lives on the Finances tab, so this opens Finances on its Retirement screen.
    case retirement
    case books
    case restaurants
    case more
    /// Mac only: file import screen.
    case importData

    var pillarColor: Color {
        switch self {
        case .overview: return .ink
        case .finances: return .money
        case .workouts: return .training
        case .nutrition: return .food
        case .retirement: return .retirement
        case .books: return .books
        case .restaurants: return .restaurants
        case .more, .importData: return .ink
        }
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var incomes: [Income]
    @Query private var categories: [Category]
    @Query private var exercises: [Exercise]
    @Query private var nutritionGoals: [NutritionGoals]
    @Query private var workoutGoals: [WorkoutGoals]
    @Query private var savingsAccounts: [SavingsAccount]
    @Query private var retirementAccounts: [RetirementAccount]
    @Query private var bills: [Bill]
    @Query private var transactions: [Transaction]

    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false
    @AppStorage(TrackedModule.storageKey) private var trackedModulesRaw = TrackedModule.defaultRawValue
    @AppStorage(TabLayout.storageKey) private var pinnedTabsRaw = ""
    @AppStorage(OverviewLayout.storageKey) private var overviewLayoutRaw = ""
    @State private var showOnboarding = false
    /// A tracked module that isn't pinned as a tab, shown full screen from its Overview card.
    @State private var presentedModule: TrackedModule?
    @State private var selectedTab: AppTab = .overview
    @State private var financeSection: FinanceSection = .finances

    private var trackedModules: Set<TrackedModule> { TrackedModule.set(fromRawValue: trackedModulesRaw) }
    /// On the Mac every tracked module gets its own sidebar entry, so nothing lands in "More".
    private var pinnedModules: [TrackedModule] {
        MacApp.isMac ? TrackedModule.allCases.filter(trackedModules.contains) : TabLayout.pinned(stored: pinnedTabsRaw, modules: trackedModules)
    }
    private var moreModules: [TrackedModule] {
        MacApp.isMac ? [] : TabLayout.more(pinned: pinnedModules, modules: trackedModules)
    }

    /// The color for the selected tab; Retirement gets its own while it is showing on the Finances tab.
    private var activeColor: Color {
        selectedTab == .finances && financeSection == .retirement && trackedModules.contains(.retirement)
            ? .retirement : selectedTab.pillarColor
    }

    /// Lets Overview cards keep assigning `selectedTab`; a module without a tab opens full screen instead.
    private var routedTab: Binding<AppTab> {
        Binding(get: { selectedTab }, set: { open($0) })
    }

    var body: some View {
        Group {
            if !authManager.isSignedIn {
                LoginView()
            } else {
                ZStack {
                    TabView(selection: $selectedTab) {
                        Tab("Overview", systemImage: selectedTab == .overview ? "house.fill" : "house", value: AppTab.overview) {
                            OverviewView(selectedTab: routedTab, trackedModules: trackedModules)
                                .activeWorkoutBar()
                        }

                        ForEach(pinnedModules) { module in
                            Tab(module.displayName, systemImage: tabIcon(for: module), value: module.tab) {
                                moduleView(module)
                            }
                        }

                        ForEach(moreModules.isEmpty ? [] : [AppTab.more], id: \.self) { _ in
                            Tab("More", systemImage: "ellipsis.circle", value: AppTab.more) {
                                MoreView(
                                    modules: moreModules,
                                    financesIncludesRetirement: trackedModules.contains(.retirement)
                                ) { module in
                                    if module == .finance { financeSection = .finances }
                                    presentedModule = module
                                }
                                .activeWorkoutBar()
                            }
                        }

                        #if targetEnvironment(macCatalyst)
                        Tab("Import", systemImage: "square.and.arrow.down", value: AppTab.importData) {
                            MacImportView()
                        }
                        #endif
                    }
                    #if targetEnvironment(macCatalyst)
                    .tabViewStyle(.sidebarAdaptable)
                    .onAppear { MacApp.configureWindows() }
                    .onReceive(NotificationCenter.default.publisher(for: MacApp.showImportNotification)) { _ in
                        selectedTab = .importData
                    }
                    #endif
                    .tint(activeColor)
                    .activeWorkoutCover()
                    .onAppear { applyTabBarAppearance(for: activeColor) }
                    .onChange(of: activeColor) { _, newColor in applyTabBarAppearance(for: newColor) }
                    .onChange(of: trackedModulesRaw) { _, _ in returnToOverviewIfHidden() }
                    .onChange(of: pinnedTabsRaw) { _, _ in returnToOverviewIfHidden() }
                    .sheet(isPresented: $showOnboarding, onDismiss: {
                        hasCompletedOnboarding = true
                        // End of onboarding: ask for Health access only if they opted into a Health-backed module.
                        Task { await requestHealthAccessIfNeeded() }
                    }) {
                        OnboardingView()
                    }
                    .task {
                        // Hold seeding until iCloud has had a chance to deliver existing data,
                        // so a second device doesn't create duplicate defaults.
                        await SyncCoordinator.waitForInitialSync(context: modelContext)
                        seedCategoriesIfNeeded()
                        seedExercisesIfNeeded()
                        seedNutritionGoalsIfNeeded()
                        seedWorkoutGoalsIfNeeded()
                        seedSavingsAccountsIfNeeded()
                        ActiveWorkoutSession.shared.restoreIfNeeded()
                        SavingsReconciler.reconcile(income: incomes.first, bills: bills, transactions: transactions, savingsAccounts: savingsAccounts, context: modelContext)
                        SyncCoordinator.startMonitoring()
                        // Re-read: onboarding state may have just arrived from iCloud.
                        if !UserDefaults.standard.bool(forKey: "hasCompletedOnboarding") {
                            showOnboarding = true
                        }
                        // Returning users only; new users are asked when onboarding ends.
                        if hasCompletedOnboarding { await requestHealthAccessIfNeeded() }
                        await NotificationManager.shared.syncEnabledReminders()
                    }
                    .disabled(!authManager.isUnlocked)

                    if !authManager.isUnlocked {
                        LockView()
                            .background(Color(.systemBackground))
                            .transition(.opacity)
                    }
                }
                    .fullScreenCover(item: $presentedModule) { module in
                        moduleView(module)
                            .safeAreaInset(edge: .bottom) {
                                Button { presentedModule = nil } label: {
                                    Label("Back", systemImage: "chevron.down")
                                        .font(.system(size: 15, weight: .semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(module.pillarColor)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 8)
                            }
                    }
            }
        }
        // On the outer Group so a tap that cold-launches the app is kept while signed out or locked.
        .onOpenURL { openWidgetLink($0) }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                ActiveWorkoutSession.shared.persistNow()
                authManager.lock()
            } else if newPhase == .active {
                HealthKitManager.shared.notifyForegrounded()
            }
        }
    }

    /// Health data only backs Nutrition and Workouts, so don't prompt unless one is tracked.
    private func requestHealthAccessIfNeeded() async {
        guard !MacApp.isMac else { return } // no HealthKit on the Mac
        guard trackedModules.contains(.nutrition) || trackedModules.contains(.workouts) else { return }
        await HealthKitManager.shared.requestAuthorizationAndFetch()
    }

    private func openWidgetLink(_ url: URL) {
        guard let destination = WidgetDestination(url: url) else { return }
        if destination == .activeWorkout {
            if ActiveWorkoutSession.shared.isActive {
                ActiveWorkoutSession.shared.expand()
                return
            }
            open(.workouts)
            return
        }
        let tab: AppTab = switch destination {
        case .overview: .overview
        case .finances: .finances
        case .workouts: .workouts
        case .nutrition: .nutrition
        case .books: .books
        case .activeWorkout: .workouts
        }
        open(tab)
    }

    /// Switches to the tab if it is pinned; otherwise shows the module full screen.
    private func open(_ tab: AppTab) {
        // Retirement is a screen on the Finances tab, so pick the section before routing.
        let wantsRetirement = tab == .retirement
        let tab: AppTab = wantsRetirement ? .finances : tab
        if tab == .finances, trackedModules.contains(.finance) || wantsRetirement {
            financeSection = wantsRetirement ? .retirement : .finances
        }
        if isTabVisible(tab) {
            selectedTab = tab
        } else if let module = TrackedModule.allCases.first(where: { $0.tab == tab }), trackedModules.contains(module) {
            presentedModule = module
        } else {
            selectedTab = .overview
        }
    }

    private func returnToOverviewIfHidden() {
        if selectedTab != .overview && !isTabVisible(selectedTab) {
            selectedTab = .overview
        }
    }

    @ViewBuilder
    private func moduleView(_ module: TrackedModule) -> some View {
        moduleContent(module).macReadableWidth()
    }

    @ViewBuilder
    private func moduleContent(_ module: TrackedModule) -> some View {
        switch module {
        case .finance, .retirement: FinancesTabView(trackedModules: trackedModules, section: $financeSection).activeWorkoutBar()
        case .workouts: WorkoutView().activeWorkoutBar()
        case .nutrition: NutritionView().activeWorkoutBar()
        case .books: PlusGate(title: "Books", icon: "books.vertical.fill") { BooksView() }.activeWorkoutBar()
        case .restaurants: PlusGate(title: "Restaurants", icon: "fork.knife") { RestaurantsView() }.activeWorkoutBar()
        }
    }

    private func tabIcon(for module: TrackedModule) -> String {
        guard module == .finance else { return module.icon }
        return selectedTab == .finances ? "wallet.bifold.fill" : "wallet.bifold"
    }

    private func isTabVisible(_ tab: AppTab) -> Bool {
        tab == .overview || tab == .importData || (tab == .more && !moreModules.isEmpty) || pinnedModules.contains { $0.tab == tab }
    }

    /// Live count from the store; the `@Query` arrays above can be stale inside a long-running task.
    private func fetchCount<T: PersistentModel>(_ type: T.Type) -> Int {
        (try? modelContext.fetchCount(FetchDescriptor<T>())) ?? 0
    }

    private func seedCategoriesIfNeeded() {
        guard fetchCount(Category.self) == 0 else { return }
        var sortOrder = 0
        for seed in Category.defaultCategories {
            let category = Category(name: seed.name, icon: seed.icon, colorHex: seed.colorHex, sortOrder: sortOrder)
            modelContext.insert(category)
            sortOrder += 1
        }
        try? modelContext.save()
    }

    private func seedExercisesIfNeeded() {
        let currentExercises = (try? modelContext.fetch(FetchDescriptor<Exercise>())) ?? []
        var existingNames = Set(currentExercises.map { $0.name })
        var didChange = false
        // Rename previously seeded exercises in place so logged history and templates follow.
        for exercise in currentExercises where !exercise.isCustom {
            guard let newName = Exercise.renamedExercises[exercise.name],
                  !existingNames.contains(newName) else { continue }
            existingNames.remove(exercise.name)
            exercise.name = newName
            existingNames.insert(newName)
            didChange = true
        }
        for seed in Exercise.starterExercises where !existingNames.contains(seed.name) {
            modelContext.insert(Exercise(name: seed.name, muscleGroup: seed.muscleGroup))
            existingNames.insert(seed.name)
            didChange = true
        }
        guard didChange else { return }
        try? modelContext.save()
    }

    private func seedNutritionGoalsIfNeeded() {
        guard fetchCount(NutritionGoals.self) == 0 else { return }
        modelContext.insert(NutritionGoals())
        try? modelContext.save()
    }

    private func seedWorkoutGoalsIfNeeded() {
        guard fetchCount(WorkoutGoals.self) == 0 else { return }
        modelContext.insert(WorkoutGoals())
        try? modelContext.save()
    }

    private func seedSavingsAccountsIfNeeded() {
        migrateInvestmentsAccountIfNeeded()
        guard fetchCount(SavingsAccount.self) == 0 else { return }
        modelContext.insert(SavingsAccount(name: "Savings"))
        try? modelContext.save()
    }

    /// Investments used to be a second savings account. Invested money now lives in the
    /// retirement/investment accounts so it is only entered once. If those accounts already exist,
    /// the old balance is a duplicate and is dropped; otherwise it becomes a brokerage account.
    private func migrateInvestmentsAccountIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: "didMergeInvestmentsAccount") else { return }
        UserDefaults.standard.set(true, forKey: "didMergeInvestmentsAccount")
        for old in savingsAccounts where old.name == "Investments" {
            if retirementAccounts.isEmpty, old.balance > 0 || old.allocationPerPaycheck > 0 {
                let cadence = incomes.first?.cadence ?? .biweekly
                let brokerage = RetirementAccount(name: "Investments", type: .brokerage, balance: old.balance)
                brokerage.monthlyEmployeeContribution = old.allocationPerPaycheck * cadence.periodsPerMonth
                modelContext.insert(brokerage)
            }
            modelContext.delete(old)
        }
        try? modelContext.save()
    }

    /// Paints the tab bar's selection pill in the current tab's pillar color and gives it a
    /// paper background with a hairline top border, per the design tokens.
    private func applyTabBarAppearance(for color: Color) {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(Color.paper).withAlphaComponent(0.92)
        appearance.shadowColor = UIColor(Color(red: 35 / 255, green: 33 / 255, blue: 30 / 255).opacity(0.07))
        appearance.stackedLayoutAppearance.selected.iconColor = UIColor(color)
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [
            .foregroundColor: UIColor(color),
            .font: UIFont.systemFont(ofSize: 10, weight: .semibold)
        ]
        appearance.stackedLayoutAppearance.normal.iconColor = UIColor(Color.inkTertiary)
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [
            .foregroundColor: UIColor(Color.inkTertiary),
            .font: UIFont.systemFont(ofSize: 10, weight: .medium)
        ]
        appearance.selectionIndicatorTintColor = UIColor(color).withAlphaComponent(0.12)
        appearance.selectionIndicatorImage = capsuleIndicatorImage()

        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    private func capsuleIndicatorImage() -> UIImage {
        let size = CGSize(width: 52, height: 30)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            let rect = CGRect(origin: .zero, size: size)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 15)
            UIColor.white.setFill()
            path.fill()
        }.withRenderingMode(.alwaysTemplate)
    }
}

#Preview {
    ContentView()
        .environmentObject(AuthManager())
        .modelContainer(for: [
            Income.self, Category.self, Bill.self, Transaction.self, SavingsAccount.self, RetirementAccount.self, RetirementPlan.self, PlanPerson.self,
            Exercise.self, WorkoutTemplate.self, TemplateExerciseEntry.self, TemplateSetEntry.self,
            WorkoutSession.self, LoggedSet.self, WorkoutGoals.self, RecoveryEntry.self,
            FoodItem.self, NutritionEntry.self, NutritionGoals.self,
            Book.self, BookRead.self, ReadingSession.self, BookList.self
        ], inMemory: true)
}
