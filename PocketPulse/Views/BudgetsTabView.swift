import SwiftUI

enum BudgetsSegment: String, CaseIterable, Identifiable {
    case budgets
    case transactions

    var id: String { rawValue }

    func title(_ lang: AppLanguage) -> String {
        switch self {
        case .budgets: return L10n.t("Smart Budgets", "分类预算", lang)
        case .transactions: return L10n.t("Transactions", "全部流水", lang)
        }
    }
}

struct BudgetsTabView: View {
    @EnvironmentObject var store: FinanceStore
    @State private var segment: BudgetsSegment = .budgets
    @State private var searchText: String = ""
    @State private var selectedCategoryFilter: SpendCategory? = nil
    @State private var recurringOnly: Bool = false
    @State private var editingBudget: BudgetCategoryLimit? = nil

    var onOpenAddTransaction: () -> Void
    var onOpenCSVImport: () -> Void

    private var filteredTransactions: [TransactionItem] {
        store.transactions.filter { tx in
            if recurringOnly && !tx.isRecurring { return false }
            if let filterCat = selectedCategoryFilter, tx.category != filterCat { return false }
            if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                let q = searchText.lowercased()
                return tx.merchant.lowercased().contains(q)
                    || tx.note.lowercased().contains(q)
                    || tx.category.title(store.language).lowercased().contains(q)
            }
            return true
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PulseTopBar(
                    title: store.t("Budgets & Spend", "预算与流水"),
                    subtitle: L10n.monthYear(Date(), lang: store.language),
                    onAddTap: onOpenAddTransaction
                )

                segmentSwitch

                if segment == .budgets {
                    budgetsOverviewCard
                    categoryDonutCard
                    categoryBudgetsList
                } else {
                    transactionsLedgerSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(PulseTheme.canvas.ignoresSafeArea())
        .scrollIndicators(.hidden)
        .sheet(item: $editingBudget) { limit in
            EditBudgetLimitSheet(budget: limit)
                .environmentObject(store)
        }
    }

    private var segmentSwitch: some View {
        HStack(spacing: 6) {
            ForEach(BudgetsSegment.allCases) { item in
                let isSelected = segment == item
                Button {
                    HapticsManager.shared.selection()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        segment = item
                    }
                } label: {
                    Text(item.title(store.language))
                        .font(.system(size: 13, weight: isSelected ? .bold : .semibold))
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
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(PulseTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PulseTheme.border, lineWidth: 1))
    }

    // MARK: - Budgets Overview Card

    private var budgetsOverviewCard: some View {
        let spent = store.totalBudgetedSpent
        let limit = max(store.totalBudgetLimit, 1)
        let ratio = min(spent / limit, 1.0)
        let remaining = store.totalBudgetLimit - spent
        let isOver = remaining < 0
        let barColor = isOver ? PulseTheme.coral : (ratio > 0.82 ? PulseTheme.amber : PulseTheme.emerald)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.t("FLEXIBLE BUDGET LEFT", "本月剩余弹性预算"))
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.6)
                        .foregroundColor(PulseTheme.muted)
                    Text(store.formatMoney(abs(remaining), decimals: 0))
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(isOver ? PulseTheme.coral : PulseTheme.ink)
                    Text(
                        isOver
                        ? store.t("Over monthly budget target", "已超出本月预算额度")
                        : store.t(
                            "\(store.formatMoney(store.dailyBudgetAllowance, decimals: 0))/day left for \(store.daysRemainingInMonth) days",
                            "未来 \(store.daysRemainingInMonth) 天日均可用 \(store.formatMoney(store.dailyBudgetAllowance, decimals: 0))"
                        )
                    )
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(isOver ? PulseTheme.coral : PulseTheme.emerald)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int((spent / limit * 100).rounded()))%")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(barColor)
                    Text("\(store.formatMoney(spent, decimals: 0)) / \(store.formatMoney(store.totalBudgetLimit, decimals: 0))")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundColor(PulseTheme.muted)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(PulseTheme.elevatedSurface)
                    Capsule()
                        .fill(barColor)
                        .frame(width: max(geo.size.width * ratio, 10))
                        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: ratio)
                }
            }
            .frame(height: 10)
        }
        .pulseCard()
    }

    private var categoryDonutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderRow(
                title: store.t("Spending Breakdown", "本月消费构成"),
                actionTitle: store.t("Import CSV", "导入账单"),
                action: onOpenCSVImport
            )
            CategoryDonutChartView(slices: store.categoryBreakdown)
        }
        .pulseCard()
    }

    private var categoryBudgetsList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeaderRow(
                title: store.t("Category Limits (Tap to Edit)", "分类预算限额（点击调整）")
            )

            ForEach(store.budgets) { budget in
                let spent = store.spentInCurrentMonth(for: budget.category)
                let ratio = budget.monthlyLimit > 0 ? spent / budget.monthlyLimit : 0
                let clamped = min(max(ratio, 0), 1.0)
                let tint: Color = ratio > 1.0 ? PulseTheme.coral : (ratio >= 0.82 ? PulseTheme.amber : PulseTheme.emerald)

                Button {
                    HapticsManager.shared.light()
                    editingBudget = budget
                } label: {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(budget.category.color.opacity(0.14))
                                    .frame(width: 36, height: 36)
                                Image(systemName: budget.category.icon)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(budget.category.color)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(budget.category.title(store.language))
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(PulseTheme.ink)
                                Text(
                                    ratio > 1.0
                                    ? store.t(
                                        "Over by \(store.formatMoney(spent - budget.monthlyLimit, decimals: 0))",
                                        "超支 \(store.formatMoney(spent - budget.monthlyLimit, decimals: 0))"
                                    )
                                    : store.t(
                                        "\(store.formatMoney(budget.monthlyLimit - spent, decimals: 0)) remaining",
                                        "剩余 \(store.formatMoney(budget.monthlyLimit - spent, decimals: 0))"
                                    )
                                )
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(tint)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(store.formatMoney(spent, decimals: 0))
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(PulseTheme.ink)
                                Text(store.t("of \(store.formatMoney(budget.monthlyLimit, decimals: 0))", "/ \(store.formatMoney(budget.monthlyLimit, decimals: 0))"))
                                    .font(.system(size: 11, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundColor(PulseTheme.muted)
                            }
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(PulseTheme.elevatedSurface)
                                Capsule()
                                    .fill(tint)
                                    .frame(width: max(geo.size.width * clamped, spent > 0 ? 8 : 0))
                            }
                        }
                        .frame(height: 7)
                    }
                    .pulseCard(padding: 14, cornerRadius: 16)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Transactions Ledger

    private var transactionsLedgerSection: some View {
        VStack(spacing: 12) {
            // Search + CSV Import Bar
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PulseTheme.muted)
                    TextField(store.t("Search merchants or notes...", "搜索商户、分类或备注..."), text: $searchText)
                        .font(.system(size: 14))
                        .foregroundColor(PulseTheme.ink)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(PulseTheme.muted)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(PulseTheme.card))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PulseTheme.border, lineWidth: 1))

                Button {
                    HapticsManager.shared.light()
                    onOpenCSVImport()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.down")
                        Text("CSV")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(PulseTheme.indigo))
                }
            }

            // Filter Pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(
                        label: store.t("All", "全部"),
                        isSelected: selectedCategoryFilter == nil && !recurringOnly
                    ) {
                        selectedCategoryFilter = nil
                        recurringOnly = false
                    }

                    filterChip(
                        label: store.t("Recurring", "周期扣费"),
                        isSelected: recurringOnly
                    ) {
                        recurringOnly.toggle()
                    }

                    ForEach(SpendCategory.allCases) { cat in
                        filterChip(
                            label: cat.title(store.language),
                            isSelected: selectedCategoryFilter == cat
                        ) {
                            selectedCategoryFilter = (selectedCategoryFilter == cat) ? nil : cat
                        }
                    }
                }
            }

            // Ledger Rows
            VStack(spacing: 0) {
                if filteredTransactions.isEmpty {
                    Text(store.t("No matching transactions.", "未找到匹配的消费记录。"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(PulseTheme.muted)
                        .padding(.vertical, 24)
                        .frame(maxWidth: .infinity)
                } else {
                    ForEach(Array(filteredTransactions.enumerated()), id: \.element.id) { idx, tx in
                        HStack(spacing: 8) {
                            TransactionRowView(transaction: tx)
                            Button {
                                store.deleteTransaction(tx.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(PulseTheme.muted.opacity(0.6))
                                    .padding(6)
                            }
                            .buttonStyle(.plain)
                        }
                        if idx < filteredTransactions.count - 1 {
                            Divider().overlay(PulseTheme.border.opacity(0.7)).padding(.leading, 48)
                        }
                    }
                }
            }
            .pulseCard(padding: 14, cornerRadius: 18)
        }
    }

    private func filterChip(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            HapticsManager.shared.selection()
            action()
        } label: {
            Text(label)
                .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                .foregroundColor(isSelected ? .white : PulseTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? PulseTheme.emerald : PulseTheme.card)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(isSelected ? Color.clear : PulseTheme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct EditBudgetLimitSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss
    let budget: BudgetCategoryLimit
    @State private var limitCanonical: Double

    init(budget: BudgetCategoryLimit) {
        self.budget = budget
        _limitCanonical = State(initialValue: budget.monthlyLimit)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(budget.category.color.opacity(0.15))
                        .frame(width: 60, height: 60)
                    Image(systemName: budget.category.icon)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(budget.category.color)
                }
                .padding(.top, 12)

                Text(budget.category.title(store.language))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(PulseTheme.ink)

                Text(store.formatMoney(limitCanonical, decimals: 0))
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(PulseTheme.emerald)

                Slider(value: $limitCanonical, in: 30...2500, step: 10)
                    .tint(PulseTheme.emerald)
                    .padding(.horizontal, 8)

                HStack(spacing: 12) {
                    ForEach([100.0, 250.0, 400.0, 600.0], id: \.self) { preset in
                        Button {
                            HapticsManager.shared.selection()
                            limitCanonical = preset
                        } label: {
                            Text(store.formatMoney(preset, decimals: 0))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundColor(PulseTheme.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(PulseTheme.elevatedSurface))
                        }
                    }
                }

                Spacer()

                Button {
                    store.updateBudgetLimit(for: budget.category, newLimit: limitCanonical)
                    dismiss()
                } label: {
                    Text(store.t("Save Monthly Limit", "保存月度限额"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PulseTheme.emerald))
                }
            }
            .padding(20)
            .background(PulseTheme.canvas.ignoresSafeArea())
            .navigationTitle(store.t("Adjust Budget", "调整分类预算"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.t("Cancel", "取消")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
