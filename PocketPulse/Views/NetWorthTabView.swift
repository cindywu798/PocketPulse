import SwiftUI

struct NetWorthTabView: View {
    @EnvironmentObject var store: FinanceStore
    @State private var showAddAccount = false
    @State private var showAddGoal = false
    @State private var editingAccount: FinancialAccount? = nil

    private var sixMonthGrowthPercent: Double {
        guard let first = store.netWorthHistory.first?.netWorth, abs(first) > 1 else { return 0 }
        return ((store.netWorth - first) / abs(first)) * 100.0
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PulseTopBar(
                    title: store.t("Net Worth & Goals", "净资产与目标"),
                    subtitle: store.t("Assets, Debts & Smart Savings", "资产负债全景与自动储蓄目标"),
                    onAddTap: { showAddAccount = true }
                )

                netWorthHeroCard

                assetsVsLiabilitiesBar

                savingsGoalsSection

                accountsSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(PulseTheme.canvas.ignoresSafeArea())
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showAddAccount) {
            AddAccountSheet().environmentObject(store)
        }
        .sheet(isPresented: $showAddGoal) {
            AddGoalSheet().environmentObject(store)
        }
        .sheet(item: $editingAccount) { acc in
            UpdateAccountBalanceSheet(account: acc).environmentObject(store)
        }
    }

    // MARK: - Net Worth Hero Card

    private var netWorthHeroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.t("TOTAL NET WORTH", "当前总净资产"))
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(Color.white.opacity(0.72))
                    Text(store.formatMoney(store.netWorth, decimals: 0))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.white)
                }

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: sixMonthGrowthPercent >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 11, weight: .bold))
                    Text(String(format: "%+.1f%%", sixMonthGrowthPercent))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundColor(sixMonthGrowthPercent >= 0 ? PulseTheme.emeraldBright : PulseTheme.coral)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill((sixMonthGrowthPercent >= 0 ? PulseTheme.emeraldBright : PulseTheme.coral).opacity(0.18))
                )
            }

            NetWorthTrendChartView()
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(PulseTheme.heroGradient)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 8)
    }

    // MARK: - Assets vs Liabilities Split

    private var assetsVsLiabilitiesBar: some View {
        let total = max(store.totalAssets + store.totalLiabilities, 1)
        let assetRatio = store.totalAssets / total

        return VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.t("Assets", "总资产"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PulseTheme.muted)
                    Text(store.formatMoney(store.totalAssets, decimals: 0))
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(PulseTheme.emerald)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.t("Liabilities", "总负债"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(PulseTheme.muted)
                    Text(store.formatMoney(store.totalLiabilities, decimals: 0))
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(PulseTheme.coral)
                }
            }

            GeometryReader { geo in
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(PulseTheme.emerald)
                        .frame(width: max(geo.size.width * assetRatio - 2, 0))
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(PulseTheme.coral)
                }
            }
            .frame(height: 9)
        }
        .pulseCard(padding: 15, cornerRadius: 18)
    }

    // MARK: - Savings Goals

    private var savingsGoalsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeaderRow(
                title: store.t("Autopilot Savings Goals", "目标储蓄罐"),
                actionTitle: store.t("+ New Goal", "+ 新目标"),
                action: { showAddGoal = true }
            )

            if store.goals.isEmpty {
                Text(store.t("Create a savings goal to track your emergency fund or next trip.", "创建一个应急金或旅行储蓄目标吧。"))
                    .font(.system(size: 13))
                    .foregroundColor(PulseTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pulseCard(padding: 16, cornerRadius: 16)
            } else {
                ForEach(store.goals) { goal in
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .stroke(goal.color.opacity(0.18), lineWidth: 5)
                                    .frame(width: 44, height: 44)
                                Circle()
                                    .trim(from: 0, to: goal.progress)
                                    .stroke(goal.color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 44, height: 44)
                                Image(systemName: goal.iconSymbol)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(goal.color)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(goal.title(store.language))
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(PulseTheme.ink)
                                Text(store.t(
                                    "\(store.formatMoney(goal.currentAmount, decimals: 0)) of \(store.formatMoney(goal.targetAmount, decimals: 0)) · \(Int((goal.progress * 100).rounded()))%",
                                    "已存 \(store.formatMoney(goal.currentAmount, decimals: 0)) / 目标 \(store.formatMoney(goal.targetAmount, decimals: 0)) · \(Int((goal.progress * 100).rounded()))%"
                                ))
                                .font(.system(size: 12, weight: .medium))
                                .monospacedDigit()
                                .foregroundColor(PulseTheme.muted)
                            }

                            Spacer(minLength: 4)

                            Button {
                                store.depositToGoal(goal.id, canonicalAmount: 100)
                            } label: {
                                Text("+\(store.formatMoney(100, decimals: 0))")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(goal.color)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(goal.color.opacity(0.13)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .pulseCard(padding: 14, cornerRadius: 18)
                }
            }
        }
    }

    // MARK: - Accounts List

    private var accountsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeaderRow(
                title: store.t("Accounts (Tap Balance to Update)", "资产与负债账户（点击更新余额）"),
                actionTitle: store.t("+ Account", "+ 添加账户"),
                action: { showAddAccount = true }
            )

            VStack(spacing: 10) {
                ForEach(store.accounts) { account in
                    Button {
                        HapticsManager.shared.light()
                        editingAccount = account
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(account.color.opacity(0.14))
                                    .frame(width: 42, height: 42)
                                Image(systemName: account.kind.icon)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(account.color)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(account.name)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(PulseTheme.ink)
                                HStack(spacing: 5) {
                                    Text("\(account.institution) ••\(account.lastFour)")
                                    if let apr = account.apr {
                                        Text("· \(String(format: "%.2f%%", apr)) \(account.kind.isLiability ? "APR" : "APY")")
                                    }
                                }
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(PulseTheme.muted)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(
                                    account.kind.isLiability
                                        ? "-\(store.formatMoney(account.balance, decimals: 0))"
                                        : store.formatMoney(account.balance, decimals: 0)
                                )
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(account.kind.isLiability ? PulseTheme.coral : PulseTheme.ink)

                                Text(account.kind.title(store.language))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(PulseTheme.muted)
                            }
                        }
                        .pulseCard(padding: 14, cornerRadius: 18)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct UpdateAccountBalanceSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    let account: FinancialAccount
    @State private var balanceText: String

    init(account: FinancialAccount) {
        self.account = account
        _balanceText = State(initialValue: "")
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text(account.name)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(PulseTheme.ink)
                    .padding(.top, 12)

                Text("\(account.institution) ••\(account.lastFour)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(PulseTheme.muted)

                HStack {
                    Text(store.currency.symbol)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(PulseTheme.muted)
                    TextField("0", text: $balanceText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(PulseTheme.ink)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PulseTheme.card))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(PulseTheme.border, lineWidth: 1))

                Button {
                    if let entered = Double(balanceText.replacingOccurrences(of: ",", with: "")) {
                        store.updateAccountBalance(account.id, newBalance: store.currency.toCanonical(entered))
                    }
                    dismiss()
                } label: {
                    Text(store.t("Update Balance", "更新账户余额"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PulseTheme.emerald))
                }

                Button(role: .destructive) {
                    store.deleteAccount(account.id)
                    dismiss()
                } label: {
                    Text(store.t("Remove Account", "删除该账户"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PulseTheme.coral)
                }

                Spacer()
            }
            .padding(20)
            .background(PulseTheme.canvas.ignoresSafeArea())
            .navigationTitle(store.t("Update Balance", "更新余额"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.t("Cancel", "取消")) { dismiss() }
                }
            }
            .onAppear {
                let displayVal = store.currency.fromCanonical(account.balance)
                balanceText = String(format: "%.0f", displayVal)
            }
        }
        .presentationDetents([.medium])
    }
}
