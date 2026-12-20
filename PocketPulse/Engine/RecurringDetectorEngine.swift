import Foundation

enum RecurringDetectorEngine {
    /// Scans expense transactions on-device to identify hidden recurring bills & subscriptions.
    static func detect(
        in transactions: [TransactionItem],
        existingSubscriptions: [SubscriptionItem]
    ) -> [DetectedRecurringCandidate] {
        let expenses = transactions.filter { $0.type == .expense }
        var grouped: [String: [TransactionItem]] = [:]

        for tx in expenses {
            let key = normalizeMerchantKey(tx.merchant)
            guard !key.isEmpty else { continue }
            grouped[key, default: []].append(tx)
        }

        let trackedKeys = Set(existingSubscriptions.map { normalizeMerchantKey($0.name) })
        let cal = Calendar.current
        var results: [DetectedRecurringCandidate] = []

        for (key, group) in grouped {
            let sorted = group.sorted { $0.date < $1.date }
            guard sorted.count >= 2 else { continue }

            // Compute day deltas between consecutive charges
            var deltas: [Int] = []
            for i in 1..<sorted.count {
                let days = cal.dateComponents([.day], from: sorted[i - 1].date, to: sorted[i].date).day ?? 0
                if days > 0 { deltas.append(days) }
            }
            guard !deltas.isEmpty else { continue }

            let avgGap = Double(deltas.reduce(0, +)) / Double(deltas.count)
            let cycle: BillingCycle?
            if (5.0...9.0).contains(avgGap) {
                cycle = .weekly
            } else if (24.0...37.0).contains(avgGap) {
                cycle = .monthly
            } else if (80.0...102.0).contains(avgGap) {
                cycle = .quarterly
            } else if (345.0...385.0).contains(avgGap) {
                cycle = .yearly
            } else {
                cycle = nil
            }
            guard let detectedCycle = cycle else { continue }

            // Check amount consistency (allow up to 22% variation to catch price hikes!)
            let amounts = sorted.map { $0.amount }
            let minAmt = amounts.min() ?? 0
            let maxAmt = amounts.max() ?? 0
            guard maxAmt > 0 else { continue }
            let varianceRatio = (maxAmt - minAmt) / maxAmt
            guard varianceRatio <= 0.25 else { continue }

            // Exclude routine grocery/coffee stops unless exact same amount repeated
            let sampleCategory = sorted.last?.category ?? .software
            if (sampleCategory == .groceries || sampleCategory == .dining) && varianceRatio > 0.03 {
                continue
            }

            let latest = sorted.last!
            var nextDate = cal.date(byAdding: .day, value: detectedCycle.approxDays, to: latest.date) ?? Date()
            while nextDate < cal.startOfDay(for: Date()) {
                nextDate = cal.date(byAdding: .day, value: detectedCycle.approxDays, to: nextDate) ?? Date()
            }

            let countBoost = min(Double(sorted.count) * 0.08, 0.24)
            let stabilityBoost = (1.0 - varianceRatio) * 0.18
            let confidence = min(0.58 + countBoost + stabilityBoost, 0.99)

            let alreadyTracked = trackedKeys.contains(where: { tracked in
                tracked == key || tracked.contains(key) || key.contains(tracked)
            })

            results.append(DetectedRecurringCandidate(
                merchant: cleanSubscriptionTitle(latest.merchant),
                estimatedAmount: latest.amount,
                detectedCycle: detectedCycle,
                occurrencesCount: sorted.count,
                lastChargeDate: latest.date,
                nextEstimatedDate: nextDate,
                suggestedCategory: sampleCategory,
                confidenceScore: confidence,
                alreadyTracked: alreadyTracked
            ))
        }

        return results.sorted { lhs, rhs in
            if lhs.alreadyTracked != rhs.alreadyTracked {
                return !lhs.alreadyTracked
            }
            return lhs.confidenceScore > rhs.confidenceScore
        }
    }

    static func normalizeMerchantKey(_ raw: String) -> String {
        let lower = raw.lowercased()
        let stripped = lower
            .replacingOccurrences(of: #"#\d+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\*.*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\b(subscription|monthly|plan|membership|inc|llc|com|bill|autopay)\b"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[^a-z0-9\u4e00-\u9fff]"#, with: "", options: .regularExpression)
        return stripped.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanSubscriptionTitle(_ raw: String) -> String {
        let base = raw.components(separatedBy: "*").first ?? raw
        return base
            .replacingOccurrences(of: "Subscription", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "Membership", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
