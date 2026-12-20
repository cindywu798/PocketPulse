import Foundation

struct CSVImportResult {
    var transactions: [TransactionItem]
    var skippedRows: Int
    var detectedFormatName: String
}

enum CSVStatementParser {
    /// Smart on-device merchant auto-categorizer covering US & Chinese real-world merchants.
    static func guessCategory(for merchant: String, isIncome: Bool = false) -> SpendCategory {
        if isIncome { return .income }
        let m = merchant.lowercased()

        let streamingKeywords = [
            "netflix", "spotify", "hulu", "disney", "max.com", "hbo", "youtube", "apple tv",
            "apple music", "audible", "paramount", "peacock", "crunchyroll", "nytimes", "new york times",
            "bilibili", "b站", "爱奇艺", "腾讯视频", "网易云", "qq音乐", "喜马拉雅"
        ]
        if streamingKeywords.contains(where: { m.contains($0) }) { return .streaming }

        let softwareKeywords = [
            "openai", "chatgpt", "claude", "anthropic", "icloud", "apple one", "adobe", "figma",
            "notion", "github", "dropbox", "1password", "microsoft 365", "google one", "cursor",
            "vercel", "aws", "linear", "raycast", "baidu", "百度网盘", "wps", "夸克"
        ]
        if softwareKeywords.contains(where: { m.contains($0) }) { return .software }

        let groceriesKeywords = [
            "trader joe", "whole foods", "costco", "safeway", "kroger", "aldi", "wegmans",
            "target", "walmart", "instacart", "hmart", "99 ranch", "盒马", "山姆", "叮咚", "永辉", "朴朴"
        ]
        if groceriesKeywords.contains(where: { m.contains($0) }) { return .groceries }

        let diningKeywords = [
            "starbucks", "blue bottle", "philz", "sweetgreen", "chipotle", "doordash", "ubereats",
            "uber eats", "grubhub", "panera", "shake shack", "coffee", "cafe", "bakery", "sushi",
            "ramen", "pizza", "restaurant", "bistro", "瑞幸", "星巴克", "美团", "饿了么", "喜茶", "霸王茶姬"
        ]
        if diningKeywords.contains(where: { m.contains($0) }) { return .dining }

        let housingKeywords = [
            "rent", "apartment", "mortgage", "xfinity", "comcast", "verizon", "at&t", "t-mobile",
            "pg&e", "coned", "electric", "water", "utility", "internet", "fiber", "geico", "progressive",
            "房租", "物业", "电费", "水费", "宽带", "中国移动", "中国联通", "中国电信"
        ]
        if housingKeywords.contains(where: { m.contains($0) }) { return .housing }

        let transportKeywords = [
            "uber", "lyft", "shell", "chevron", "exxon", "bp ", "tesla", "supercharger", "caltrain",
            "bart", "mta", "metro", "delta", "united", "american air", "parking", "fastrak",
            "滴滴", "高德", "地铁", "中石化", "中石油", "高速"
        ]
        if transportKeywords.contains(where: { m.contains($0) }) { return .transport }

        let fitnessKeywords = [
            "equinox", "planet fitness", "classpass", "peloton", "orangetheory", "ymca", "gym",
            "fitness", "pilates", "yoga", "cvs", "walgreens", "pharmacy", "dental", "clinic",
            "健身", "乐刻", "keep", "药房", "医院"
        ]
        if fitnessKeywords.contains(where: { m.contains($0) }) { return .fitness }

        let incomeKeywords = [
            "payroll", "direct deposit", "salary", "gusto", "adp", "stripe payout", "dividend",
            "interest paid", "refund", "工资", "薪资", "分红", "退款"
        ]
        if incomeKeywords.contains(where: { m.contains($0) }) { return .income }

        return .shopping
    }

    static func parse(csvText: String, sourceCurrency: CurrencyCode = .usd) -> CSVImportResult {
        let normalized = csvText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard rawLines.count >= 2 else {
            return CSVImportResult(transactions: [], skippedRows: rawLines.count, detectedFormatName: "Empty")
        }

        // Locate header row (some bank/Alipay CSVs have 1-15 metadata lines above the table header)
        var headerIndex = 0
        for (idx, line) in rawLines.prefix(20).enumerated() {
            let cols = parseCSVRow(line).map { $0.lowercased() }
            let hasDate = cols.contains(where: { isDateColumn($0) })
            let hasAmount = cols.contains(where: { isAmountColumn($0) || isDebitColumn($0) })
            if hasDate && hasAmount {
                headerIndex = idx
                break
            }
        }

        let headers = parseCSVRow(rawLines[headerIndex]).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let dateCol = headers.firstIndex(where: { isDateColumn($0) }) ?? 0
        let descCol = headers.firstIndex(where: { isMerchantColumn($0) }) ?? min(1, max(0, headers.count - 1))
        let amountCol = headers.firstIndex(where: { isAmountColumn($0) })
        let debitCol = headers.firstIndex(where: { isDebitColumn($0) })
        let creditCol = headers.firstIndex(where: { isCreditColumn($0) })
        let typeCol = headers.firstIndex(where: { $0.contains("type") || $0.contains("收/支") || $0.contains("direction") })

        let formatName: String
        if headers.contains(where: { $0.contains("clearing date") || $0.contains("purchased by") }) {
            formatName = "Apple Card CSV"
        } else if headers.contains(where: { $0.contains("post date") && $0.contains("memo") }) {
            formatName = "Chase Bank CSV"
        } else if headers.contains(where: { $0.contains("交易时间") || $0.contains("收/支") }) {
            formatName = "WeChat / Alipay CSV"
        } else {
            formatName = "Standard Bank CSV"
        }

        var items: [TransactionItem] = []
        var skipped = 0

        // First pass: check whether expenses in single-amount CSV are negative (Chase/Mint) or positive (Apple Card/Amex)
        var negativeCount = 0
        var positiveCount = 0
        if let aCol = amountCol {
            for line in rawLines.dropFirst(headerIndex + 1).prefix(50) {
                let cols = parseCSVRow(line)
                guard aCol < cols.count, let v = parseNumber(cols[aCol]) else { continue }
                if v < 0 { negativeCount += 1 }
                else if v > 0 { positiveCount += 1 }
            }
        }
        let expensesAreNegative = negativeCount >= positiveCount && negativeCount > 0

        for line in rawLines.dropFirst(headerIndex + 1) {
            let cols = parseCSVRow(line)
            guard dateCol < cols.count, descCol < cols.count else {
                skipped += 1
                continue
            }

            guard let txDate = parseDate(cols[dateCol]) else {
                skipped += 1
                continue
            }

            let rawMerchant = cols[descCol].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawMerchant.isEmpty else {
                skipped += 1
                continue
            }

            var parsedAmount: Double?
            var txType: TransactionType = .expense

            if let dCol = debitCol, let cCol = creditCol, dCol < cols.count, cCol < cols.count {
                let dVal = parseNumber(cols[dCol]) ?? 0
                let cVal = parseNumber(cols[cCol]) ?? 0
                if abs(dVal) > 0.001 {
                    parsedAmount = abs(dVal)
                    txType = .expense
                } else if abs(cVal) > 0.001 {
                    parsedAmount = abs(cVal)
                    txType = .income
                }
            } else if let aCol = amountCol, aCol < cols.count, let rawVal = parseNumber(cols[aCol]), abs(rawVal) > 0.001 {
                parsedAmount = abs(rawVal)
                if let tCol = typeCol, tCol < cols.count {
                    let typeStr = cols[tCol].lowercased()
                    if typeStr.contains("income") || typeStr.contains("credit") || typeStr.contains("payment") || typeStr.contains("收入") {
                        txType = .income
                    } else if typeStr.contains("expense") || typeStr.contains("debit") || typeStr.contains("sale") || typeStr.contains("支出") {
                        txType = .expense
                    } else {
                        txType = expensesAreNegative ? (rawVal > 0 ? .income : .expense) : (rawVal < 0 ? .income : .expense)
                    }
                } else {
                    if expensesAreNegative {
                        txType = rawVal > 0 ? .income : .expense
                    } else {
                        txType = rawVal < 0 ? .income : .expense
                    }
                }
            }

            guard let finalAmount = parsedAmount else {
                skipped += 1
                continue
            }

            // Detect currency symbol in row if present, else use sourceCurrency
            let rowHasYuan = (amountCol.flatMap { $0 < cols.count ? cols[$0] : nil } ?? "").contains("¥")
            let effectiveCurrency: CurrencyCode = rowHasYuan ? .cny : sourceCurrency
            let canonicalAmount = effectiveCurrency.toCanonical(finalAmount)

            let category = guessCategory(for: rawMerchant, isIncome: txType == .income)
            if category == .income {
                txType = .income
            }

            items.append(TransactionItem(
                merchant: cleanMerchantDisplay(rawMerchant),
                amount: canonicalAmount,
                date: txDate,
                category: category,
                type: txType,
                accountId: nil,
                note: "CSV · \(formatName)",
                isRecurring: false,
                isImported: true
            ))
        }

        return CSVImportResult(
            transactions: items.sorted(by: { $0.date > $1.date }),
            skippedRows: skipped,
            detectedFormatName: formatName
        )
    }

    /// Built-in 3-month sample bank CSV statement so users & App Store reviewers can test real CSV import + auto recurring detection with 1 tap.
    static func generateSampleBankCSV() -> String {
        let cal = Calendar.current
        let today = Date()
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"

        func dateStr(_ daysAgo: Int) -> String {
            let d = cal.date(byAdding: .day, value: -daysAgo, to: today) ?? today
            return df.string(from: d)
        }

        let rows: [(Int, String, String, String)] = [
            (2, "CLAUDE.AI SUBSCRIPTION", "Sale", "-20.00"),
            (4, "HULU *MONTHLY PLAN", "Sale", "-17.99"),
            (6, "TRADER JOE'S #142", "Sale", "-68.40"),
            (9, "BLUE BOTTLE COFFEE", "Sale", "-7.50"),
            (12, "PELOTON MEMBERSHIP", "Sale", "-44.00"),
            (16, "UBER *TRIP SAN FRAN", "Sale", "-24.80"),
            (21, "SWEETGREEN DOWNTOWN", "Sale", "-18.95"),
            (32, "CLAUDE.AI SUBSCRIPTION", "Sale", "-20.00"),
            (34, "HULU *MONTHLY PLAN", "Sale", "-17.99"),
            (42, "PELOTON MEMBERSHIP", "Sale", "-44.00"),
            (45, "WHOLE FOODS MARKET", "Sale", "-92.15"),
            (62, "CLAUDE.AI SUBSCRIPTION", "Sale", "-20.00"),
            (64, "HULU *MONTHLY PLAN", "Sale", "-17.99"),
            (72, "PELOTON MEMBERSHIP", "Sale", "-44.00")
        ]

        var lines = ["Transaction Date,Description,Type,Amount"]
        for r in rows {
            lines.append("\(dateStr(r.0)),\"\(r.1)\",\(r.2),\(r.3)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    private static func isDateColumn(_ col: String) -> Bool {
        col.contains("date") || col.contains("时间") || col.contains("日期")
    }

    private static func isMerchantColumn(_ col: String) -> Bool {
        col.contains("description") || col.contains("merchant") || col.contains("payee")
            || col.contains("name") || col.contains("交易对方") || col.contains("商品")
    }

    private static func isAmountColumn(_ col: String) -> Bool {
        col == "amount" || col.contains("amount") || col.contains("金额")
    }

    private static func isDebitColumn(_ col: String) -> Bool {
        col.contains("debit") || col.contains("withdrawal") || col.contains("支出")
    }

    private static func isCreditColumn(_ col: String) -> Bool {
        col.contains("credit") || col.contains("deposit") || col.contains("收入")
    }

    private static func parseCSVRow(_ line: String) -> [String] {
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\"" {
                if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                    current.append("\"")
                    i += 1
                } else {
                    inQuotes.toggle()
                }
            } else if c == "," && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(c)
            }
            i += 1
        }
        fields.append(current)
        return fields
    }

    private static func parseNumber(_ raw: String) -> Double? {
        let cleaned = raw
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "￥", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("(") && cleaned.hasSuffix(")") {
            let inner = String(cleaned.dropFirst().dropLast())
            return Double(inner).map { -$0 }
        }
        return Double(cleaned)
    }

    private static func parseDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let formats = [
            "yyyy-MM-dd",
            "MM/dd/yyyy",
            "yyyy/MM/dd",
            "MM-dd-yyyy",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy/MM/dd HH:mm:ss",
            "M/d/yyyy",
            "M/d/yy"
        ]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            df.dateFormat = fmt
            if let date = df.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    private static func cleanMerchantDisplay(_ raw: String) -> String {
        var s = raw
            .replacingOccurrences(of: "SQ *", with: "")
            .replacingOccurrences(of: "PAYPAL *", with: "")
            .replacingOccurrences(of: "TST* ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if s == s.uppercased() && s.count > 4 {
            s = s.localizedCapitalized
        }
        return s
    }
}
