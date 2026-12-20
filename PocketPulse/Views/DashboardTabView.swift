import SwiftUI

struct DashboardTabView: View {
    @EnvironmentObject var store: FinanceStore
    var onOpenAddTransaction: () -> Void
    var onOpenCSVImport: () -> Void
    var onOpenRecurringScan: () -> Void
    var onJumpToSubscriptions: () -> Void
    var onJumpToBudgets: () -> Void
    var onSelectSubscription: (SubscriptionItem) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PulseTopBar(
                    title: store.t("PocketPulse", "口袋脉搏"),
                    subtitle: store.t("Private On-Device Money Radar", "100% 本地隐私财务雷达"),
                    onAddTap: onOpenAddTransaction
                )

                heroSafeToSpendCard

                if !store.flaggedSubscriptions.isEmpty || store.untrackedDetectedCount > 0 {
                    actionAlertsRail
                }

                quickToolsGrid

                SpendingPaceChartView()

                upcomingBillsSection

                recentTransactionsCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(PulseTheme.canvas.ignoresSafeArea())
        .scrollIndicators(.hidden)
    }

    // MARK: - Hero Card

    private var heroSafeToSpendCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(PulseTheme.emeraldBright)
                            .frame(width: 7, height: 7)
                        Text(store.t("SAFE TO SPEND", "当前可安全支配余额"))
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.8)
                            .foregroundColor(Color.white.opacity(0.75))
                    }
                    Text(store.formatMoney(store.safeToSpend, decimals: 0))
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(store.t("SAVED / YR", "年已省金额"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color.white.opacity(0.68))
                    Text(store.formatMoney(store.totalAnnualSavingsClaimed, decimals: 0))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(PulseTheme.emeraldBright)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(PulseTheme.emeraldBright.opacity(0.18)))
                }
            }

            // Cash flow progress ratio bar
            VStack(alignment: .leading, spacing: 6) {
                let ratio = store.monthlyIncome > 0
                    ? min(max(store.monthlySpend / store.monthlyIncome, 0), 1.0)
                    : 0.5
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [PulseTheme.emeraldBright, Color(hex: "38BDF8")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(geo.size.width * ratio, 12))
                    }
                }
                .frame(height: 7)

                HStack {
                    Text(store.t("Cashflow Savings Rate", "本月结余率"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.72))
                    Spacer()
                    Text("\(Int(store.savingsRatePercent.rounded()))%")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(store.savingsRatePercent >= 15 ? PulseTheme.emeraldBright : PulseTheme.amber)
                }
            }

            Divider().overlay(Color.white.opacity(0.14))

            HStack(spacing: 0) {
                heroKPI(
                    label: store.t("Month Spend", "本月已支出"),
                    value: store.formatMoney(store.monthlySpend, decimals: 0),
                    tint: .white
                )
                Divider().frame(height: 28).overlay(Color.white.opacity(0.15))
                heroKPI(
                    label: store.t("Monthly Subs", "月固定订阅"),
                    value: store.formatMoney(store.monthlyRecurringTotal, decimals: 0),
                    tint: Color(hex: "A5B4FC")
                )
                Divider().frame(height: 28).overlay(Color.white.opacity(0.15))
                heroKPI(
                    label: store.t("Net Worth", "当前净资产"),
                    value: store.formatCompact(store.netWorth),
                    tint: PulseTheme.emeraldBright
                )
            }
        }
        .padding(18)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(PulseTheme.heroGradient)
                Circle()
                    .fill(PulseTheme.emeraldBright.opacity(0.16))
                    .frame(width: 190, height: 190)
                    .blur(radius: 36)
                    .offset(x: 115, y: -70)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color(hex: "059669").opacity(0.18), radius: 16, x: 0, y: 8)
    }

    private func heroKPI(label: String, value: String, tint: Color) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(Color.white.opacity(0.65))
                .lineLimit(1)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Smart Rocket-Style Action Alerts Rail

    private var actionAlertsRail: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeaderRow(
                title: store.t("Radar Alerts", "智能省钱预警"),
                actionTitle: store.t("Review All", "全部查看"),
                action: onJumpToSubscriptions
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    if store.untrackedDetectedCount > 0 {
                        alertCard(
                            badge: store.t("AUTO-DETECTED", "新发现周期账单"),
                            badgeColor: PulseTheme.indigo,
                            icon: "dot.radiowaves.left.and.right",
                            title: store.t(
                                "\(store.untrackedDetectedCount) Untracked Recurring Bill(s)",
                                "侦测到 \(store.untrackedDetectedCount) 项未追踪订阅"
                            ),
                            detail: store.t(
                                "Found repeating charges in your history",
                                "本地引擎从流水识别出重复扣费，一键纳管"
                            ),
                            action: onOpenRecurringScan
                        )
                    }

                    ForEach(store.flaggedSubscriptions.prefix(4)) { sub in
                        if let hike = sub.priceIncreaseDelta {
                            alertCard(
                                badge: store.t("PRICE HIKE ↑", "悄悄涨价警告"),
                                badgeColor: PulseTheme.coral,
                                icon: "arrow.up.right.circle.fill",
                                title: "\(sub.name) +\(store.formatMoney(hike))\(sub.cycle.shortSuffix(store.language))",
                                detail: store.t(
                                    "Up from \(store.formatMoney(sub.previousAmount ?? 0)) · Tap to review",
                                    "原价 \(store.formatMoney(sub.previousAmount ?? 0)) · 点击查看取消指引"
                                ),
                                action: { onSelectSubscription(sub) }
                            )
                        } else if sub.status == .trialEnding {
                            alertCard(
                                badge: store.t("TRIAL ENDING", "试用即将扣费"),
                                badgeColor: Color(hex: "EA580C"),
                                icon: "hourglass.bottomhalf.filled",
                                title: "\(sub.name) · \(L10n.relativeDays(until: sub.nextBillingDate, lang: store.language))",
                                detail: store.t(
                                    "Auto-charges \(store.formatMoney(sub.amount)) unless canceled",
                                    "到期将自动扣费 \(store.formatMoney(sub.amount))，及时取消"
                                ),
                                action: { onSelectSubscription(sub) }
                            )
                        } else {
                            alertCard(
                                badge: store.t("LOW USAGE", "疑似闲置订阅"),
                                badgeColor: PulseTheme.amber,
                                icon: "scissors",
                                title: "\(sub.name) · \(store.formatMoney(sub.annualCost, decimals: 0))\(store.t("/yr", "/年"))",
                                detail: store.t(
                                    "Cancel to unlock instant annual savings",
                                    "取消即可立省年度固定开支"
                                ),
                                action: { onSelectSubscription(sub) }
                            )
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func alertCard(
        badge: String,
        badgeColor: Color,
        icon: String,
        title: String,
        detail: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.shared.light()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    StatusPill(text: badge, color: badgeColor, icon: icon)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PulseTheme.muted)
                }
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(PulseTheme.ink)
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(PulseTheme.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(width: 244, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(PulseTheme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(badgeColor.opacity(0.32), lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Quick Tools Grid

    private var quickToolsGrid: some View {
        HStack(spacing: 10) {
            quickToolButton(
                title: store.t("Import CSV", "导入账单"),
                subtitle: store.t("Bank / Card", "支持银行CSV"),
                icon: "doc.text.magnifyingglass",
                color: PulseTheme.indigo,
                action: onOpenCSVImport
            )
            quickToolButton(
                title: store.t("Scan Bills", "订阅扫描"),
                subtitle: store.untrackedDetectedCount > 0
                    ? store.t("\(store.untrackedDetectedCount) found", "发现 \(store.untrackedDetectedCount) 项")
                    : store.t("AI Radar", "智能侦测"),
                icon: "dot.radiowaves.left.and.right",
                color: PulseTheme.emerald,
                action: onOpenRecurringScan
            )
            quickToolButton(
                title: store.t("Log Entry", "记一笔"),
                subtitle: store.t("Quick Add", "极速记账"),
                icon: "plus.circle.fill",
                color: PulseTheme.sky,
                action: onOpenAddTransaction
            )
        }
    }

    private func quickToolButton(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.shared.light()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(color.opacity(0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(color)
                }
                Text(title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(PulseTheme.ink)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(PulseTheme.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PulseTheme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(PulseTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Upcoming Bills Rail

    private var upcomingBillsSection: some View {
        let upcoming = store.upcomingBills(withinDays: 21)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeaderRow(
                title: store.t("Upcoming Renewals", "近期扣费日历"),
                actionTitle: store.t("Calendar", "查看全部"),
                action: onJumpToSubscriptions
            )

            if upcoming.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(PulseTheme.emerald)
                    Text(store.t("No renewals in the next 21 days!", "未来 21 天内暂无自动续费扣款！"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(PulseTheme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .pulseCard(padding: 14, cornerRadius: 16)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(upcoming.prefix(8)) { sub in
                            Button {
                                HapticsManager.shared.light()
                                onSelectSubscription(sub)
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(sub.brandColor.opacity(0.15))
                                                .frame(width: 34, height: 34)
                                            Image(systemName: sub.iconSymbol)
                                                .font(.system(size: 15, weight: .semibold))
                                                .foregroundColor(sub.brandColor)
                                        }
                                        Spacer()
                                        Text(L10n.relativeDays(until: sub.nextBillingDate, lang: store.language))
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(sub.status == .trialEnding ? PulseTheme.coral : PulseTheme.muted)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(PulseTheme.elevatedSurface))
                                    }

                                    Text(sub.name)
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(PulseTheme.ink)
                                        .lineLimit(1)

                                    Text(store.formatMoney(sub.amount))
                                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(PulseTheme.ink)
                                }
                                .padding(12)
                                .frame(width: 146, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(PulseTheme.card)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(PulseTheme.border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    // MARK: - Recent Transactions Card

    private var recentTransactionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(
                title: store.t("Recent Activity", "近期消费流水"),
                actionTitle: store.t("See All", "全部流水"),
                action: onJumpToBudgets
            )

            VStack(spacing: 0) {
                let recent = Array(store.transactions.prefix(6))
                if recent.isEmpty {
                    Text(store.t("No transactions yet. Tap + or import a bank CSV.", "暂无流水，点击右上角 + 记账或导入银行账单。"))
                        .font(.system(size: 13))
                        .foregroundColor(PulseTheme.muted)
                        .padding(.vertical, 12)
                } else {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { idx, tx in
                        TransactionRowView(transaction: tx)
                        if idx < recent.count - 1 {
                            Divider().overlay(PulseTheme.border.opacity(0.7)).padding(.leading, 48)
                        }
                    }
                }
            }
            .pulseCard(padding: 14, cornerRadius: 18)
        }
    }
}

struct TransactionRowView: View {
    @EnvironmentObject var store: FinanceStore
    let transaction: TransactionItem

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(transaction.category.color.opacity(0.14))
                    .frame(width: 38, height: 38)
                Image(systemName: transaction.category.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(transaction.category.color)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(transaction.merchant)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PulseTheme.ink)
                        .lineLimit(1)
                    if transaction.isRecurring {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(PulseTheme.indigo)
                    }
                }
                HStack(spacing: 6) {
                    Text(transaction.category.title(store.language))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(PulseTheme.muted)
                    Text("·")
                        .foregroundColor(PulseTheme.muted)
                    Text(L10n.shortDate(transaction.date, lang: store.language))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(PulseTheme.muted)
                }
            }

            Spacer(minLength: 6)

            Text(
                transaction.type == .income
                    ? store.formatMoney(transaction.amount, signed: true)
                    : "-\(store.formatMoney(transaction.amount))"
            )
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundColor(transaction.type == .income ? PulseTheme.emerald : PulseTheme.ink)
        }
        .padding(.vertical, 8)
    }
}
