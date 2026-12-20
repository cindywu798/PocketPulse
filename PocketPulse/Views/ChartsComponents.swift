import SwiftUI
import Charts

// MARK: - 1. Spending Pace Comparison Chart (This Month vs Last Month)

struct SpendingPaceChartView: View {
    @EnvironmentObject var store: FinanceStore

    private var deltaVsLastMonth: Double {
        store.monthlySpend - store.previousMonthSpendToDate
    }

    private var isUnderPace: Bool {
        deltaVsLastMonth <= 0
    }

    var body: some View {
        let series = store.spendingPaceSeries
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.t("Spending Pace", "本月消费节奏"))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(PulseTheme.ink)
                    Text(
                        isUnderPace
                        ? store.t(
                            "\(store.formatMoney(abs(deltaVsLastMonth), decimals: 0)) under last month's pace",
                            "比上月同期少花 \(store.formatMoney(abs(deltaVsLastMonth), decimals: 0))"
                        )
                        : store.t(
                            "\(store.formatMoney(abs(deltaVsLastMonth), decimals: 0)) above last month's pace",
                            "比上月同期多花 \(store.formatMoney(abs(deltaVsLastMonth), decimals: 0))"
                        )
                    )
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(isUnderPace ? PulseTheme.emerald : PulseTheme.coral)
                }
                Spacer()
                HStack(spacing: 10) {
                    legendDot(color: PulseTheme.emerald, label: store.t("This Mo", "本月"))
                    legendDot(color: PulseTheme.muted.opacity(0.6), label: store.t("Last Mo", "上月"))
                }
            }

            Chart {
                ForEach(series) { pt in
                    LineMark(
                        x: .value("Day", pt.day),
                        y: .value("LastMonth", store.currency.fromCanonical(pt.previousMonthTotal)),
                        series: .value("Series", "Last")
                    )
                    .foregroundStyle(PulseTheme.muted.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                    .interpolationMethod(.monotone)

                    if let cur = pt.currentMonthTotal {
                        AreaMark(
                            x: .value("Day", pt.day),
                            y: .value("CurrentArea", store.currency.fromCanonical(cur))
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    (isUnderPace ? PulseTheme.emerald : PulseTheme.coral).opacity(0.24),
                                    (isUnderPace ? PulseTheme.emerald : PulseTheme.coral).opacity(0.01)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .interpolationMethod(.monotone)

                        LineMark(
                            x: .value("Day", pt.day),
                            y: .value("Current", store.currency.fromCanonical(cur)),
                            series: .value("Series", "Current")
                        )
                        .foregroundStyle(isUnderPace ? PulseTheme.emerald : PulseTheme.coral)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        .interpolationMethod(.monotone)
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: [1, 10, 20, 30]) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(PulseTheme.border)
                    AxisValueLabel {
                        if let d = value.as(Int.self) {
                            Text(store.language == .zh ? "\(d)日" : "D\(d)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(PulseTheme.muted)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(PulseTheme.border.opacity(0.7))
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            let canonical = store.currency.toCanonical(v)
                            Text(store.formatCompact(canonical))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(PulseTheme.muted)
                        }
                    }
                }
            }
            .frame(height: 165)
        }
        .pulseCard()
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(PulseTheme.muted)
        }
    }
}

// MARK: - 2. Pure SwiftUI Interactive Category Donut Ring (100% iOS 16+)

struct CategoryDonutChartView: View {
    @EnvironmentObject var store: FinanceStore
    let slices: [CategorySpendSlice]
    @State private var selectedCategory: SpendCategory? = nil

    private var activeSlice: CategorySpendSlice? {
        if let sel = selectedCategory {
            return slices.first(where: { $0.category == sel })
        }
        return slices.first
    }

    private var totalSpend: Double {
        slices.reduce(0) { $0 + $1.amount }
    }

    private func segmentRange(at index: Int) -> (start: CGFloat, end: CGFloat) {
        var cursor: CGFloat = 0
        for i in 0..<index {
            cursor += CGFloat(slices[i].percentage)
        }
        let end = min(cursor + CGFloat(slices[index].percentage), 1.0)
        return (cursor, max(end - 0.008, cursor))
    }

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(PulseTheme.elevatedSurface, lineWidth: 18)

                ForEach(Array(slices.enumerated()), id: \.element.id) { idx, slice in
                    let range = segmentRange(at: idx)
                    let isSelected = activeSlice?.category == slice.category
                    Circle()
                        .trim(from: range.start, to: range.end)
                        .stroke(
                            slice.category.color,
                            style: StrokeStyle(lineWidth: isSelected ? 21 : 17, lineCap: .butt)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selectedCategory)
                        .onTapGesture {
                            HapticsManager.shared.selection()
                            selectedCategory = slice.category
                        }
                }

                VStack(spacing: 2) {
                    if let active = activeSlice {
                        Text(active.category.title(store.language))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(PulseTheme.muted)
                            .lineLimit(1)
                        Text(store.formatMoney(active.amount, decimals: 0))
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(PulseTheme.ink)
                        Text("\(Int((active.percentage * 100).rounded()))%")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(active.category.color)
                    } else {
                        Text(store.t("No Spend", "暂无消费"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(PulseTheme.muted)
                    }
                }
                .padding(.horizontal, 12)
            }
            .frame(width: 136, height: 136)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(slices.prefix(5)) { slice in
                    Button {
                        HapticsManager.shared.selection()
                        selectedCategory = slice.category
                    } label: {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(slice.category.color)
                                .frame(width: 10, height: 10)
                            Text(slice.category.title(store.language))
                                .font(.system(size: 12, weight: activeSlice?.category == slice.category ? .bold : .medium))
                                .foregroundColor(PulseTheme.ink)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(store.formatMoney(slice.amount, decimals: 0))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(PulseTheme.ink)
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - 3. 6-Month Net Worth Trajectory Chart (Swift Charts)

struct NetWorthTrendChartView: View {
    @EnvironmentObject var store: FinanceStore

    var body: some View {
        let history = store.netWorthHistory
        let values = history.map { store.currency.fromCanonical($0.netWorth) }
        let minVal = (values.min() ?? 0) * 0.92
        let maxVal = max((values.max() ?? 1000) * 1.05, minVal + 100)

        Chart {
            ForEach(history) { point in
                let displayY = store.currency.fromCanonical(point.netWorth)
                AreaMark(
                    x: .value("Month", point.label(store.language)),
                    yStart: .value("Baseline", minVal),
                    yEnd: .value("NetWorth", displayY)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [PulseTheme.emeraldBright.opacity(0.32), PulseTheme.emeraldBright.opacity(0.01)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("Month", point.label(store.language)),
                    y: .value("NetWorth", displayY)
                )
                .foregroundStyle(PulseTheme.emeraldBright)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                .interpolationMethod(.catmullRom)

                PointMark(
                    x: .value("Month", point.label(store.language)),
                    y: .value("NetWorth", displayY)
                )
                .foregroundStyle(PulseTheme.emeraldBright)
                .symbolSize(34)
            }
        }
        .chartYScale(domain: minVal...maxVal)
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.75))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.white.opacity(0.12))
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(store.formatCompact(store.currency.toCanonical(v)))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.7))
                    }
                }
            }
        }
        .frame(height: 148)
    }
}

// MARK: - 4. Interactive Recurring Bills Calendar

struct BillCalendarView: View {
    @EnvironmentObject var store: FinanceStore
    @State private var selectedDay: Int = Calendar.current.component(.day, from: Date())
    var onSelectSubscription: (SubscriptionItem) -> Void

    private var cal: Calendar { Calendar.current }
    private var now: Date { Date() }

    private var daysInMonth: Int {
        cal.range(of: .day, in: .month, for: now)?.count ?? 30
    }

    private var firstWeekdayOffset: Int {
        let comps = cal.dateComponents([.year, .month], from: now)
        let first = cal.date(from: comps) ?? now
        return (cal.component(.weekday, from: first) - 1)
    }

    private func bills(onDay day: Int) -> [SubscriptionItem] {
        store.activeSubscriptions.filter { sub in
            let subDay = cal.component(.day, from: sub.nextBillingDate)
            if sub.cycle == .monthly || sub.cycle == .weekly {
                return subDay == day
            }
            return cal.isDate(sub.nextBillingDate, equalTo: now, toGranularity: .month) && subDay == day
        }
    }

    private var weekdaySymbols: [String] {
        store.language == .zh
            ? ["日", "一", "二", "三", "四", "五", "六"]
            : ["S", "M", "T", "W", "T", "F", "S"]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L10n.monthYear(now, lang: store.language))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(PulseTheme.ink)
                Spacer()
                Text(store.t("Tap date to inspect", "点击日期查看扣费"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(PulseTheme.muted)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 8) {
                ForEach(weekdaySymbols, id: \.self) { sym in
                    Text(sym)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(PulseTheme.muted)
                        .frame(maxWidth: .infinity)
                }

                ForEach(0..<firstWeekdayOffset, id: \.self) { _ in
                    Color.clear.frame(height: 36)
                }

                ForEach(1...daysInMonth, id: \.self) { day in
                    let dayBills = bills(onDay: day)
                    let isSelected = selectedDay == day
                    let isToday = cal.component(.day, from: now) == day

                    Button {
                        HapticsManager.shared.selection()
                        selectedDay = day
                    } label: {
                        VStack(spacing: 3) {
                            Text("\(day)")
                                .font(.system(size: 13, weight: isSelected || isToday ? .bold : .medium, design: .rounded))
                                .foregroundColor(
                                    isSelected ? .white : (isToday ? PulseTheme.emerald : PulseTheme.ink)
                                )
                            HStack(spacing: 2) {
                                ForEach(dayBills.prefix(3)) { bill in
                                    Circle()
                                        .fill(isSelected ? Color.white : bill.brandColor)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .frame(height: 6)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(
                                    isSelected
                                        ? PulseTheme.emerald
                                        : (isToday ? PulseTheme.emerald.opacity(0.12) : Color.clear)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(PulseTheme.border)

            let selectedBills = bills(onDay: selectedDay)
            if selectedBills.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundColor(PulseTheme.emerald)
                    Text(store.t("No recurring bills due on day \(selectedDay).", "\(selectedDay)日暂无周期账单扣费。"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(PulseTheme.muted)
                }
                .padding(.vertical, 4)
            } else {
                VStack(spacing: 10) {
                    ForEach(selectedBills) { sub in
                        Button {
                            onSelectSubscription(sub)
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(sub.brandColor.opacity(0.15))
                                        .frame(width: 36, height: 36)
                                    Image(systemName: sub.iconSymbol)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(sub.brandColor)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sub.name)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(PulseTheme.ink)
                                    Text(sub.cycle.title(store.language))
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(PulseTheme.muted)
                                }
                                Spacer()
                                Text(store.formatMoney(sub.amount))
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(PulseTheme.ink)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(PulseTheme.muted)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(PulseTheme.elevatedSurface))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .pulseCard()
    }
}
