import SwiftUI

struct SettingsTabView: View {
    @EnvironmentObject var store: FinanceStore
    @StateObject private var notifications = NotificationManager.shared
    @State private var showClearAlert = false
    @State private var showDemoResetAlert = false

    var onOpenCSVImport: () -> Void
    var onOpenRecurringScan: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PulseTopBar(
                    title: store.t("Privacy Vault", "隐私保险箱"),
                    subtitle: store.t("100% On-Device · Zero Bank Passwords", "数据仅存于本机 · 绝不索要银行密码")
                )

                privacyShieldCard

                preferencesCard

                dataAndPortabilityCard

                vaultResetCard

                aboutCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(PulseTheme.canvas.ignoresSafeArea())
        .scrollIndicators(.hidden)
        .alert(store.t("Restore Demo Data?", "恢复演示数据？"), isPresented: $showDemoResetAlert) {
            Button(store.t("Cancel", "取消"), role: .cancel) {}
            Button(store.t("Restore", "恢复")) {
                store.loadRealisticDemoData(persist: true)
                store.showToast(store.t("Demo dataset restored", "已恢复完整演示数据"))
            }
        } message: {
            Text(store.t(
                "This replaces your current local vault with realistic sample subscriptions, budgets, accounts, and 3-month transactions.",
                "将使用完整的演示订阅、预算、账户和 3 个月账单流水覆盖当前本地数据。"
            ))
        }
        .alert(store.t("Clear All Local Data?", "清空全部本地数据？"), isPresented: $showClearAlert) {
            Button(store.t("Cancel", "取消"), role: .cancel) {}
            Button(store.t("Clear Vault", "确认清空"), role: .destructive) {
                store.clearAllData()
            }
        } message: {
            Text(store.t(
                "All subscriptions, transactions, accounts, and goals on this iPhone will be erased so you can start completely fresh.",
                "将清空本机上的全部订阅、账单流水、账户与目标，方便你从零开始记录真实财务。"
            ))
        }
    }

    // MARK: - Privacy Shield Card

    private var privacyShieldCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(PulseTheme.emeraldBright.opacity(0.2))
                        .frame(width: 48, height: 48)
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(PulseTheme.emeraldBright)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(store.t("0 KB Uploaded to Cloud", "0 KB 上传至云端服务器"))
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Text(store.t("No bank credentials · No third-party trackers", "不索取网银密码 · 无广告 · 无第三方追踪 SDK"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.white.opacity(0.75))
                }
            }

            HStack(spacing: 8) {
                shieldPill(icon: "iphone", text: store.t("Local JSON Vault", "本地沙盒加密存储"))
                shieldPill(icon: "checkmark.seal.fill", text: store.t("Offline Smart AI", "纯端侧周期侦测"))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(PulseTheme.heroGradient)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private func shieldPill(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
            Text(text)
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundColor(PulseTheme.emeraldBright)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(0.1)))
    }

    // MARK: - Preferences

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.t("Preferences", "偏好设置"))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(PulseTheme.ink)

            HStack {
                Label(store.t("Language", "界面语言"), systemImage: "globe")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(PulseTheme.ink)
                Spacer()
                Picker("Language", selection: $store.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
            }

            Divider().overlay(PulseTheme.border)

            HStack {
                Label(store.t("Currency", "显示币种"), systemImage: "dollarsign.circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(PulseTheme.ink)
                Spacer()
                Picker("Currency", selection: $store.currency) {
                    ForEach(CurrencyCode.allCases) { cur in
                        Text(cur.shortLabel).tag(cur)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
            }

            Divider().overlay(PulseTheme.border)

            HStack {
                Label(store.t("Appearance", "外观主题"), systemImage: "circle.lefthalf.filled")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(PulseTheme.ink)
                Spacer()
                Picker("Theme", selection: $store.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.label(store.language)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 185)
            }

            Divider().overlay(PulseTheme.border)

            Toggle(isOn: Binding(
                get: { store.remindersEnabled },
                set: { newVal in
                    if newVal {
                        Task {
                            let granted = await notifications.requestPermission()
                            await MainActor.run {
                                store.remindersEnabled = granted
                                if !granted {
                                    store.showToast(store.t("Enable notifications in iOS Settings", "请在 iOS 设置中允许通知"))
                                } else {
                                    store.showToast(store.t("Renewal alerts scheduled!", "已开启到期自动提醒！"))
                                }
                            }
                        }
                    } else {
                        store.remindersEnabled = false
                    }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(store.t("Renewal Alerts", "续费扣款本地提醒"), systemImage: "bell.badge.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(PulseTheme.ink)
                    Text(store.t("Notifies 1–7 days before each bill renews", "在每笔订阅扣费前 1–7 天通过本地通知预警"))
                        .font(.system(size: 11))
                        .foregroundColor(PulseTheme.muted)
                }
            }
            .tint(PulseTheme.emerald)

            Divider().overlay(PulseTheme.border)

            Toggle(isOn: $store.hapticsEnabled) {
                Label(store.t("Tactile Haptics", "细腻触感反馈"), systemImage: "hand.tap.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(PulseTheme.ink)
            }
            .tint(PulseTheme.emerald)
        }
        .pulseCard()
    }

    // MARK: - Data Import, Scan & Export

    private var dataAndPortabilityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.t("Import, Detection & Export", "账单导入 · 智能侦测 · 数据导出"))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(PulseTheme.ink)

            actionRow(
                icon: "doc.text.magnifyingglass",
                color: PulseTheme.indigo,
                title: store.t("Import Bank Statement CSV", "导入银行 / 信用卡 CSV 账单"),
                subtitle: store.t("Chase, Apple Card, Amex, WeChat/Alipay CSV", "支持 Chase、Apple Card、微信/支付宝 CSV")
            ) {
                onOpenCSVImport()
            }

            Divider().overlay(PulseTheme.border)

            actionRow(
                icon: "dot.radiowaves.left.and.right",
                color: PulseTheme.emerald,
                title: store.t("Scan for Hidden Subscriptions", "全量扫描隐藏周期订阅"),
                subtitle: store.t(
                    "\(store.detectedRecurringCandidates.count) pattern(s) detected on-device",
                    "当前本地已识别 \(store.detectedRecurringCandidates.count) 组周期扣费规律"
                )
            ) {
                onOpenRecurringScan()
            }

            Divider().overlay(PulseTheme.border)

            ShareLink(
                item: store.exportTransactionsCSV(),
                subject: Text("WalletPulse Transactions CSV"),
                message: Text("WalletPulse CSV Export")
            ) {
                HStack(spacing: 12) {
                    iconBadge("tablecells.fill", color: PulseTheme.sky)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.t("Export Transactions (CSV)", "导出消费流水 (CSV)"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(PulseTheme.ink)
                        Text(store.t("\(store.transactions.count) records ready to share", "共 \(store.transactions.count) 笔记录，随时备份到表格"))
                            .font(.system(size: 11))
                            .foregroundColor(PulseTheme.muted)
                    }
                    Spacer()
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PulseTheme.muted)
                }
            }

            Divider().overlay(PulseTheme.border)

            ShareLink(
                item: store.exportVaultJSON(),
                subject: Text("WalletPulse Vault Backup JSON"),
                message: Text("WalletPulse Full Local Backup")
            ) {
                HStack(spacing: 12) {
                    iconBadge("externaldrive.fill", color: PulseTheme.amber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.t("Export Full Vault Backup (JSON)", "导出完整加密备份 (JSON)"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(PulseTheme.ink)
                        Text(store.t("Includes subscriptions, budgets, accounts & goals", "完整包含订阅、预算、账户与储蓄目标"))
                            .font(.system(size: 11))
                            .foregroundColor(PulseTheme.muted)
                    }
                    Spacer()
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PulseTheme.muted)
                }
            }
        }
        .pulseCard()
    }

    private var vaultResetCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.t("Vault Management", "演示数据与重置"))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(PulseTheme.ink)

            actionRow(
                icon: "arrow.counterclockwise.circle.fill",
                color: PulseTheme.emerald,
                title: store.t("Restore Realistic Demo Dataset", "恢复完整演示数据集"),
                subtitle: store.t("Load sample subscriptions, pace curve & accounts", "加载演示订阅、对比曲线与资产账户")
            ) {
                showDemoResetAlert = true
            }

            Divider().overlay(PulseTheme.border)

            actionRow(
                icon: "trash.circle.fill",
                color: PulseTheme.coral,
                title: store.t("Clear Vault & Start Fresh", "清空全部数据（从零开始）"),
                subtitle: store.t("Erase demo records to track your own finances", "清除演示记录，开始记录你的真实账单")
            ) {
                showClearAlert = true
            }
        }
        .pulseCard()
    }

    private var aboutCard: some View {
        HStack(spacing: 12) {
            PulseBrandMark(size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text("WalletPulse · 钱包脉搏")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(PulseTheme.ink)
                Text(store.t("Version 1.0 · Privacy-First Native SwiftUI", "版本 1.0 · 纯原生离线个人财务雷达"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(PulseTheme.muted)
            }
            Spacer()
        }
        .pulseCard(padding: 14, cornerRadius: 16)
    }

    private func iconBadge(_ symbol: String, color: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(color.opacity(0.14))
                .frame(width: 36, height: 36)
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(color)
        }
    }

    private func actionRow(
        icon: String,
        color: Color,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            HapticsManager.shared.light()
            action()
        } label: {
            HStack(spacing: 12) {
                iconBadge(icon, color: color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PulseTheme.ink)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(PulseTheme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(PulseTheme.muted)
            }
        }
        .buttonStyle(.plain)
    }
}
