import SwiftUI
import UIKit

enum SubscriptionsSegment: String, CaseIterable, Identifiable {
    case active
    case calendar
    case negotiate
    case canceled

    var id: String { rawValue }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .active: return L10n.t("Active", "订阅清单", lang)
        case .calendar: return L10n.t("Calendar", "账单日历", lang)
        case .negotiate: return L10n.t("Lower Bills", "砍价省钱", lang)
        case .canceled: return L10n.t("Saved", "已取消", lang)
        }
    }
}

struct SubscriptionsTabView: View {
    @EnvironmentObject var store: FinanceStore
    @State private var segment: SubscriptionsSegment = .active
    @State private var selectedNegotiation: NegotiationPlaybookItem? = nil

    var onOpenAddSubscription: () -> Void
    var onOpenRecurringScan: () -> Void
    var onSelectSubscription: (SubscriptionItem) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PulseTopBar(
                    title: store.t("Subscriptions", "订阅雷达"),
                    subtitle: store.t("Track, Cancel & Lower Recurring Bills", "自动识别 · 续费预警 · 一键砍单"),
                    onAddTap: onOpenAddSubscription
                )

                summaryBannerCard

                if store.untrackedDetectedCount > 0 {
                    detectedBanner
                }

                segmentPicker

                switch segment {
                case .active:
                    activeSubscriptionsList
                case .calendar:
                    BillCalendarView(onSelectSubscription: onSelectSubscription)
                case .negotiate:
                    negotiationPlaybooksSection
                case .canceled:
                    canceledSavingsSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(PulseTheme.canvas.ignoresSafeArea())
        .scrollIndicators(.hidden)
        .sheet(item: $selectedNegotiation) { item in
            NegotiationDetailSheet(item: item)
                .environmentObject(store)
        }
    }

    // MARK: - Summary Banner

    private var summaryBannerCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(store.t("MONTHLY RECURRING", "每月固定订阅"))
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundColor(PulseTheme.muted)
                Text(store.formatMoney(store.monthlyRecurringTotal))
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(PulseTheme.ink)
                Text(store.t(
                    "\(store.formatMoney(store.annualRecurringTotal, decimals: 0))/yr across \(store.activeSubscriptions.count) active",
                    "折合 \(store.formatMoney(store.annualRecurringTotal, decimals: 0))/年 · 共 \(store.activeSubscriptions.count) 项"
                ))
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(PulseTheme.muted)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                Text(store.t("CLAIMED SAVINGS", "今年已省"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
                Text(store.formatMoney(store.totalAnnualSavingsClaimed, decimals: 0))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white)
                Text(store.t("+\(store.formatMoney(store.potentialMonthlySavings * 12, decimals: 0)) potential", "还可省 \(store.formatMoney(store.potentialMonthlySavings * 12, decimals: 0))"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.9))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PulseTheme.savingsBannerGradient)
            )
        }
        .pulseCard(padding: 16, cornerRadius: 20)
    }

    private var detectedBanner: some View {
        Button {
            HapticsManager.shared.light()
            onOpenRecurringScan()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(PulseTheme.indigo.opacity(0.16))
                        .frame(width: 38, height: 38)
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(PulseTheme.indigo)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.t(
                        "Found \(store.untrackedDetectedCount) untracked recurring charge(s)",
                        "侦测到 \(store.untrackedDetectedCount) 项未追踪的重复扣费"
                    ))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(PulseTheme.ink)
                    Text(store.t("Tap to inspect and add to your radar", "点击一键核验并加入续费雷达"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(PulseTheme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(PulseTheme.indigo)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PulseTheme.indigo.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(PulseTheme.indigo.opacity(0.30), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var segmentPicker: some View {
        HStack(spacing: 6) {
            ForEach(SubscriptionsSegment.allCases) { item in
                let isSelected = segment == item
                Button {
                    HapticsManager.shared.selection()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        segment = item
                    }
                } label: {
                    Text(item.title(store.language))
                        .font(.system(size: 12, weight: isSelected ? .bold : .semibold))
                        .foregroundColor(isSelected ? .white : PulseTheme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(isSelected ? PulseTheme.ink : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(PulseTheme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(PulseTheme.border, lineWidth: 1)
        )
    }

    // MARK: - Active Subscriptions List

    private var activeSubscriptionsList: some View {
        VStack(spacing: 10) {
            if store.activeSubscriptions.isEmpty {
                emptyStateCard(
                    icon: "sparkles",
                    title: store.t("All Clear!", "暂无活跃订阅"),
                    subtitle: store.t("Tap + to track a subscription or scan your imported bank CSV.", "点击右上角 + 添加订阅，或通过 CSV 账单自动侦测。")
                )
            } else {
                ForEach(store.activeSubscriptions) { sub in
                    Button {
                        HapticsManager.shared.light()
                        onSelectSubscription(sub)
                    } label: {
                        SubscriptionRowCard(subscription: sub)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Bill Negotiation Playbooks

    private var negotiationPlaybooksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "phone.badge.checkmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(PulseTheme.indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.t("DIY Bill Lowering Toolkit", "账单砍价实战工具箱"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(PulseTheme.ink)
                    Text(store.t(
                        "Proven retention scripts — keep 100% of your savings with zero 40% commission fees.",
                        "内置运营商/保险续约挽留谈判话术，0 抽成，省下的每一分都归你自己。"
                    ))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(PulseTheme.muted)
                }
            }
            .pulseCard(padding: 14, cornerRadius: 16)

            ForEach(store.negotiations) { item in
                Button {
                    HapticsManager.shared.light()
                    selectedNegotiation = item
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(item.color.opacity(0.14))
                                .frame(width: 44, height: 44)
                            Image(systemName: item.iconSymbol)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(item.color)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(item.providerName)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(PulseTheme.ink)
                                    .lineLimit(1)
                                StatusPill(text: item.status.label(store.language), color: item.status.color)
                            }
                            Text(
                                item.status == .saved
                                ? store.t(
                                    "Saving \(store.formatMoney(item.achievedMonthlySavings * 12, decimals: 0))/yr",
                                    "已实现每年省 \(store.formatMoney(item.achievedMonthlySavings * 12, decimals: 0))"
                                )
                                : store.t(
                                    "Current \(store.formatMoney(item.currentMonthlyBill))/mo · Est. save \(store.formatMoney(item.estimatedMonthlySavings * 12, decimals: 0))/yr",
                                    "当前 \(store.formatMoney(item.currentMonthlyBill))/月 · 预计可年省 \(store.formatMoney(item.estimatedMonthlySavings * 12, decimals: 0))"
                                )
                            )
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(item.status == .saved ? PulseTheme.emerald : PulseTheme.muted)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(PulseTheme.muted)
                    }
                    .pulseCard(padding: 14, cornerRadius: 18)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Canceled Savings Hall

    private var canceledSavingsSection: some View {
        VStack(spacing: 12) {
            if store.canceledSubscriptions.isEmpty {
                emptyStateCard(
                    icon: "scissors",
                    title: store.t("No Canceled Subscriptions Yet", "还没有已取消的订阅"),
                    subtitle: store.t("Open any active subscription to view its cancellation guide and claim your annual savings.", "点击任意活跃订阅查看取消步骤，标记取消后即可累计年度省钱战绩。")
                )
            } else {
                ForEach(store.canceledSubscriptions) { sub in
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(PulseTheme.emerald.opacity(0.14))
                                .frame(width: 42, height: 42)
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(PulseTheme.emerald)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(sub.name)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(PulseTheme.ink)
                            Text(store.t(
                                "Saving \(store.formatMoney(sub.annualCost, decimals: 0))/yr",
                                "每年为你省下 \(store.formatMoney(sub.annualCost, decimals: 0))"
                            ))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PulseTheme.emerald)
                        }
                        Spacer()
                        Button {
                            store.reactivateSubscription(sub.id)
                        } label: {
                            Text(store.t("Restore", "恢复"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(PulseTheme.muted)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(PulseTheme.elevatedSurface))
                        }
                    }
                    .pulseCard(padding: 14, cornerRadius: 18)
                }
            }
        }
    }

    private func emptyStateCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .semibold))
                .foregroundColor(PulseTheme.emerald)
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(PulseTheme.ink)
            Text(subtitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(PulseTheme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .pulseCard(padding: 24, cornerRadius: 18)
    }
}

struct SubscriptionRowCard: View {
    @EnvironmentObject var store: FinanceStore
    let subscription: SubscriptionItem

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(subscription.brandColor.opacity(0.14))
                    .frame(width: 44, height: 44)
                Image(systemName: subscription.iconSymbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(subscription.brandColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(subscription.name)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(PulseTheme.ink)
                        .lineLimit(1)

                    if let hike = subscription.priceIncreaseDelta {
                        StatusPill(
                            text: "+\(store.formatMoney(hike, decimals: 0)) ↑",
                            color: PulseTheme.coral
                        )
                    } else if subscription.status != .active {
                        StatusPill(
                            text: subscription.status.label(store.language),
                            color: subscription.status.color
                        )
                    }
                }

                HStack(spacing: 6) {
                    Text(L10n.shortDate(subscription.nextBillingDate, lang: store.language))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(PulseTheme.muted)
                    Text("·")
                        .foregroundColor(PulseTheme.muted)
                    Text(L10n.relativeDays(until: subscription.nextBillingDate, lang: store.language))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(subscription.status == .trialEnding ? PulseTheme.coral : PulseTheme.muted)
                }
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 2) {
                Text(store.formatMoney(subscription.amount))
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(PulseTheme.ink)
                Text(subscription.cycle.title(store.language))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(PulseTheme.muted)
            }
        }
        .pulseCard(padding: 14, cornerRadius: 18)
    }
}

// MARK: - Subscription Detail & Cancellation Concierge Sheet

struct SubscriptionDetailSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    let subscription: SubscriptionItem

    @State private var reminderDays: Int
    @State private var status: SubscriptionStatus
    @State private var showDeleteConfirm = false

    init(subscription: SubscriptionItem) {
        self.subscription = subscription
        _reminderDays = State(initialValue: subscription.reminderDaysBefore)
        _status = State(initialValue: subscription.status)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Header Brand & Impact Card
                    VStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(subscription.brandColor.opacity(0.15))
                                .frame(width: 60, height: 60)
                            Image(systemName: subscription.iconSymbol)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(subscription.brandColor)
                        }

                        Text(subscription.name)
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundColor(PulseTheme.ink)

                        HStack(spacing: 8) {
                            StatusPill(text: status.label(store.language), color: status.color)
                            if let hike = subscription.priceIncreaseDelta {
                                StatusPill(
                                    text: store.t(
                                        "Price hiked +\(store.formatMoney(hike))",
                                        "已涨价 +\(store.formatMoney(hike))"
                                    ),
                                    color: PulseTheme.coral,
                                    icon: "arrow.up.right"
                                )
                            }
                        }

                        HStack(spacing: 0) {
                            statCell(
                                label: store.t("Per Cycle", "单期费用"),
                                value: "\(store.formatMoney(subscription.amount))\(subscription.cycle.shortSuffix(store.language))"
                            )
                            Divider().frame(height: 30)
                            statCell(
                                label: store.t("Annual Cost", "全年折合"),
                                value: store.formatMoney(subscription.annualCost, decimals: 0)
                            )
                            Divider().frame(height: 30)
                            statCell(
                                label: store.t("Next Bill", "下次扣费"),
                                value: L10n.shortDate(subscription.nextBillingDate, lang: store.language)
                            )
                        }
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .pulseCard(padding: 18, cornerRadius: 22)

                    // Status & Reminder Controls
                    VStack(alignment: .leading, spacing: 14) {
                        Text(store.t("Radar Status & Alert", "雷达状态与提醒"))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(PulseTheme.ink)

                        Picker("Status", selection: $status) {
                            Text(SubscriptionStatus.active.label(store.language)).tag(SubscriptionStatus.active)
                            Text(SubscriptionStatus.trialEnding.label(store.language)).tag(SubscriptionStatus.trialEnding)
                            Text(SubscriptionStatus.reviewNeeded.label(store.language)).tag(SubscriptionStatus.reviewNeeded)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: status) { newStatus in
                            var updated = subscription
                            updated.status = newStatus
                            store.updateSubscription(updated)
                        }

                        HStack {
                            Label(store.t("Remind Before Renewal", "续费前提醒"), systemImage: "bell.badge.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PulseTheme.ink)
                            Spacer()
                            Picker("Reminder", selection: $reminderDays) {
                                Text(store.t("Off", "关闭")).tag(0)
                                Text(store.t("1 day", "提前 1 天")).tag(1)
                                Text(store.t("3 days", "提前 3 天")).tag(3)
                                Text(store.t("7 days", "提前 7 天")).tag(7)
                            }
                            .pickerStyle(.menu)
                            .onChange(of: reminderDays) { newDays in
                                var updated = subscription
                                updated.reminderDaysBefore = newDays
                                store.updateSubscription(updated)
                            }
                        }
                    }
                    .pulseCard()

                    // Cancellation Concierge Guide
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label(store.t("Cancellation Playbook", "取消订阅指南"), systemImage: "scissors")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(PulseTheme.ink)
                            Spacer()
                            Text(store.t("Save \(store.formatMoney(subscription.annualCost, decimals: 0))/yr", "可省 \(store.formatMoney(subscription.annualCost, decimals: 0))/年"))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(PulseTheme.emerald)
                        }

                        Text(subscription.cancellationSteps(store.language))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(PulseTheme.muted)
                            .lineSpacing(4)

                        if let urlStr = subscription.cancellationURL, let url = URL(string: urlStr) {
                            Link(destination: url) {
                                HStack {
                                    Image(systemName: "safari.fill")
                                    Text(store.t("Open Official Manage / Cancel Page", "直达官方取消/管理页面"))
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                }
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(PulseTheme.indigo)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(PulseTheme.indigo.opacity(0.10))
                                )
                            }
                        }
                    }
                    .pulseCard()

                    // Action CTA Buttons
                    if subscription.status != .canceled {
                        Button {
                            store.cancelSubscription(subscription.id)
                            dismiss()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                Text(store.t(
                                    "Mark as Canceled & Claim \(store.formatMoney(subscription.annualCost, decimals: 0))/yr",
                                    "标记已取消 · 计入年省 \(store.formatMoney(subscription.annualCost, decimals: 0))"
                                ))
                            }
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(PulseTheme.emerald)
                            )
                        }
                    }

                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Text(store.t("Delete Record Permanently", "永久删除此订阅记录"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PulseTheme.coral)
                            .padding(.vertical, 8)
                    }
                }
                .padding(16)
            }
            .background(PulseTheme.canvas.ignoresSafeArea())
            .navigationTitle(store.t("Subscription Detail", "订阅详情"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.t("Done", "完成")) { dismiss() }
                }
            }
            .alert(store.t("Delete Subscription?", "确认删除订阅？"), isPresented: $showDeleteConfirm) {
                Button(store.t("Cancel", "取消"), role: .cancel) {}
                Button(store.t("Delete", "删除"), role: .destructive) {
                    store.deleteSubscription(subscription.id)
                    dismiss()
                }
            }
        }
    }

    private func statCell(label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(PulseTheme.muted)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(PulseTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Bill Negotiation Playbook Sheet

struct NegotiationDetailSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    let item: NegotiationPlaybookItem

    @State private var monthlySavedDisplay: Double
    @State private var copied = false

    init(item: NegotiationPlaybookItem) {
        self.item = item
        let initial = item.achievedMonthlySavings > 0 ? item.achievedMonthlySavings : item.estimatedMonthlySavings
        _monthlySavedDisplay = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(item.color.opacity(0.15))
                                .frame(width: 50, height: 50)
                            Image(systemName: item.iconSymbol)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(item.color)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.providerName)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(PulseTheme.ink)
                            Text("\(item.category(store.language)) · \(store.formatMoney(item.currentMonthlyBill))\(store.t("/mo", "/月"))")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(PulseTheme.muted)
                        }
                    }
                    .pulseCard()

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label(store.t("Retention Call / Chat Script", "高成功率砍价话术模板"), systemImage: "text.bubble.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(PulseTheme.ink)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = item.script(store.language)
                                HapticsManager.shared.success()
                                copied = true
                            } label: {
                                Label(
                                    copied ? store.t("Copied!", "已复制") : store.t("Copy", "一键复制"),
                                    systemImage: copied ? "checkmark" : "doc.on.doc"
                                )
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(PulseTheme.indigo)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(PulseTheme.indigo.opacity(0.12)))
                            }
                        }

                        Text(item.script(store.language))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(PulseTheme.ink)
                            .lineSpacing(4)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(PulseTheme.elevatedSurface)
                            )
                    }
                    .pulseCard()

                    VStack(alignment: .leading, spacing: 12) {
                        Text(store.t("Log Your Monthly Savings", "记录你谈下的月省金额"))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(PulseTheme.ink)

                        HStack {
                            Text(store.formatMoney(monthlySavedDisplay))
                                .font(.system(size: 24, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(PulseTheme.emerald)
                            Text(store.t("/mo  (\(store.formatMoney(monthlySavedDisplay * 12, decimals: 0))/yr)", "/月（年省 \(store.formatMoney(monthlySavedDisplay * 12, decimals: 0))）"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(PulseTheme.muted)
                        }

                        Slider(value: $monthlySavedDisplay, in: 5...max(item.currentMonthlyBill * 0.7, 30), step: 1)
                            .tint(PulseTheme.emerald)

                        Button {
                            var updated = item
                            updated.status = .saved
                            updated.achievedMonthlySavings = monthlySavedDisplay
                            store.updateNegotiation(updated)
                            dismiss()
                        } label: {
                            Text(store.t("Save Negotiated Rate!", "确认记录降费战果！"))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(PulseTheme.emerald)
                                )
                        }
                    }
                    .pulseCard()
                }
                .padding(16)
            }
            .background(PulseTheme.canvas.ignoresSafeArea())
            .navigationTitle(store.t("Lower This Bill", "账单砍价攻略"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.t("Close", "关闭")) { dismiss() }
                }
            }
        }
    }
}
