import Foundation
import SwiftUI

@MainActor
final class FinanceStore: ObservableObject {
    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Keys.language) }
    }
    @Published var currency: CurrencyCode {
        didSet { UserDefaults.standard.set(currency.rawValue, forKey: Keys.currency) }
    }
    @Published var appearanceMode: AppearanceMode {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: Keys.appearance) }
    }
    @Published var hapticsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(hapticsEnabled, forKey: Keys.haptics)
            HapticsManager.shared.isEnabled = hapticsEnabled
        }
    }
    @Published var remindersEnabled: Bool {
        didSet {
            UserDefaults.standard.set(remindersEnabled, forKey: Keys.reminders)
            resyncReminders()
        }
    }

    @Published var subscriptions: [SubscriptionItem] = []
    @Published var transactions: [TransactionItem] = []
    @Published var budgets: [BudgetCategoryLimit] = []
    @Published var accounts: [FinancialAccount] = []
    @Published var goals: [SavingsGoal] = []
    @Published var negotiations: [NegotiationPlaybookItem] = []
    @Published var netWorthHistory: [NetWorthSnapshot] = []

    @Published var toastMessage: String?

    private enum Keys {
        static let language = "pp.language"
        static let currency = "pp.currency"
        static let appearance = "pp.appearance"
        static let haptics = "pp.haptics"
        static let reminders = "pp.reminders"
    }

    private var vaultFileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return docs.appendingPathComponent("pocketpulse_vault_v1.json")
    }

    init() {
        let savedLang = UserDefaults.standard.string(forKey: Keys.language).flatMap(AppLanguage.init(rawValue:))
        let systemIsZh = Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") ?? false
        self.language = savedLang ?? (systemIsZh ? .zh : .en)

        let savedCurrency = UserDefaults.standard.string(forKey: Keys.currency).flatMap(CurrencyCode.init(rawValue:))
        self.currency = savedCurrency ?? .usd

        let savedAppearance = UserDefaults.standard.string(forKey: Keys.appearance).flatMap(AppearanceMode.init(rawValue:))
        self.appearanceMode = savedAppearance ?? .system

        let savedHaptics = UserDefaults.standard.object(forKey: Keys.haptics) as? Bool ?? true
        self.hapticsEnabled = savedHaptics
        HapticsManager.shared.isEnabled = savedHaptics

        self.remindersEnabled = UserDefaults.standard.object(forKey: Keys.reminders) as? Bool ?? false

        if !loadVault() {
            loadRealisticDemoData(persist: true)
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    // MARK: - Toast Feedback

    func showToast(_ message: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            await MainActor.run {
                if self.toastMessage == message {
                    withAnimation(.easeOut(duration: 0.25)) {
                        self.toastMessage = nil
                    }
                }
            }
        }
    }

    // MARK: - Currency / Localization Helpers

    func t(_ en: String, _ zh: String) -> String {
        L10n.t(en, zh, language)
    }

    func formatMoney(_ canonicalUSD: Double, decimals: Int = 2, signed: Bool = false) -> String {
        L10n.money(canonicalUSD, currency: currency, decimals: decimals, signed: signed)
    }

    func formatCompact(_ canonicalUSD: Double) -> String {
        L10n.compactMoney(canonicalUSD, currency: currency, lang: language)
    }

    func toggleLanguage() {
        HapticsManager.shared.selection()
        language = (language == .en) ? .zh : .en
    }

    func toggleCurrency() {
        HapticsManager.shared.selection()
        currency = (currency == .usd) ? .cny : .usd
    }

    // MARK: - Analytics & Computed Metrics

    var activeSubscriptions: [SubscriptionItem] {
        subscriptions
            .filter { $0.status != .canceled }
            .sorted { $0.nextBillingDate < $1.nextBillingDate }
    }

    var canceledSubscriptions: [SubscriptionItem] {
        subscriptions
            .filter { $0.status == .canceled }
            .sorted { ($0.canceledDate ?? .distantPast) > ($1.canceledDate ?? .distantPast) }
    }

    var monthlyRecurringTotal: Double {
        activeSubscriptions.reduce(0) { $0 + $1.monthlyCost }
    }

    var annualRecurringTotal: Double {
        monthlyRecurringTotal * 12.0
    }

    var annualizedSavingsFromCanceled: Double {
        canceledSubscriptions.reduce(0) { $0 + $1.annualCost }
    }

    var negotiatedAnnualSavings: Double {
        negotiations.reduce(0) { $0 + ($1.achievedMonthlySavings * 12.0) }
    }

    var totalAnnualSavingsClaimed: Double {
        annualizedSavingsFromCanceled + negotiatedAnnualSavings
    }

    var flaggedSubscriptions: [SubscriptionItem] {
        activeSubscriptions.filter { $0.status == .reviewNeeded || $0.status == .trialEnding || $0.hasPriceHike }
    }

    var potentialMonthlySavings: Double {
        let subPotential = activeSubscriptions
            .filter { $0.status == .reviewNeeded || $0.status == .trialEnding }
            .reduce(0) { $0 + $1.monthlyCost }
        let negPotential = negotiations
            .filter { $0.status != .saved }
            .reduce(0) { $0 + $1.estimatedMonthlySavings }
        return subPotential + negPotential
    }

    func upcomingBills(withinDays days: Int = 14) -> [SubscriptionItem] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let end = cal.date(byAdding: .day, value: days, to: start) ?? Date()
        return activeSubscriptions.filter { $0.nextBillingDate >= start && $0.nextBillingDate <= end }
    }

    var currentMonthTransactions: [TransactionItem] {
        let cal = Calendar.current
        let now = Date()
        return transactions.filter { cal.isDate($0.date, equalTo: now, toGranularity: .month) }
    }

    var previousMonthTransactions: [TransactionItem] {
        let cal = Calendar.current
        guard let prev = cal.date(byAdding: .month, value: -1, to: Date()) else { return [] }
        return transactions.filter { cal.isDate($0.date, equalTo: prev, toGranularity: .month) }
    }

    var monthlySpend: Double {
        currentMonthTransactions.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
    }

    var previousMonthSpendToDate: Double {
        let cal = Calendar.current
        let todayDay = cal.component(.day, from: Date())
        return previousMonthTransactions
            .filter { $0.type == .expense && cal.component(.day, from: $0.date) <= todayDay }
            .reduce(0) { $0 + $1.amount }
    }

    var monthlyIncome: Double {
        currentMonthTransactions.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
    }

    var remainingUpcomingBillsThisMonth: Double {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return activeSubscriptions
            .filter {
                cal.isDate($0.nextBillingDate, equalTo: today, toGranularity: .month)
                && $0.nextBillingDate >= today
            }
            .reduce(0) { $0 + $1.amount }
    }

    /// Signature Rocket Money "Safe to Spend" metric: checking cash minus upcoming bills & remaining budgeted obligations.
    var safeToSpend: Double {
        let liquidCash = accounts.filter { $0.kind == .checking }.reduce(0) { $0 + $1.balance }
        if liquidCash > 0 {
            return max(liquidCash - remainingUpcomingBillsThisMonth - creditCardBalanceDue, 0)
        }
        return max(monthlyIncome - monthlySpend - remainingUpcomingBillsThisMonth, 0)
    }

    var creditCardBalanceDue: Double {
        accounts.filter { $0.kind == .creditCard }.reduce(0) { $0 + $1.balance }
    }

    var savingsRatePercent: Double {
        guard monthlyIncome > 0 else { return 0 }
        return max(min(((monthlyIncome - monthlySpend) / monthlyIncome) * 100.0, 99), -99)
    }

    var totalBudgetLimit: Double {
        budgets.reduce(0) { $0 + $1.monthlyLimit }
    }

    func spentInCurrentMonth(for category: SpendCategory) -> Double {
        currentMonthTransactions
            .filter { $0.type == .expense && $0.category == category }
            .reduce(0) { $0 + $1.amount }
    }

    var totalBudgetedSpent: Double {
        budgets.reduce(0) { $0 + spentInCurrentMonth(for: $1.category) }
    }

    var daysRemainingInMonth: Int {
        let cal = Calendar.current
        let now = Date()
        let range = cal.range(of: .day, in: .month, for: now) ?? 1..<31
        let today = cal.component(.day, from: now)
        return max(range.count - today + 1, 1)
    }

    var dailyBudgetAllowance: Double {
        max(totalBudgetLimit - totalBudgetedSpent, 0) / Double(daysRemainingInMonth)
    }

    var categoryBreakdown: [CategorySpendSlice] {
        var totals: [SpendCategory: Double] = [:]
        for tx in currentMonthTransactions where tx.type == .expense {
            totals[tx.category, default: 0] += tx.amount
        }
        let grandTotal = totals.values.reduce(0, +)
        guard grandTotal > 0 else { return [] }
        return totals
            .map { CategorySpendSlice(category: $0.key, amount: $0.value, percentage: $0.value / grandTotal) }
            .sorted { $0.amount > $1.amount }
    }

    var spendingPaceSeries: [CumulativeSpendPoint] {
        let cal = Calendar.current
        let now = Date()
        let todayDay = max(cal.component(.day, from: now), 1)
        let daysInMonth = (cal.range(of: .day, in: .month, for: now)?.count) ?? 30

        var curByDay = Array(repeating: 0.0, count: daysInMonth + 1)
        var prevByDay = Array(repeating: 0.0, count: daysInMonth + 1)

        for tx in currentMonthTransactions where tx.type == .expense {
            let d = min(max(cal.component(.day, from: tx.date), 1), daysInMonth)
            curByDay[d] += tx.amount
        }
        for tx in previousMonthTransactions where tx.type == .expense {
            let d = min(max(cal.component(.day, from: tx.date), 1), daysInMonth)
            prevByDay[d] += tx.amount
        }

        var points: [CumulativeSpendPoint] = []
        var curRunning = 0.0
        var prevRunning = 0.0
        for d in 1...daysInMonth {
            prevRunning += prevByDay[d]
            if d <= todayDay {
                curRunning += curByDay[d]
                points.append(CumulativeSpendPoint(day: d, currentMonthTotal: curRunning, previousMonthTotal: prevRunning))
            } else {
                points.append(CumulativeSpendPoint(day: d, currentMonthTotal: nil, previousMonthTotal: prevRunning))
            }
        }
        return points
    }

    var totalAssets: Double {
        accounts.filter { !$0.kind.isLiability }.reduce(0) { $0 + $1.balance }
    }

    var totalLiabilities: Double {
        accounts.filter { $0.kind.isLiability }.reduce(0) { $0 + $1.balance }
    }

    var netWorth: Double {
        totalAssets - totalLiabilities
    }

    var detectedRecurringCandidates: [DetectedRecurringCandidate] {
        RecurringDetectorEngine.detect(in: transactions, existingSubscriptions: subscriptions)
    }

    var untrackedDetectedCount: Int {
        detectedRecurringCandidates.filter { !$0.alreadyTracked }.count
    }

    // MARK: - Mutations

    func addTransaction(_ tx: TransactionItem) {
        transactions.insert(tx, at: 0)
        transactions.sort { $0.date > $1.date }
        saveVault()
        HapticsManager.shared.success()
        showToast(t("Transaction logged", "已记录账单"))
    }

    func deleteTransaction(_ id: UUID) {
        transactions.removeAll { $0.id == id }
        saveVault()
        HapticsManager.shared.light()
    }

    func importTransactions(_ incoming: [TransactionItem]) -> Int {
        guard !incoming.isEmpty else { return 0 }
        let existingKeys = Set(transactions.map {
            "\(Int($0.date.timeIntervalSince1970 / 86400))|\($0.merchant.lowercased())|\(Int(($0.amount * 100).rounded()))"
        })
        let unique = incoming.filter { tx in
            let k = "\(Int(tx.date.timeIntervalSince1970 / 86400))|\(tx.merchant.lowercased())|\(Int((tx.amount * 100).rounded()))"
            return !existingKeys.contains(k)
        }
        transactions.append(contentsOf: unique)
        transactions.sort { $0.date > $1.date }
        saveVault()
        HapticsManager.shared.success()
        showToast(t("Imported \(unique.count) transactions", "成功导入 \(unique.count) 笔账单"))
        return unique.count
    }

    func addSubscription(_ sub: SubscriptionItem) {
        subscriptions.append(sub)
        saveVault()
        resyncReminders()
        HapticsManager.shared.success()
        showToast(t("Added to Subscription Radar", "已加入订阅雷达"))
    }

    func addDetectedCandidate(_ candidate: DetectedRecurringCandidate) {
        let sub = SubscriptionItem(
            name: candidate.merchant,
            category: candidate.suggestedCategory,
            amount: candidate.estimatedAmount,
            cycle: candidate.detectedCycle,
            nextBillingDate: candidate.nextEstimatedDate,
            status: .active,
            previousAmount: nil,
            iconSymbol: candidate.suggestedCategory.icon,
            brandColorHex: candidate.suggestedCategory.colorHex,
            cancellationURL: nil,
            cancellationStepsEN: "Open your account billing page for \(candidate.merchant), select Manage Subscription, and turn off Auto-Renew before \(L10n.shortDate(candidate.nextEstimatedDate, lang: .en)).",
            cancellationStepsZH: "打开 \(candidate.merchant) 账户的账单与订阅页面，进入「管理订阅」，并在 \(L10n.shortDate(candidate.nextEstimatedDate, lang: .zh)) 前关闭自动续费。",
            notes: t("Auto-detected from transaction history", "由本地智能引擎从账单流水自动侦测"),
            reminderDaysBefore: 3,
            isAutoDetected: true,
            canceledDate: nil
        )
        addSubscription(sub)
    }

    func updateSubscription(_ updated: SubscriptionItem) {
        guard let idx = subscriptions.firstIndex(where: { $0.id == updated.id }) else { return }
        subscriptions[idx] = updated
        saveVault()
        resyncReminders()
    }

    func cancelSubscription(_ id: UUID) {
        guard let idx = subscriptions.firstIndex(where: { $0.id == id }) else { return }
        subscriptions[idx].status = .canceled
        subscriptions[idx].canceledDate = Date()
        let savedYr = formatMoney(subscriptions[idx].annualCost, decimals: 0)
        saveVault()
        resyncReminders()
        HapticsManager.shared.success()
        showToast(t("Canceled! Saving \(savedYr)/yr", "已取消！预计每年省 \(savedYr)"))
    }

    func reactivateSubscription(_ id: UUID) {
        guard let idx = subscriptions.firstIndex(where: { $0.id == id }) else { return }
        subscriptions[idx].status = .active
        subscriptions[idx].canceledDate = nil
        saveVault()
        resyncReminders()
        HapticsManager.shared.light()
    }

    func deleteSubscription(_ id: UUID) {
        subscriptions.removeAll { $0.id == id }
        saveVault()
        resyncReminders()
        HapticsManager.shared.light()
    }

    func updateBudgetLimit(for category: SpendCategory, newLimit: Double) {
        let clamped = max(newLimit, 10)
        if let idx = budgets.firstIndex(where: { $0.category == category }) {
            budgets[idx].monthlyLimit = clamped
        } else {
            budgets.append(BudgetCategoryLimit(category: category, monthlyLimit: clamped))
        }
        saveVault()
        HapticsManager.shared.selection()
    }

    func addAccount(_ account: FinancialAccount) {
        accounts.append(account)
        syncLatestNetWorthPoint()
        saveVault()
        HapticsManager.shared.success()
        showToast(t("Account added", "账户已添加"))
    }

    func updateAccountBalance(_ id: UUID, newBalance: Double) {
        guard let idx = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[idx].balance = max(newBalance, 0)
        syncLatestNetWorthPoint()
        saveVault()
        HapticsManager.shared.selection()
    }

    func deleteAccount(_ id: UUID) {
        accounts.removeAll { $0.id == id }
        syncLatestNetWorthPoint()
        saveVault()
    }

    func addGoal(_ goal: SavingsGoal) {
        goals.append(goal)
        saveVault()
        HapticsManager.shared.success()
        showToast(t("Savings goal created", "储蓄目标已创建"))
    }

    func depositToGoal(_ id: UUID, canonicalAmount: Double) {
        guard let idx = goals.firstIndex(where: { $0.id == id }) else { return }
        goals[idx].currentAmount += max(canonicalAmount, 0)
        saveVault()
        HapticsManager.shared.success()
        showToast(t("Added \(formatMoney(canonicalAmount, decimals: 0)) to goal!", "已存入 \(formatMoney(canonicalAmount, decimals: 0))！"))
    }

    func deleteGoal(_ id: UUID) {
        goals.removeAll { $0.id == id }
        saveVault()
    }

    func updateNegotiation(_ item: NegotiationPlaybookItem) {
        guard let idx = negotiations.firstIndex(where: { $0.id == item.id }) else { return }
        negotiations[idx] = item
        saveVault()
        if item.status == .saved {
            HapticsManager.shared.success()
            showToast(t("Saved \(formatMoney(item.achievedMonthlySavings * 12, decimals: 0))/yr!", "成功砍价！年省 \(formatMoney(item.achievedMonthlySavings * 12, decimals: 0))"))
        }
    }

    private func syncLatestNetWorthPoint() {
        if !netWorthHistory.isEmpty {
            netWorthHistory[netWorthHistory.count - 1].netWorth = netWorth
        }
    }

    func resyncReminders() {
        NotificationManager.shared.syncReminders(
            for: subscriptions,
            enabled: remindersEnabled,
            lang: language,
            currency: currency
        )
    }

    // MARK: - Data Export

    func exportTransactionsCSV() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        var lines = ["Date,Merchant,Category,Type,Amount(\(currency.rawValue.uppercased())),Recurring,Note"]
        for tx in transactions.sorted(by: { $0.date > $1.date }) {
            let amt = String(format: "%.2f", currency.fromCanonical(tx.amount))
            let signedAmt = tx.type == .expense ? "-\(amt)" : amt
            let safeMerchant = tx.merchant.replacingOccurrences(of: "\"", with: "\"\"")
            let safeNote = tx.note.replacingOccurrences(of: "\"", with: "\"\"")
            lines.append("\(df.string(from: tx.date)),\"\(safeMerchant)\",\(tx.category.rawValue),\(tx.type.rawValue),\(signedAmt),\(tx.isRecurring),\"\(safeNote)\"")
        }
        return lines.joined(separator: "\n")
    }

    func exportVaultJSON() -> String {
        let vault = PocketPulseVault(
            subscriptions: subscriptions,
            transactions: transactions,
            budgets: budgets,
            accounts: accounts,
            goals: goals,
            negotiations: negotiations,
            netWorthHistory: netWorthHistory
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(vault), let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    // MARK: - Persistence & Reset

    private func saveVault() {
        let vault = PocketPulseVault(
            subscriptions: subscriptions,
            transactions: transactions,
            budgets: budgets,
            accounts: accounts,
            goals: goals,
            negotiations: negotiations,
            netWorthHistory: netWorthHistory
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(vault) {
            try? data.write(to: vaultFileURL, options: [.atomic])
        }
    }

    private func loadVault() -> Bool {
        guard let data = try? Data(contentsOf: vaultFileURL) else { return false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let vault = try? decoder.decode(PocketPulseVault.self, from: data) else { return false }
        self.subscriptions = vault.subscriptions
        self.transactions = vault.transactions
        self.budgets = vault.budgets
        self.accounts = vault.accounts
        self.goals = vault.goals
        self.negotiations = vault.negotiations
        self.netWorthHistory = vault.netWorthHistory
        return true
    }

    func clearAllData() {
        subscriptions = []
        transactions = []
        budgets = [
            BudgetCategoryLimit(category: .dining, monthlyLimit: 400),
            BudgetCategoryLimit(category: .groceries, monthlyLimit: 550),
            BudgetCategoryLimit(category: .shopping, monthlyLimit: 300),
            BudgetCategoryLimit(category: .transport, monthlyLimit: 200),
            BudgetCategoryLimit(category: .streaming, monthlyLimit: 80)
        ]
        accounts = []
        goals = []
        negotiations = Self.defaultNegotiationPlaybooks()
        netWorthHistory = [
            NetWorthSnapshot(monthLabelEN: "Now", monthLabelZH: "本月", netWorth: 0)
        ]
        saveVault()
        resyncReminders()
        HapticsManager.shared.warning()
        showToast(t("Vault cleared — ready for your data", "已清空数据，可随时导入或记账"))
    }

    func loadRealisticDemoData(persist: Bool = true) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func daysFromNow(_ d: Int) -> Date {
            cal.date(byAdding: .day, value: d, to: today) ?? today
        }

        // Accounts
        let checking = FinancialAccount(name: "Everyday Checking", institution: "Chase", lastFour: "4821", kind: .checking, balance: 5420, apr: 0.01, colorHex: "2563EB")
        let hysa = FinancialAccount(name: "High-Yield Reserve", institution: "Marcus", lastFour: "9104", kind: .savings, balance: 18650, apr: 4.35, colorHex: "059669")
        let invest = FinancialAccount(name: "Index ETF Portfolio", institution: "Vanguard", lastFour: "3319", kind: .investment, balance: 42300, apr: nil, colorHex: "7C3AED")
        let card = FinancialAccount(name: "Sapphire Preferred", institution: "Chase", lastFour: "7742", kind: .creditCard, balance: 1285, apr: 21.99, colorHex: "E11D48")
        let loan = FinancialAccount(name: "EV Auto Finance", institution: "Credit Union", lastFour: "6012", kind: .loan, balance: 9450, apr: 4.9, colorHex: "D97706")
        self.accounts = [checking, hysa, invest, card, loan]

        // Subscriptions (including Price Hike, Trial Ending, Low Usage, and Canceled Savings!)
        self.subscriptions = [
            SubscriptionItem(
                name: "Netflix Standard",
                category: .streaming,
                amount: 17.99,
                cycle: .monthly,
                nextBillingDate: daysFromNow(2),
                status: .active,
                previousAmount: 15.49,
                iconSymbol: "play.rectangle.fill",
                brandColorHex: "E50914",
                cancellationURL: "https://www.netflix.com/cancelplan",
                cancellationStepsEN: "1. Sign in at netflix.com/account.\n2. Under Membership & Billing, tap Cancel Membership.\n3. Confirm Finish Cancellation — access stays active until period end.",
                cancellationStepsZH: "1. 登录 netflix.com/account 账户页。\n2. 在「会员与账单」下点击「取消会员资格」。\n3. 点击确认取消，剩余周期内仍可正常观看。",
                notes: "Price increased by $2.50/mo last cycle",
                reminderDaysBefore: 3,
                isAutoDetected: true,
                canceledDate: nil
            ),
            SubscriptionItem(
                name: "Adobe Creative Cloud",
                category: .software,
                amount: 22.99,
                cycle: .monthly,
                nextBillingDate: daysFromNow(3),
                status: .trialEnding,
                previousAmount: nil,
                iconSymbol: "paintbrush.pointed.fill",
                brandColorHex: "EA580C",
                cancellationURL: "https://account.adobe.com/plans",
                cancellationStepsEN: "1. Open account.adobe.com/plans.\n2. Select Manage Plan → Cancel your plan.\n3. Decline retention offer unless they give 40%+ off.",
                cancellationStepsZH: "1. 打开 account.adobe.com/plans。\n2. 选择「管理方案 → 取消方案」。\n3. 注意在试用期结束前至少提前 24 小时取消。",
                notes: "14-day photography + AI trial ending soon",
                reminderDaysBefore: 2,
                isAutoDetected: false,
                canceledDate: nil
            ),
            SubscriptionItem(
                name: "ChatGPT Plus",
                category: .software,
                amount: 20.00,
                cycle: .monthly,
                nextBillingDate: daysFromNow(5),
                status: .active,
                previousAmount: nil,
                iconSymbol: "sparkles",
                brandColorHex: "10A37F",
                cancellationURL: "https://chatgpt.com/#settings/Subscription",
                cancellationStepsEN: "1. Open Settings → Subscription on chatgpt.com or iOS App Store Subscriptions.\n2. Choose Manage → Cancel Plan.",
                cancellationStepsZH: "1. 打开 chatgpt.com 设置 → 订阅，或在 iPhone 设置 → Apple ID 订阅中取消。\n2. 选择「取消方案」即可关闭下月续费。",
                notes: "Daily work & coding assistant",
                reminderDaysBefore: 3,
                isAutoDetected: true,
                canceledDate: nil
            ),
            SubscriptionItem(
                name: "Spotify Duo",
                category: .streaming,
                amount: 16.99,
                cycle: .monthly,
                nextBillingDate: daysFromNow(8),
                status: .active,
                previousAmount: 14.99,
                iconSymbol: "music.note",
                brandColorHex: "1DB954",
                cancellationURL: "https://www.spotify.com/account/subscription/change/",
                cancellationStepsEN: "1. Visit spotify.com/account in Safari.\n2. Tap Your Plan → Change Plan → Cancel Premium.",
                cancellationStepsZH: "1. 用浏览器登录 spotify.com/account。\n2. 点击「你的方案 → 更改方案 → 取消 Premium」。",
                notes: "Shared music plan",
                reminderDaysBefore: 3,
                isAutoDetected: true,
                canceledDate: nil
            ),
            SubscriptionItem(
                name: "City Pulse Gym",
                category: .fitness,
                amount: 59.00,
                cycle: .monthly,
                nextBillingDate: daysFromNow(10),
                status: .reviewNeeded,
                previousAmount: nil,
                iconSymbol: "dumbbell.fill",
                brandColorHex: "EC4899",
                cancellationURL: nil,
                cancellationStepsEN: "1. Email member services or submit written freeze/cancel request 10 days before billing.\n2. Ask for written confirmation number.",
                cancellationStepsZH: "1. 至少提前 10 天通过邮件或前台提交停卡/退卡申请。\n2. 务必索取书面取消确认编号留存。",
                notes: "Low usage flagged — check if worth keeping",
                reminderDaysBefore: 5,
                isAutoDetected: true,
                canceledDate: nil
            ),
            SubscriptionItem(
                name: "Apple One Family",
                category: .software,
                amount: 25.95,
                cycle: .monthly,
                nextBillingDate: daysFromNow(12),
                status: .active,
                previousAmount: nil,
                iconSymbol: "icloud.fill",
                brandColorHex: "2563EB",
                cancellationURL: "https://apps.apple.com/account/subscriptions",
                cancellationStepsEN: "1. Open iPhone Settings → Apple Account → Subscriptions.\n2. Tap Apple One → Cancel Subscription or pick individual services.",
                cancellationStepsZH: "1. 打开 iPhone「设置 → Apple 账户 → 订阅」。\n2. 选择 Apple One 即可调整或取消自动续费。",
                notes: "iCloud+ 200GB, Music, TV+, Arcade",
                reminderDaysBefore: 3,
                isAutoDetected: true,
                canceledDate: nil
            ),
            SubscriptionItem(
                name: "New York Times",
                category: .streaming,
                amount: 17.00,
                cycle: .monthly,
                nextBillingDate: daysFromNow(15),
                status: .reviewNeeded,
                previousAmount: 4.00,
                iconSymbol: "newspaper.fill",
                brandColorHex: "334155",
                cancellationURL: "https://myaccount.nytimes.com/seg/subscription",
                cancellationStepsEN: "1. Go to myaccount.nytimes.com → Subscription Overview.\n2. Click Cancel Subscription — they often offer a $4/mo retention deal!",
                cancellationStepsZH: "1. 登录 myaccount.nytimes.com 进入订阅管理。\n2. 点击取消订阅（通常会弹出 $4/月 挽留优惠）。",
                notes: "Promo rate expired ($4 → $17/mo!)",
                reminderDaysBefore: 3,
                isAutoDetected: true,
                canceledDate: nil
            ),
            SubscriptionItem(
                name: "Amazon Prime",
                category: .shopping,
                amount: 139.00,
                cycle: .yearly,
                nextBillingDate: daysFromNow(44),
                status: .active,
                previousAmount: nil,
                iconSymbol: "shippingbox.fill",
                brandColorHex: "F59E0B",
                cancellationURL: "https://www.amazon.com/mc/pipelines/cancellation",
                cancellationStepsEN: "1. Open Amazon Prime Membership → Manage Membership.\n2. Select Update, cancel and more → End Membership.",
                cancellationStepsZH: "1. 进入 Amazon Prime 会员管理页。\n2. 选择「更新、取消及更多 → 结束会员」。",
                notes: "Annual renewal",
                reminderDaysBefore: 7,
                isAutoDetected: false,
                canceledDate: nil
            ),
            SubscriptionItem(
                name: "iCloud+ 2TB",
                category: .software,
                amount: 9.99,
                cycle: .monthly,
                nextBillingDate: daysFromNow(19),
                status: .active,
                previousAmount: nil,
                iconSymbol: "externaldrive.badge.icloud",
                brandColorHex: "0EA5E9",
                cancellationURL: "https://apps.apple.com/account/subscriptions",
                cancellationStepsEN: "1. Settings → Apple Account → iCloud → Manage Storage → Change Storage Plan.",
                cancellationStepsZH: "1. 打开「设置 → Apple 账户 → iCloud → 管理储存空间 → 更改方案」。",
                notes: "Photo & device backups",
                reminderDaysBefore: 3,
                isAutoDetected: true,
                canceledDate: nil
            ),
            // Already canceled items so Savings Radar feels rewarding immediately!
            SubscriptionItem(
                name: "Audible Premium Plus",
                category: .streaming,
                amount: 14.95,
                cycle: .monthly,
                nextBillingDate: daysFromNow(-12),
                status: .canceled,
                previousAmount: nil,
                iconSymbol: "headphones",
                brandColorHex: "F97316",
                cancellationURL: nil,
                cancellationStepsEN: "Canceled via Account Details.",
                cancellationStepsZH: "已在账户详情中取消。",
                notes: "Unused credits redeemed before canceling",
                reminderDaysBefore: 0,
                isAutoDetected: true,
                canceledDate: daysFromNow(-18)
            ),
            SubscriptionItem(
                name: "Dropbox Plus",
                category: .software,
                amount: 11.99,
                cycle: .monthly,
                nextBillingDate: daysFromNow(-20),
                status: .canceled,
                previousAmount: nil,
                iconSymbol: "folder.fill",
                brandColorHex: "3B82F6",
                cancellationURL: nil,
                cancellationStepsEN: "Moved files to iCloud+ and canceled.",
                cancellationStepsZH: "已迁移至 iCloud+ 并取消重复云盘。",
                notes: "Consolidated duplicate cloud storage",
                reminderDaysBefore: 0,
                isAutoDetected: true,
                canceledDate: daysFromNow(-31)
            )
        ]

        // Category Budgets
        self.budgets = [
            BudgetCategoryLimit(category: .groceries, monthlyLimit: 550),
            BudgetCategoryLimit(category: .dining, monthlyLimit: 380),
            BudgetCategoryLimit(category: .shopping, monthlyLimit: 320),
            BudgetCategoryLimit(category: .transport, monthlyLimit: 240),
            BudgetCategoryLimit(category: .streaming, monthlyLimit: 75),
            BudgetCategoryLimit(category: .software, monthlyLimit: 90),
            BudgetCategoryLimit(category: .fitness, monthlyLimit: 120)
        ]

        // Realistic Transactions (Current Month + Last Month + 2 Months Ago for Pace Chart & Auto-Detector!)
        let todayDay = cal.component(.day, from: today)
        func currentMonthDate(dayOffsetFromStart: Int) -> Date {
            let comps = cal.dateComponents([.year, .month], from: today)
            let firstOfMonth = cal.date(from: comps) ?? today
            let targetDay = min(max(dayOffsetFromStart, 0), max(todayDay - 1, 0))
            return cal.date(byAdding: .day, value: targetDay, to: firstOfMonth) ?? today
        }
        func prevMonthDate(dayOfMonth: Int, monthsBack: Int = 1) -> Date {
            let comps = cal.dateComponents([.year, .month], from: today)
            let firstOfMonth = cal.date(from: comps) ?? today
            let prevFirst = cal.date(byAdding: .month, value: -monthsBack, to: firstOfMonth) ?? today
            let maxDays = (cal.range(of: .day, in: .month, for: prevFirst)?.count ?? 28) - 1
            return cal.date(byAdding: .day, value: min(max(dayOfMonth - 1, 0), maxDays), to: prevFirst) ?? prevFirst
        }

        var txs: [TransactionItem] = [
            // Current month income
            TransactionItem(merchant: "TechCorp Payroll Direct Deposit", amount: 3450.00, date: currentMonthDate(dayOffsetFromStart: 0), category: .income, type: .income, accountId: checking.id, note: "Bi-weekly salary", isRecurring: true, isImported: false),
            TransactionItem(merchant: "TechCorp Payroll Direct Deposit", amount: 3450.00, date: currentMonthDate(dayOffsetFromStart: 14), category: .income, type: .income, accountId: checking.id, note: "Bi-weekly salary", isRecurring: true, isImported: false),

            // Current month expenses
            TransactionItem(merchant: "Avalon Bay Apartments", amount: 2150.00, date: currentMonthDate(dayOffsetFromStart: 0), category: .housing, type: .expense, accountId: checking.id, note: "Monthly rent", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Trader Joe's", amount: 118.40, date: currentMonthDate(dayOffsetFromStart: 1), category: .groceries, type: .expense, accountId: card.id, note: "Weekly groceries", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Blue Bottle Coffee", amount: 14.50, date: currentMonthDate(dayOffsetFromStart: 2), category: .dining, type: .expense, accountId: card.id, note: "Oat latte & pastry", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Xfinity Fiber Internet", amount: 89.99, date: currentMonthDate(dayOffsetFromStart: 3), category: .housing, type: .expense, accountId: card.id, note: "Home internet", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Netflix Standard", amount: 17.99, date: currentMonthDate(dayOffsetFromStart: 4), category: .streaming, type: .expense, accountId: card.id, note: "Auto-pay", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Sweetgreen", amount: 21.85, date: currentMonthDate(dayOffsetFromStart: 5), category: .dining, type: .expense, accountId: card.id, note: "Lunch salad bowl", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Whole Foods Market", amount: 154.20, date: currentMonthDate(dayOffsetFromStart: 6), category: .groceries, type: .expense, accountId: card.id, note: "Fresh produce & meal prep", isRecurring: false, isImported: false),
            TransactionItem(merchant: "ChatGPT Plus", amount: 20.00, date: currentMonthDate(dayOffsetFromStart: 7), category: .software, type: .expense, accountId: card.id, note: "AI subscription", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Shell EV & Fuel", amount: 52.40, date: currentMonthDate(dayOffsetFromStart: 8), category: .transport, type: .expense, accountId: card.id, note: "Commute", isRecurring: false, isImported: false),
            TransactionItem(merchant: "City Pulse Gym", amount: 59.00, date: currentMonthDate(dayOffsetFromStart: 9), category: .fitness, type: .expense, accountId: card.id, note: "Monthly dues", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Ramen Nagi Dinner", amount: 64.80, date: currentMonthDate(dayOffsetFromStart: 10), category: .dining, type: .expense, accountId: card.id, note: "Weekend dinner", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Uniqlo Essentials", amount: 128.00, date: currentMonthDate(dayOffsetFromStart: 11), category: .shopping, type: .expense, accountId: card.id, note: "Winter layers", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Spotify Duo", amount: 16.99, date: currentMonthDate(dayOffsetFromStart: 12), category: .streaming, type: .expense, accountId: card.id, note: "Music streaming", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Costco Wholesale", amount: 168.75, date: currentMonthDate(dayOffsetFromStart: 13), category: .groceries, type: .expense, accountId: card.id, note: "Household bulk restock", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Apple One Family", amount: 25.95, date: currentMonthDate(dayOffsetFromStart: 14), category: .software, type: .expense, accountId: card.id, note: "Apple services", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Uber City Ride", amount: 34.20, date: currentMonthDate(dayOffsetFromStart: 15), category: .transport, type: .expense, accountId: card.id, note: "Airport shuttle", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Sushi Omakase Bar", amount: 196.00, date: currentMonthDate(dayOffsetFromStart: 16), category: .dining, type: .expense, accountId: card.id, note: "Celebration dinner", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Amazon Home Goods", amount: 214.50, date: currentMonthDate(dayOffsetFromStart: 17), category: .shopping, type: .expense, accountId: card.id, note: "Desk lamp & organizers", isRecurring: false, isImported: false),
            TransactionItem(merchant: "T-Mobile Wireless", amount: 75.00, date: currentMonthDate(dayOffsetFromStart: 17), category: .housing, type: .expense, accountId: card.id, note: "Mobile plan", isRecurring: true, isImported: false),
            TransactionItem(merchant: "YouTube Premium", amount: 13.99, date: currentMonthDate(dayOffsetFromStart: 18), category: .streaming, type: .expense, accountId: card.id, note: "Detected candidate", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Starbucks Reserve", amount: 18.60, date: currentMonthDate(dayOffsetFromStart: 18), category: .dining, type: .expense, accountId: card.id, note: "Coffee beans", isRecurring: false, isImported: false),

            // Previous month expenses (gives authentic comparison pace curve + feeds Recurring Detector!)
            TransactionItem(merchant: "Avalon Bay Apartments", amount: 2150.00, date: prevMonthDate(dayOfMonth: 1), category: .housing, type: .expense, accountId: checking.id, note: "Monthly rent", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Trader Joe's", amount: 142.30, date: prevMonthDate(dayOfMonth: 3), category: .groceries, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Xfinity Fiber Internet", amount: 89.99, date: prevMonthDate(dayOfMonth: 4), category: .housing, type: .expense, accountId: card.id, note: "", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Netflix Standard", amount: 15.49, date: prevMonthDate(dayOfMonth: 5), category: .streaming, type: .expense, accountId: card.id, note: "", isRecurring: true, isImported: false),
            TransactionItem(merchant: "Whole Foods Market", amount: 189.40, date: prevMonthDate(dayOfMonth: 8), category: .groceries, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Dining Out & Bistro", amount: 162.00, date: prevMonthDate(dayOfMonth: 11), category: .dining, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Apple Store Accessories", amount: 299.00, date: prevMonthDate(dayOfMonth: 13), category: .shopping, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Costco Wholesale", amount: 210.00, date: prevMonthDate(dayOfMonth: 16), category: .groceries, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),
            TransactionItem(merchant: "T-Mobile Wireless", amount: 75.00, date: prevMonthDate(dayOfMonth: 18), category: .housing, type: .expense, accountId: card.id, note: "", isRecurring: true, isImported: false),
            TransactionItem(merchant: "YouTube Premium", amount: 13.99, date: prevMonthDate(dayOfMonth: 19), category: .streaming, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Delta Regional Flight", amount: 340.00, date: prevMonthDate(dayOfMonth: 22), category: .transport, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Holiday Gifts & Decor", amount: 285.00, date: prevMonthDate(dayOfMonth: 26), category: .shopping, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),

            // 2 months ago — confirms YouTube Premium & Xfinity as high-confidence recurring!
            TransactionItem(merchant: "YouTube Premium", amount: 13.99, date: prevMonthDate(dayOfMonth: 19, monthsBack: 2), category: .streaming, type: .expense, accountId: card.id, note: "", isRecurring: false, isImported: false),
            TransactionItem(merchant: "Xfinity Fiber Internet", amount: 89.99, date: prevMonthDate(dayOfMonth: 4, monthsBack: 2), category: .housing, type: .expense, accountId: card.id, note: "", isRecurring: true, isImported: false),
            TransactionItem(merchant: "T-Mobile Wireless", amount: 75.00, date: prevMonthDate(dayOfMonth: 18, monthsBack: 2), category: .housing, type: .expense, accountId: card.id, note: "", isRecurring: true, isImported: false)
        ]

        txs.sort { $0.date > $1.date }
        self.transactions = txs

        // Savings Goals
        self.goals = [
            SavingsGoal(
                titleEN: "6-Month Emergency Fund",
                titleZH: "6 个月应急备用金",
                targetAmount: 24000,
                currentAmount: 18650,
                monthlyAutoSave: 650,
                targetDate: daysFromNow(240),
                iconSymbol: "checkmark.shield.fill",
                colorHex: "059669"
            ),
            SavingsGoal(
                titleEN: "Kyoto Cherry Blossom 2027",
                titleZH: "2027 京都赏樱旅行基金",
                targetAmount: 4200,
                currentAmount: 2950,
                monthlyAutoSave: 350,
                targetDate: daysFromNow(110),
                iconSymbol: "airplane.departure",
                colorHex: "EC4899"
            ),
            SavingsGoal(
                titleEN: "Home Down Payment",
                titleZH: "购房首付储蓄池",
                targetAmount: 80000,
                currentAmount: 42300,
                monthlyAutoSave: 1400,
                targetDate: daysFromNow(680),
                iconSymbol: "house.fill",
                colorHex: "4F46E5"
            )
        ]

        // Bill Negotiation Playbooks
        self.negotiations = Self.defaultNegotiationPlaybooks()

        // 6-Month Net Worth Trajectory
        let currentNW = totalAssets - totalLiabilities
        self.netWorthHistory = [
            NetWorthSnapshot(monthLabelEN: "Jul", monthLabelZH: "7月", netWorth: currentNW - 6800),
            NetWorthSnapshot(monthLabelEN: "Aug", monthLabelZH: "8月", netWorth: currentNW - 5400),
            NetWorthSnapshot(monthLabelEN: "Sep", monthLabelZH: "9月", netWorth: currentNW - 4150),
            NetWorthSnapshot(monthLabelEN: "Oct", monthLabelZH: "10月", netWorth: currentNW - 2900),
            NetWorthSnapshot(monthLabelEN: "Nov", monthLabelZH: "11月", netWorth: currentNW - 1350),
            NetWorthSnapshot(monthLabelEN: "Dec", monthLabelZH: "12月", netWorth: currentNW)
        ]

        if persist {
            saveVault()
        }
    }

    static func defaultNegotiationPlaybooks() -> [NegotiationPlaybookItem] {
        [
            NegotiationPlaybookItem(
                providerName: "Xfinity Fiber Internet",
                categoryEN: "Home Internet",
                categoryZH: "家庭宽带",
                currentMonthlyBill: 89.99,
                estimatedMonthlySavings: 25.00,
                status: .opportunity,
                achievedMonthlySavings: 0,
                scriptEN: "Hi! I've been a loyal customer with autopay enabled, and my promo rate just expired to $89.99/mo. Competitors in my ZIP code offer 1Gbps fiber for $60/mo. Could you transfer me to Retention or apply a new loyalty discount so I can stay?",
                scriptZH: "你好，我是长期老用户且一直开通自动扣费，目前宽带月费涨到了 $89.99。同小区其他运营商千兆宽带只要 $60/月，请问能帮我转接挽留专员或申请老客户续约折扣吗？",
                iconSymbol: "wifi",
                colorHex: "4F46E5"
            ),
            NegotiationPlaybookItem(
                providerName: "T-Mobile Wireless",
                categoryEN: "Mobile Plan",
                categoryZH: "手机话费套餐",
                currentMonthlyBill: 75.00,
                estimatedMonthlySavings: 15.00,
                status: .opportunity,
                achievedMonthlySavings: 0,
                scriptEN: "Hello, I'm reviewing my monthly mobile spend. I love the coverage, but $75/mo is higher than MVNO plans at $45/mo. Are there any autopay, loyalty, or Insider bill credits you can add to my line today?",
                scriptZH: "你好，我正在梳理每月通讯账单。很满意你们的信号，但 $75/月 相比其他虚拟运营商偏高，请问今天能帮我叠加自动扣费或老用户月费减免优惠吗？",
                iconSymbol: "antenna.radiowaves.left.and.right",
                colorHex: "E11D48"
            ),
            NegotiationPlaybookItem(
                providerName: "Auto Insurance Policy",
                categoryEN: "Car Insurance",
                categoryZH: "汽车保险",
                currentMonthlyBill: 148.00,
                estimatedMonthlySavings: 28.00,
                status: .saved,
                achievedMonthlySavings: 26.00,
                scriptEN: "I'm comparing renewal quotes for my policy. My annual mileage dropped and I have a clean driving record — can we re-rate my policy with low-mileage and paperless discounts?",
                scriptZH: "我正在对比续保报价。我过去一年无出险且里程数下降，请问能否按低里程、无纸化账单重新核价并给予续保折扣？",
                iconSymbol: "car.fill",
                colorHex: "059669"
            )
        ]
    }
}
