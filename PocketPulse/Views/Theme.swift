import SwiftUI
import UIKit

enum PulseTheme {
    // Adaptive Surfaces (Light Ivory-Slate & Dark Deep Obsidian)
    static let canvas = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.043, green: 0.067, blue: 0.106, alpha: 1) // #0B111B
            : UIColor(red: 0.961, green: 0.969, blue: 0.980, alpha: 1) // #F5F7FA
    })

    static let card = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.075, green: 0.110, blue: 0.169, alpha: 1) // #131C2B
            : UIColor.white
    })

    static let elevatedSurface = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.110, green: 0.157, blue: 0.231, alpha: 1) // #1C283B
            : UIColor(red: 0.945, green: 0.961, blue: 0.976, alpha: 1) // #F1F5F9
    })

    static let border = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.157, green: 0.216, blue: 0.302, alpha: 1) // #28374D
            : UIColor(red: 0.886, green: 0.910, blue: 0.941, alpha: 1) // #E2E8F0
    })

    static let ink = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.973, green: 0.980, blue: 0.988, alpha: 1) // #F8FAFC
            : UIColor(red: 0.059, green: 0.090, blue: 0.165, alpha: 1) // #0F172A
    })

    static let muted = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(red: 0.580, green: 0.639, blue: 0.722, alpha: 1) // #94A3B8
            : UIColor(red: 0.392, green: 0.455, blue: 0.545, alpha: 1) // #64748B
    })

    // Signature Fintech Brand Accents
    static let emerald = Color(hex: "059669")
    static let emeraldBright = Color(hex: "10B981")
    static let coral = Color(hex: "EF4444")
    static let rose = Color(hex: "F43F5E")
    static let indigo = Color(hex: "4F46E5")
    static let indigoBright = Color(hex: "6366F1")
    static let amber = Color(hex: "D97706")
    static let sky = Color(hex: "0EA5E9")

    static var heroGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(hex: "0B1F1C"),
                Color(hex: "0E2A2F"),
                Color(hex: "0F172A")
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var savingsBannerGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(hex: "047857"),
                Color(hex: "059669"),
                Color(hex: "0D9488")
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct PulseCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(PulseTheme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(PulseTheme.border.opacity(0.85), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.045), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func pulseCard(padding: CGFloat = 16, cornerRadius: CGFloat = 20) -> some View {
        modifier(PulseCardModifier(padding: padding, cornerRadius: cornerRadius))
    }
}

struct StatusPill: View {
    let text: String
    let color: Color
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundColor(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(color.opacity(0.13))
        )
    }
}

struct PulseBrandMark: View {
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "059669"), Color(hex: "0D9488")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: size * 0.50, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
    }
}

struct PulseTopBar: View {
    @EnvironmentObject var store: FinanceStore
    let title: String
    let subtitle: String
    var onAddTap: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            PulseBrandMark(size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(PulseTheme.ink)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(PulseTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)

            Button {
                store.toggleCurrency()
            } label: {
                Text(store.currency.symbol)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(PulseTheme.ink)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(PulseTheme.card))
                    .overlay(Circle().strokeBorder(PulseTheme.border, lineWidth: 1))
            }
            .accessibilityLabel("Toggle Currency")

            Button {
                store.toggleLanguage()
            } label: {
                Text(store.language.shortLabel)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(PulseTheme.ink)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(PulseTheme.card))
                    .overlay(Circle().strokeBorder(PulseTheme.border, lineWidth: 1))
            }
            .accessibilityLabel("Toggle Language")

            if let onAddTap {
                Button(action: onAddTap) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(PulseTheme.emerald))
                }
                .accessibilityLabel("Quick Add")
            }
        }
    }
}

struct SectionHeaderRow: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(PulseTheme.ink)
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(PulseTheme.emerald)
                }
            }
        }
    }
}
