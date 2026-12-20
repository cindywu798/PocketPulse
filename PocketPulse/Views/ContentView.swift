import SwiftUI

enum MainTab: Int, CaseIterable {
    case pulse = 0
    case subscriptions = 1
    case budgets = 2
    case netWorth = 3
    case vault = 4
}

struct ContentView: View {
    @EnvironmentObject var store: FinanceStore
    @State private var selectedTab: MainTab = .pulse

    @State private var showAddTransaction = false
    @State private var showAddSubscription = false
    @State private var showCSVImport = false
    @State private var showRecurringScan = false
    @State private var selectedSubscription: SubscriptionItem? = nil

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                DashboardTabView(
                    onOpenAddTransaction: { showAddTransaction = true },
                    onOpenCSVImport: { showCSVImport = true },
                    onOpenRecurringScan: { showRecurringScan = true },
                    onJumpToSubscriptions: { selectedTab = .subscriptions },
                    onJumpToBudgets: { selectedTab = .budgets },
                    onSelectSubscription: { sub in selectedSubscription = sub }
                )
                .tabItem {
                    Label(store.t("Pulse", "概览"), systemImage: "waveform.path.ecg")
                }
                .tag(MainTab.pulse)

                SubscriptionsTabView(
                    onOpenAddSubscription: { showAddSubscription = true },
                    onOpenRecurringScan: { showRecurringScan = true },
                    onSelectSubscription: { sub in selectedSubscription = sub }
                )
                .tabItem {
                    Label(store.t("Recurring", "订阅"), systemImage: "repeat.circle.fill")
                }
                .tag(MainTab.subscriptions)

                BudgetsTabView(
                    onOpenAddTransaction: { showAddTransaction = true },
                    onOpenCSVImport: { showCSVImport = true }
                )
                .tabItem {
                    Label(store.t("Budgets", "预算"), systemImage: "chart.pie.fill")
                }
                .tag(MainTab.budgets)

                NetWorthTabView()
                    .tabItem {
                        Label(store.t("Net Worth", "净资产"), systemImage: "building.columns.fill")
                    }
                    .tag(MainTab.netWorth)

                SettingsTabView(
                    onOpenCSVImport: { showCSVImport = true },
                    onOpenRecurringScan: { showRecurringScan = true }
                )
                .tabItem {
                    Label(store.t("Vault", "隐私"), systemImage: "lock.shield.fill")
                }
                .tag(MainTab.vault)
            }
            .tint(PulseTheme.emerald)

            if let toast = store.toastMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(PulseTheme.emeraldBright)
                    Text(toast)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color(hex: "0F172A").opacity(0.94))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.2), radius: 12, x: 0, y: 6)
                .padding(.top, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(99)
            }
        }
        .sheet(isPresented: $showAddTransaction) {
            AddTransactionSheet().environmentObject(store)
        }
        .sheet(isPresented: $showAddSubscription) {
            AddSubscriptionSheet().environmentObject(store)
        }
        .sheet(isPresented: $showCSVImport) {
            CSVImportSheet().environmentObject(store)
        }
        .sheet(isPresented: $showRecurringScan) {
            RecurringScanSheet().environmentObject(store)
        }
        .sheet(item: $selectedSubscription) { sub in
            SubscriptionDetailSheet(subscription: sub).environmentObject(store)
        }
    }
}
