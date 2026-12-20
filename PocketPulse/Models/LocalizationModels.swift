import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case en
    case zh

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .en: return "EN"
        case .zh: return "中"
        }
    }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .zh: return "简体中文"
        }
    }
}

enum CurrencyCode: String, Codable, CaseIterable, Identifiable {
    case usd
    case cny

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .usd: return "$"
        case .cny: return "¥"
        }
    }

    var shortLabel: String {
        switch self {
        case .usd: return "$ USD"
        case .cny: return "¥ CNY"
        }
    }

    /// Reference conversion multiplier from internal canonical USD amounts to display currency.
    var fxFromUSD: Double {
        switch self {
        case .usd: return 1.0
        case .cny: return 7.2
        }
    }

    func fromCanonical(_ usdAmount: Double) -> Double {
        usdAmount * fxFromUSD
    }

    func toCanonical(_ displayAmount: Double) -> Double {
        displayAmount / fxFromUSD
    }
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    func label(_ lang: AppLanguage) -> String {
        switch self {
        case .system: return L10n.t("Auto", "跟随系统", lang)
        case .light: return L10n.t("Light", "浅色", lang)
        case .dark: return L10n.t("Dark", "深色", lang)
        }
    }
}

enum L10n {
    static func t(_ en: String, _ zh: String, _ lang: AppLanguage) -> String {
        lang == .zh ? zh : en
    }

    static func money(
        _ canonicalUSD: Double,
        currency: CurrencyCode,
        decimals: Int = 2,
        signed: Bool = false
    ) -> String {
        let converted = currency.fromCanonical(canonicalUSD)
        let absVal = abs(converted)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        formatter.groupingSeparator = ","
        let formatted = formatter.string(from: NSNumber(value: absVal)) ?? String(format: "%.\(decimals)f", absVal)
        if converted < -0.004 {
            return "-\(currency.symbol)\(formatted)"
        } else if signed && converted > 0.004 {
            return "+\(currency.symbol)\(formatted)"
        } else {
            return "\(currency.symbol)\(formatted)"
        }
    }

    static func compactMoney(_ canonicalUSD: Double, currency: CurrencyCode, lang: AppLanguage) -> String {
        let converted = currency.fromCanonical(canonicalUSD)
        let sign = converted < 0 ? "-" : ""
        let absVal = abs(converted)
        if absVal >= 1_000_000 {
            return "\(sign)\(currency.symbol)\(String(format: "%.1fM", absVal / 1_000_000))"
        } else if absVal >= 10_000 && lang == .zh && currency == .cny {
            return "\(sign)\(currency.symbol)\(String(format: "%.1f万", absVal / 10_000))"
        } else if absVal >= 10_000 {
            return "\(sign)\(currency.symbol)\(String(format: "%.1fk", absVal / 1_000))"
        } else {
            return money(canonicalUSD, currency: currency, decimals: 0)
        }
    }

    static func shortDate(_ date: Date, lang: AppLanguage) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: lang == .zh ? "zh_CN" : "en_US")
        formatter.dateFormat = lang == .zh ? "M月d日" : "MMM d"
        return formatter.string(from: date)
    }

    static func monthYear(_ date: Date, lang: AppLanguage) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: lang == .zh ? "zh_CN" : "en_US")
        formatter.dateFormat = lang == .zh ? "yyyy年M月" : "MMMM yyyy"
        return formatter.string(from: date)
    }

    static func relativeDays(until date: Date, lang: AppLanguage) -> String {
        let cal = Calendar.current
        let startToday = cal.startOfDay(for: Date())
        let startTarget = cal.startOfDay(for: date)
        let days = cal.dateComponents([.day], from: startToday, to: startTarget).day ?? 0
        if days < 0 {
            return t("\(abs(days))d ago", "\(abs(days))天前", lang)
        } else if days == 0 {
            return t("Today", "今天", lang)
        } else if days == 1 {
            return t("Tomorrow", "明天", lang)
        } else {
            return t("In \(days)d", "\(days)天后", lang)
        }
    }
}
