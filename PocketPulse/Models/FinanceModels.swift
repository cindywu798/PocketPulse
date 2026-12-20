import Foundation
import SwiftUI

enum SpendCategory: String, Codable, CaseIterable, Identifiable {
    case streaming
    case software
    case dining
    case groceries
    case housing
    case transport
    case fitness
    case shopping
    case income
    case savings

    var id: String { rawValue }

    var isExpenseBudgetable: Bool {
        self != .income && self != .savings
    }

    static var expenseCategories: [SpendCategory] {
        allCases.filter { $0.isExpenseBudgetable }
    }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .streaming: return L10n.t("Streaming", "影音娱乐", lang)
        case .software: return L10n.t("Software & AI", "软件与 AI", lang)
        case .dining: return L10n.t("Dining & Coffee", "餐饮咖啡", lang)
        case .groceries: return L10n.t("Groceries", "生鲜商超", lang)
        case .housing: return L10n.t("Housing & Bills", "房租水电", lang)
        case .transport: return L10n.t("Transit & Auto", "交通出行", lang)
        case .fitness: return L10n.t("Health & Gym", "健身健康", lang)
        case .shopping: return L10n.t("Shopping", "日常购物", lang)
        case .income: return L10n.t("Income", "工资收入", lang)
        case .savings: return L10n.t("Savings", "储蓄理财", lang)
        }
    }

    var icon: String {
        switch self {
        case .streaming: return "play.tv.fill"
        case .software: return "cpu.fill"
        case .dining: return "cup.and.saucer.fill"
        case .groceries: return "basket.fill"
        case .housing: return "house.fill"
        case .transport: return "car.fill"
        case .fitness: return "figure.run"
        case .shopping: return "bag.fill"
        case .income: return "arrow.down.left.circle.fill"
        case .savings: return "leaf.fill"
        }
    }

    var colorHex: String {
        switch self {
        case .streaming: return "E11D48"
        case .software: return "6366F1"
        case .dining: return "F59E0B"
        case .groceries: return "10B981"
        case .housing: return "3B82F6"
        case .transport: return "0EA5E9"
        case .fitness: return "EC4899"
        case .shopping: return "8B5CF6"
        case .income: return "059669"
        case .savings: return "14B8A6"
        }
    }

    var color: Color {
        Color(hex: colorHex)
    }
}

enum BillingCycle: String, Codable, CaseIterable, Identifiable {
    case weekly
    case monthly
    case quarterly
    case yearly

    var id: String { rawValue }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .weekly: return L10n.t("Weekly", "每周", lang)
        case .monthly: return L10n.t("Monthly", "每月", lang)
        case .quarterly: return L10n.t("Quarterly", "每季", lang)
        case .yearly: return L10n.t("Yearly", "每年", lang)
        }
    }

    func shortSuffix(_ lang: AppLanguage) -> String {
        switch self {
        case .weekly: return L10n.t("/wk", "/周", lang)
        case .monthly: return L10n.t("/mo", "/月", lang)
        case .quarterly: return L10n.t("/qtr", "/季", lang)
        case .yearly: return L10n.t("/yr", "/年", lang)
        }
    }

    func monthlyEquivalent(_ amount: Double) -> Double {
        switch self {
        case .weekly: return amount * 52.0 / 12.0
        case .monthly: return amount
        case .quarterly: return amount / 3.0
        case .yearly: return amount / 12.0
        }
    }

    func annualEquivalent(_ amount: Double) -> Double {
        monthlyEquivalent(amount) * 12.0
    }

    var approxDays: Int {
        switch self {
        case .weekly: return 7
        case .monthly: return 30
        case .quarterly: return 90
        case .yearly: return 365
        }
    }
}

enum SubscriptionStatus: String, Codable, CaseIterable, Identifiable {
    case active
    case trialEnding
    case reviewNeeded
    case canceled

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .active: return L10n.t("Active", "订阅中", lang)
        case .trialEnding: return L10n.t("Trial Ending", "试用将到期", lang)
        case .reviewNeeded: return L10n.t("Low Usage", "疑似闲置", lang)
        case .canceled: return L10n.t("Canceled", "已取消", lang)
        }
    }

    var color: Color {
        switch self {
        case .active: return Color(hex: "059669")
        case .trialEnding: return Color(hex: "EA580C")
        case .reviewNeeded: return Color(hex: "D97706")
        case .canceled: return Color(hex: "64748B")
        }
    }
}

struct SubscriptionItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var category: SpendCategory
    var amount: Double
    var cycle: BillingCycle
    var nextBillingDate: Date
    var status: SubscriptionStatus
    var previousAmount: Double?
    var iconSymbol: String
    var brandColorHex: String
    var cancellationURL: String?
    var cancellationStepsEN: String
    var cancellationStepsZH: String
    var notes: String
    var reminderDaysBefore: Int
    var isAutoDetected: Bool
    var canceledDate: Date?

    var monthlyCost: Double {
        cycle.monthlyEquivalent(amount)
    }

    var annualCost: Double {
        cycle.annualEquivalent(amount)
    }

    var priceIncreaseDelta: Double? {
        guard let prev = previousAmount, amount > prev + 0.01 else { return nil }
        return amount - prev
    }

    var hasPriceHike: Bool {
        priceIncreaseDelta != nil
    }

    var brandColor: Color {
        Color(hex: brandColorHex)
    }

    func cancellationSteps(_ lang: AppLanguage) -> String {
        lang == .zh ? cancellationStepsZH : cancellationStepsEN
    }
}

enum TransactionType: String, Codable, CaseIterable, Identifiable {
    case expense
    case income

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .expense: return L10n.t("Expense", "支出", lang)
        case .income: return L10n.t("Income", "收入", lang)
        }
    }
}

struct TransactionItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var merchant: String
    var amount: Double
    var date: Date
    var category: SpendCategory
    var type: TransactionType
    var accountId: UUID?
    var note: String
    var isRecurring: Bool
    var isImported: Bool
}

struct BudgetCategoryLimit: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var category: SpendCategory
    var monthlyLimit: Double
}

enum AccountKind: String, Codable, CaseIterable, Identifiable {
    case checking
    case savings
    case investment
    case creditCard
    case loan

    var id: String { rawValue }

    var isLiability: Bool {
        self == .creditCard || self == .loan
    }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .checking: return L10n.t("Checking", "日常活期", lang)
        case .savings: return L10n.t("High-Yield Savings", "高息储蓄", lang)
        case .investment: return L10n.t("Investments", "投资账户", lang)
        case .creditCard: return L10n.t("Credit Card", "信用卡", lang)
        case .loan: return L10n.t("Loan", "分期/贷款", lang)
        }
    }

    var icon: String {
        switch self {
        case .checking: return "building.columns.fill"
        case .savings: return "banknote.fill"
        case .investment: return "chart.line.uptrend.xyaxis"
        case .creditCard: return "creditcard.fill"
        case .loan: return "doc.text.fill"
        }
    }

    var defaultColorHex: String {
        switch self {
        case .checking: return "2563EB"
        case .savings: return "059669"
        case .investment: return "7C3AED"
        case .creditCard: return "E11D48"
        case .loan: return "D97706"
        }
    }
}

struct FinancialAccount: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var institution: String
    var lastFour: String
    var kind: AccountKind
    var balance: Double
    var apr: Double?
    var colorHex: String

    var color: Color { Color(hex: colorHex) }
}

struct SavingsGoal: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var titleEN: String
    var titleZH: String
    var targetAmount: Double
    var currentAmount: Double
    var monthlyAutoSave: Double
    var targetDate: Date
    var iconSymbol: String
    var colorHex: String

    func title(_ lang: AppLanguage) -> String {
        lang == .zh ? titleZH : titleEN
    }

    var progress: Double {
        guard targetAmount > 0 else { return 0 }
        return min(max(currentAmount / targetAmount, 0), 1)
    }

    var remainingAmount: Double {
        max(targetAmount - currentAmount, 0)
    }

    var color: Color { Color(hex: colorHex) }
}

enum NegotiationStatus: String, Codable, CaseIterable, Identifiable {
    case opportunity
    case inProgress
    case saved

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .opportunity: return L10n.t("Ready to Lower", "可砍价省钱", lang)
        case .inProgress: return L10n.t("Negotiating", "沟通中", lang)
        case .saved: return L10n.t("Lowered!", "已成功降费", lang)
        }
    }

    var color: Color {
        switch self {
        case .opportunity: return Color(hex: "4F46E5")
        case .inProgress: return Color(hex: "D97706")
        case .saved: return Color(hex: "059669")
        }
    }
}

struct NegotiationPlaybookItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var providerName: String
    var categoryEN: String
    var categoryZH: String
    var currentMonthlyBill: Double
    var estimatedMonthlySavings: Double
    var status: NegotiationStatus
    var achievedMonthlySavings: Double
    var scriptEN: String
    var scriptZH: String
    var iconSymbol: String
    var colorHex: String

    func category(_ lang: AppLanguage) -> String {
        lang == .zh ? categoryZH : categoryEN
    }

    func script(_ lang: AppLanguage) -> String {
        lang == .zh ? scriptZH : scriptEN
    }

    var color: Color { Color(hex: colorHex) }
}

struct DetectedRecurringCandidate: Identifiable, Equatable {
    var id: UUID = UUID()
    var merchant: String
    var estimatedAmount: Double
    var detectedCycle: BillingCycle
    var occurrencesCount: Int
    var lastChargeDate: Date
    var nextEstimatedDate: Date
    var suggestedCategory: SpendCategory
    var confidenceScore: Double
    var alreadyTracked: Bool
}

struct CumulativeSpendPoint: Identifiable, Equatable {
    var id: Int { day }
    var day: Int
    var currentMonthTotal: Double?
    var previousMonthTotal: Double
}

struct NetWorthSnapshot: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var monthLabelEN: String
    var monthLabelZH: String
    var netWorth: Double

    func label(_ lang: AppLanguage) -> String {
        lang == .zh ? monthLabelZH : monthLabelEN
    }
}

struct CategorySpendSlice: Identifiable, Equatable {
    var id: SpendCategory { category }
    var category: SpendCategory
    var amount: Double
    var percentage: Double
}

struct PocketPulseVault: Codable {
    var subscriptions: [SubscriptionItem]
    var transactions: [TransactionItem]
    var budgets: [BudgetCategoryLimit]
    var accounts: [FinancialAccount]
    var goals: [SavingsGoal]
    var negotiations: [NegotiationPlaybookItem]
    var netWorthHistory: [NetWorthSnapshot]
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (15, 23, 42)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }
}
