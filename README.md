# PocketPulse · 口袋脉搏

**100% On-Device Privacy-First Personal Finance, Subscription Radar & Smart Budget App for iOS 16+ (Bilingual `EN / 中`, Dual Currency `$ USD / ¥ CNY`)**

Inspired by Rocket Money and Copilot Money — without requiring bank passwords, third-party aggregators, or cloud servers. Everything runs locally on your iPhone with **0 KB uploaded to servers** and zero third-party SDK dependencies.

## Core Features
1. **Pulse Dashboard (脉搏概览)**
   - **Safe-to-Spend Hero Card**: Instant view of disposable balance after upcoming renewals & credit card obligations, savings rate gauge, monthly burn, and net worth.
   - **Smart Radar Alerts**: Highlights price hikes (e.g. `Netflix +$2.50/mo`), ending free trials, low-usage subscriptions, and newly auto-detected recurring bills.
   - **Spending Pace Chart (Swift Charts)**: Real-time cumulative spending line comparing This Month vs. Last Month.
   - **Upcoming Renewals Rail & Recent Activity**.
2. **Subscription Radar (订阅雷达 · 账单日历 · 砍价省钱)**
   - **Active Subscriptions & Annual Savings Hall**: Track monthly/yearly subscriptions, mark canceled items, and watch your Claimed Annual Savings grow.
   - **Interactive Monthly Bill Calendar**: Tap any date to inspect bills renewing on that day.
   - **Cancellation Concierge**: Direct official cancel links, bilingual step-by-step guides, and local `UNUserNotificationCenter` renewal alerts (1–7 days ahead).
   - **DIY Bill Lowering Toolkit**: Proven retention call/chat scripts for internet, mobile carrier, and insurance bills with 1-tap copy and savings tracker (keep 100% of your savings with zero commission fees).
3. **Smart Budgets & Transactions (分类预算与全部流水)**
   - **Flexible Budget Tracker**: Remaining budget & daily allowance countdown, interactive Category Donut Ring, and tap-to-adjust category sliders.
   - **Transactions Ledger**: Live search, category & recurring filters, quick entry with automatic merchant categorization.
   - **Zero-Password Bank CSV Importer (`CSVStatementParser`)**: Parses Chase, Apple Card, Amex, standard bank CSVs, and WeChat/Alipay CSV exports locally — plus a built-in 1-tap **Sample 3-Month Bank CSV** simulator.
   - **On-Device Recurring Detector (`RecurringDetectorEngine`)**: Automatically identifies hidden repeating charges from imported or logged transactions.
4. **Net Worth & Autopilot Goals (净资产与目标储蓄)**
   - **6-Month Net Worth Trajectory Chart (Swift Charts)** + Assets vs. Liabilities split bar.
   - **Accounts Ledger** (Checking, High-Yield Savings, Investments, Credit Cards, Loans) with instant balance updates.
   - **Savings Goals** with visual progress rings and 1-tap `+ $100` quick deposits.
5. **Privacy Vault & Portability (隐私保险箱与设置)**
   - Instant **`EN / 中`** bilingual toggle, **`$ USD / ¥ CNY`** currency toggle, Light/Dark/Auto appearance, renewal notifications, tactile haptics.
   - Native iOS 16 `ShareLink` export to **CSV** & full **JSON Vault Backup**, plus Demo Data Reset / Start Fresh.

## Automated iOS CI / TestFlight
- **Bundle ID**: `com.cindy.PocketPulse`
- **Apple Team ID**: `G52H23284U`
- **Workflow**: `.github/workflows/testflight.yml` (`xcode-27`, Apple Cloud Signing, automatic Bundle ID registration via `scripts/asc_helper.py`, strict `altool` validation).
