import SwiftUI
import UniformTypeIdentifiers

// MARK: - 1. Add Transaction Sheet (Quick Entry + Live Auto-Categorization)

struct AddTransactionSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    @State private var txType: TransactionType = .expense
    @State private var merchant: String = ""
    @State private var amountText: String = ""
    @State private var category: SpendCategory = .dining
    @State private var date: Date = Date()
    @State private var isRecurring: Bool = false
    @State private var note: String = ""

    private var canSave: Bool {
        guard let val = Double(amountText.replacingOccurrences(of: ",", with: "")), val > 0 else { return false }
        return !merchant.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(store.t("Type", "类型"), selection: $txType) {
                        Text(TransactionType.expense.label(store.language)).tag(TransactionType.expense)
                        Text(TransactionType.income.label(store.language)).tag(TransactionType.income)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: txType) { newType in
                        if newType == .income {
                            category = .income
                        } else if category == .income {
                            category = .dining
                        }
                    }

                    HStack {
                        Text(store.currency.symbol)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(PulseTheme.muted)
                        TextField("0.00", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                    }
                    .padding(.vertical, 4)

                    TextField(store.t("Merchant (e.g. Trader Joe's, Netflix)", "商户名称（如 瑞幸咖啡、Netflix）"), text: $merchant)
                        .onChange(of: merchant) { newName in
                            if txType == .expense && newName.count >= 3 {
                                let guessed = CSVStatementParser.guessCategory(for: newName)
                                if guessed != .income {
                                    category = guessed
                                }
                            }
                        }
                }

                Section(store.t("Details", "账单详情")) {
                    Picker(store.t("Category", "消费分类"), selection: $category) {
                        ForEach(txType == .income ? [.income, .savings] : SpendCategory.expenseCategories) { cat in
                            Label(cat.title(store.language), systemImage: cat.icon).tag(cat)
                        }
                    }

                    DatePicker(store.t("Date", "日期"), selection: $date, displayedComponents: .date)

                    Toggle(store.t("Recurring Charge", "标记为周期扣费"), isOn: $isRecurring)
                        .tint(PulseTheme.emerald)

                    TextField(store.t("Optional note...", "备注（可选）..."), text: $note)
                }
            }
            .navigationTitle(store.t("Log Transaction", "记一笔账单"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.t("Cancel", "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.t("Save", "保存")) {
                        guard let rawAmount = Double(amountText.replacingOccurrences(of: ",", with: "")) else { return }
                        let canonical = store.currency.toCanonical(rawAmount)
                        let tx = TransactionItem(
                            merchant: merchant.trimmingCharacters(in: .whitespaces),
                            amount: canonical,
                            date: date,
                            category: category,
                            type: txType,
                            accountId: store.accounts.first?.id,
                            note: note,
                            isRecurring: isRecurring,
                            isImported: false
                        )
                        store.addTransaction(tx)
                        dismiss()
                    }
                    .disabled(!canSave)
                    .fontWeight(.bold)
                }
            }
        }
    }
}

// MARK: - 2. Add Subscription Sheet (With Popular One-Tap Presets)

struct AddSubscriptionSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var amountText: String = ""
    @State private var cycle: BillingCycle = .monthly
    @State private var category: SpendCategory = .streaming
    @State private var nextDate: Date = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var status: SubscriptionStatus = .active
    @State private var reminderDays: Int = 3
    @State private var cancelURL: String = ""

    private struct Preset: Identifiable {
        let id = UUID()
        let name: String
        let usd: Double
        let cat: SpendCategory
        let icon: String
        let hex: String
    }

    private let presets: [Preset] = [
        Preset(name: "Claude Pro", usd: 20.00, cat: .software, icon: "sparkles", hex: "D97706"),
        Preset(name: "YouTube Premium", usd: 13.99, cat: .streaming, icon: "play.rectangle.fill", hex: "EF4444"),
        Preset(name: "Disney+ Bundle", usd: 16.99, cat: .streaming, icon: "tv.fill", hex: "2563EB"),
        Preset(name: "Notion Plus", usd: 10.00, cat: .software, icon: "doc.text.fill", hex: "334155"),
        Preset(name: "Gym Pass", usd: 49.00, cat: .fitness, icon: "dumbbell.fill", hex: "EC4899")
    ]

    private var canSave: Bool {
        guard let val = Double(amountText.replacingOccurrences(of: ",", with: "")), val > 0 else { return false }
        return !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(store.t("Quick Presets", "热门订阅一键填充")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(presets) { p in
                                Button {
                                    HapticsManager.shared.selection()
                                    name = p.name
                                    amountText = String(format: "%.2f", store.currency.fromCanonical(p.usd))
                                    category = p.cat
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: p.icon)
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(Color(hex: p.hex))
                                        Text(p.name)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(PulseTheme.ink)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(PulseTheme.elevatedSurface))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section(store.t("Subscription Info", "订阅信息")) {
                    TextField(store.t("Service Name (e.g. Hulu, Cursor)", "服务名称（如 网易云、Cursor）"), text: $name)

                    HStack {
                        Text(store.currency.symbol)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(PulseTheme.muted)
                        TextField("15.99", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }

                    Picker(store.t("Billing Cycle", "扣费周期"), selection: $cycle) {
                        ForEach(BillingCycle.allCases) { c in
                            Text(c.title(store.language)).tag(c)
                        }
                    }

                    Picker(store.t("Category", "分类"), selection: $category) {
                        ForEach(SpendCategory.expenseCategories) { cat in
                            Label(cat.title(store.language), systemImage: cat.icon).tag(cat)
                        }
                    }

                    DatePicker(store.t("Next Renewal", "下次扣费日"), selection: $nextDate, displayedComponents: .date)
                }

                Section(store.t("Radar & Alert", "状态与提醒")) {
                    Picker(store.t("Status", "状态"), selection: $status) {
                        Text(SubscriptionStatus.active.label(store.language)).tag(SubscriptionStatus.active)
                        Text(SubscriptionStatus.trialEnding.label(store.language)).tag(SubscriptionStatus.trialEnding)
                        Text(SubscriptionStatus.reviewNeeded.label(store.language)).tag(SubscriptionStatus.reviewNeeded)
                    }

                    Picker(store.t("Reminder", "到期提醒"), selection: $reminderDays) {
                        Text(store.t("Off", "关闭")).tag(0)
                        Text(store.t("1 day before", "提前 1 天")).tag(1)
                        Text(store.t("3 days before", "提前 3 天")).tag(3)
                        Text(store.t("7 days before", "提前 7 天")).tag(7)
                    }

                    TextField(store.t("Optional Cancel URL (https://...)", "可选：官方取消页面链接"), text: $cancelURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle(store.t("Add Subscription", "添加订阅监控"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.t("Cancel", "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.t("Add", "添加")) {
                        guard let rawAmt = Double(amountText.replacingOccurrences(of: ",", with: "")) else { return }
                        let sub = SubscriptionItem(
                            name: name.trimmingCharacters(in: .whitespaces),
                            category: category,
                            amount: store.currency.toCanonical(rawAmt),
                            cycle: cycle,
                            nextBillingDate: nextDate,
                            status: status,
                            previousAmount: nil,
                            iconSymbol: category.icon,
                            brandColorHex: category.colorHex,
                            cancellationURL: cancelURL.isEmpty ? nil : cancelURL,
                            cancellationStepsEN: "Visit the provider's Account → Billing page or iOS Settings → Subscriptions and turn off Auto-Renew before your next charge date.",
                            cancellationStepsZH: "前往该服务商的「账户 → 账单/订阅」页面，或打开 iPhone「设置 → Apple 账户 → 订阅」关闭自动续费。",
                            notes: "",
                            reminderDaysBefore: reminderDays,
                            isAutoDetected: false,
                            canceledDate: nil
                        )
                        store.addSubscription(sub)
                        dismiss()
                    }
                    .disabled(!canSave)
                    .fontWeight(.bold)
                }
            }
        }
    }
}

// MARK: - 3. Smart Bank CSV Statement Importer Sheet

struct CSVImportSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false
    @State private var importResult: CSVImportResult? = nil
    @State private var previewCandidates: [DetectedRecurringCandidate] = []
    @State private var errorMessage: String? = nil
    @State private var csvCurrency: CurrencyCode = .usd

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Header Explanation
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(PulseTheme.indigo.opacity(0.14))
                                    .frame(width: 44, height: 44)
                                Image(systemName: "doc.text.magnifyingglass")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(PulseTheme.indigo)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.t("Zero-Password CSV Importer", "免密码银行 CSV 智能导入"))
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .foregroundColor(PulseTheme.ink)
                                Text(store.t("Parsed 100% locally — auto-categorizes & finds hidden subscriptions.", "纯本地解析，自动匹配消费分类并抓出隐藏重复扣费。"))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(PulseTheme.muted)
                            }
                        }

                        Picker("Statement Currency", selection: $csvCurrency) {
                            Text(store.t("Statement in USD ($)", "账单为美元 ($)")).tag(CurrencyCode.usd)
                            Text(store.t("Statement in CNY (¥)", "账单为人民币 (¥)")).tag(CurrencyCode.cny)
                        }
                        .pickerStyle(.segmented)

                        HStack(spacing: 10) {
                            Button {
                                HapticsManager.shared.light()
                                showFileImporter = true
                            } label: {
                                Label(store.t("Choose CSV File", "选择本地 CSV"), systemImage: "folder.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(PulseTheme.indigo))
                            }

                            Button {
                                HapticsManager.shared.light()
                                let sample = CSVStatementParser.generateSampleBankCSV()
                                runParser(on: sample, currency: .usd)
                            } label: {
                                Label(store.t("Try Sample CSV", "试跑示例账单"), systemImage: "wand.and.stars")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(PulseTheme.emerald)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(PulseTheme.emerald.opacity(0.13)))
                            }
                        }
                    }
                    .pulseCard()

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(PulseTheme.coral)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .pulseCard(padding: 12, cornerRadius: 14)
                    }

                    if let result = importResult {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                StatusPill(text: result.detectedFormatName, color: PulseTheme.indigo)
                                StatusPill(
                                    text: store.t("\(result.transactions.count) parsed", "解析 \(result.transactions.count) 笔"),
                                    color: PulseTheme.emerald
                                )
                                Spacer()
                            }

                            if !previewCandidates.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(store.t("Hidden Subscriptions Spotted!", "从这份账单中抓出以下重复订阅："))
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(PulseTheme.emerald)
                                    ForEach(previewCandidates) { cand in
                                        HStack {
                                            Image(systemName: "dot.radiowaves.left.and.right")
                                                .foregroundColor(PulseTheme.indigo)
                                            Text(cand.merchant)
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundColor(PulseTheme.ink)
                                            Spacer()
                                            Text("\(store.formatMoney(cand.estimatedAmount))\(cand.detectedCycle.shortSuffix(store.language))")
                                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundColor(PulseTheme.ink)
                                        }
                                        .padding(10)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(PulseTheme.elevatedSurface))
                                    }
                                }
                            }

                            Text(store.t("Preview (First 6 Rows)", "账单预览（前 6 条）"))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(PulseTheme.muted)

                            ForEach(result.transactions.prefix(6)) { tx in
                                TransactionRowView(transaction: tx)
                            }

                            Button {
                                _ = store.importTransactions(result.transactions)
                                for cand in previewCandidates where !cand.alreadyTracked {
                                    store.addDetectedCandidate(cand)
                                }
                                dismiss()
                            } label: {
                                Text(store.t(
                                    "Import \(result.transactions.count) Transactions & Track \(previewCandidates.filter { !$0.alreadyTracked }.count) New Subs",
                                    "一键导入 \(result.transactions.count) 笔流水并纳管 \(previewCandidates.filter { !$0.alreadyTracked }.count) 项新订阅"
                                ))
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(PulseTheme.emerald))
                            }
                        }
                        .pulseCard()
                    }
                }
                .padding(16)
            }
            .background(PulseTheme.canvas.ignoresSafeArea())
            .navigationTitle(store.t("Smart CSV Import", "导入银行账单"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.t("Close", "关闭")) { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [UTType.commaSeparatedText, UTType.plainText],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let text = try String(contentsOf: url, encoding: .utf8)
                        runParser(on: text, currency: csvCurrency)
                    } catch {
                        errorMessage = store.t("Could not read CSV file encoding.", "无法读取该 CSV 文件编码，请确保为 UTF-8 格式。")
                    }
                case .failure(let err):
                    errorMessage = err.localizedDescription
                }
            }
        }
    }

    private func runParser(on csvText: String, currency: CurrencyCode) {
        errorMessage = nil
        let parsed = CSVStatementParser.parse(csvText: csvText, sourceCurrency: currency)
        if parsed.transactions.isEmpty {
            errorMessage = store.t("No valid date/amount rows found in this CSV.", "未在该 CSV 中找到有效的日期与金额列。")
            return
        }
        importResult = parsed
        let combined = store.transactions + parsed.transactions
        previewCandidates = RecurringDetectorEngine.detect(in: combined, existingSubscriptions: store.subscriptions)
            .filter { !$0.alreadyTracked }
        HapticsManager.shared.success()
    }
}

// MARK: - 4. Smart Recurring Charge Detector Sheet

struct RecurringScanSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let candidates = store.detectedRecurringCandidates
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(PulseTheme.emerald.opacity(0.15))
                                .frame(width: 44, height: 44)
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 19, weight: .bold))
                                .foregroundColor(PulseTheme.emerald)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.t("On-Device Recurring Radar", "纯端侧重复扣费侦测引擎"))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundColor(PulseTheme.ink)
                            Text(store.t(
                                "Analyzed \(store.transactions.count) transactions and spotted \(candidates.count) recurring pattern(s).",
                                "已分析本机 \(store.transactions.count) 笔流水，发现 \(candidates.count) 组周期性扣款模式。"
                            ))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(PulseTheme.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pulseCard()

                    if candidates.isEmpty {
                        Text(store.t("No repeating patterns detected yet. Import a 2–3 month bank CSV to uncover forgotten subscriptions!", "暂未发现更多重复扣费。导入 2–3 个月的银行 CSV 账单即可揪出遗忘订阅！"))
                            .font(.system(size: 13))
                            .foregroundColor(PulseTheme.muted)
                            .multilineTextAlignment(.center)
                            .pulseCard(padding: 24)
                    } else {
                        ForEach(candidates) { cand in
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(cand.suggestedCategory.color.opacity(0.14))
                                        .frame(width: 42, height: 42)
                                    Image(systemName: cand.suggestedCategory.icon)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(cand.suggestedCategory.color)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(cand.merchant)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(PulseTheme.ink)
                                            .lineLimit(1)
                                        StatusPill(
                                            text: "\(Int((cand.confidenceScore * 100).rounded()))%",
                                            color: PulseTheme.indigo
                                        )
                                    }
                                    Text(store.t(
                                        "\(cand.occurrencesCount) charges · \(cand.detectedCycle.title(store.language)) · \(store.formatMoney(cand.estimatedAmount))",
                                        "发现 \(cand.occurrencesCount) 次扣费 · \(cand.detectedCycle.title(store.language)) · \(store.formatMoney(cand.estimatedAmount))"
                                    ))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(PulseTheme.muted)
                                }

                                Spacer(minLength: 4)

                                if cand.alreadyTracked {
                                    StatusPill(text: store.t("Tracked", "已追踪"), color: PulseTheme.emerald, icon: "checkmark")
                                } else {
                                    Button {
                                        store.addDetectedCandidate(cand)
                                    } label: {
                                        Text(store.t("Track", "加入雷达"))
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(Capsule().fill(PulseTheme.emerald))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .pulseCard(padding: 14, cornerRadius: 18)
                        }
                    }
                }
                .padding(16)
            }
            .background(PulseTheme.canvas.ignoresSafeArea())
            .navigationTitle(store.t("Recurring Scan", "重复订阅扫描"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.t("Done", "完成")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - 5. Add Account Sheet & Add Goal Sheet

struct AddAccountSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var institution: String = ""
    @State private var lastFour: String = "0000"
    @State private var kind: AccountKind = .checking
    @State private var balanceText: String = ""

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (Double(balanceText) ?? -1) >= 0 && !balanceText.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(store.t("Account Details", "账户信息")) {
                    TextField(store.t("Account Name (e.g. Emergency HYSA)", "账户名称（如 招商银行活期）"), text: $name)
                    TextField(store.t("Bank / Broker (e.g. Chase, Fidelity)", "所属机构（如 招行、Vanguard）"), text: $institution)
                    TextField(store.t("Last 4 Digits", "卡号后四位"), text: $lastFour)
                        .keyboardType(.numberPad)
                    Picker(store.t("Account Type", "账户类型"), selection: $kind) {
                        ForEach(AccountKind.allCases) { k in
                            Label(k.title(store.language), systemImage: k.icon).tag(k)
                        }
                    }
                }
                Section(store.t("Current Balance", "当前余额")) {
                    HStack {
                        Text(store.currency.symbol)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(PulseTheme.muted)
                        TextField("5000", text: $balanceText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                    }
                }
            }
            .navigationTitle(store.t("Add Account", "添加账户"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.t("Cancel", "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.t("Save", "保存")) {
                        guard let raw = Double(balanceText.replacingOccurrences(of: ",", with: "")) else { return }
                        let acc = FinancialAccount(
                            name: name.trimmingCharacters(in: .whitespaces),
                            institution: institution.isEmpty ? "Personal" : institution,
                            lastFour: String(lastFour.prefix(4)),
                            kind: kind,
                            balance: store.currency.toCanonical(raw),
                            apr: nil,
                            colorHex: kind.defaultColorHex
                        )
                        store.addAccount(acc)
                        dismiss()
                    }
                    .disabled(!canSave)
                    .fontWeight(.bold)
                }
            }
        }
    }
}

struct AddGoalSheet: View {
    @EnvironmentObject var store: FinanceStore
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var targetText: String = ""
    @State private var currentText: String = "0"
    @State private var targetDate: Date = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && (Double(targetText) ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(store.t("Goal Info", "储蓄目标")) {
                    TextField(store.t("Goal Title (e.g. Europe Trip)", "目标名称（如 欧洲自由行）"), text: $title)
                    HStack {
                        Text(store.t("Target", "目标金额"))
                        Spacer()
                        Text(store.currency.symbol).foregroundColor(PulseTheme.muted)
                        TextField("5000", text: $targetText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text(store.t("Saved So Far", "当前已存"))
                        Spacer()
                        Text(store.currency.symbol).foregroundColor(PulseTheme.muted)
                        TextField("500", text: $currentText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    DatePicker(store.t("Target Date", "目标日期"), selection: $targetDate, displayedComponents: .date)
                }
            }
            .navigationTitle(store.t("New Savings Goal", "新建储蓄目标"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.t("Cancel", "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.t("Create", "创建")) {
                        guard let rawTarget = Double(targetText.replacingOccurrences(of: ",", with: "")) else { return }
                        let rawCurrent = Double(currentText.replacingOccurrences(of: ",", with: "")) ?? 0
                        let clean = title.trimmingCharacters(in: .whitespaces)
                        let goal = SavingsGoal(
                            titleEN: clean,
                            titleZH: clean,
                            targetAmount: store.currency.toCanonical(rawTarget),
                            currentAmount: store.currency.toCanonical(rawCurrent),
                            monthlyAutoSave: store.currency.toCanonical(rawTarget / 12.0),
                            targetDate: targetDate,
                            iconSymbol: "star.fill",
                            colorHex: "059669"
                        )
                        store.addGoal(goal)
                        dismiss()
                    }
                    .disabled(!canSave)
                    .fontWeight(.bold)
                }
            }
        }
    }
}
