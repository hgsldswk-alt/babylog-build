import SwiftUI

struct PremiumHero: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    var compact = false

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))

        layout {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(compact ? .headline : .title2.bold())
                    .accessibilityAddTraits(compact ? [] : .isHeader)
                    .accessibilityIdentifier(compact ? "settings.premiumTitle" : "paywall.title")
                Text(L.t("pay.description"))
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                nurseryIllustration
                if compact {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.link)
                }
            }
            .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(compact ? 14 : 18)
        .foregroundStyle(Palette.ink)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [Palette.premiumLead, Palette.premiumTail],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        }
    }

    private var nurseryIllustration: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(systemName: "moon.stars.fill")
                .font(.system(size: compact ? 22 : 32, weight: .semibold))
                .frame(width: compact ? 44 : 65, height: compact ? 44 : 65)
                .background(Palette.accent, in: Circle())
            Image(systemName: "heart.fill")
                .font(.system(size: compact ? 9 : 12, weight: .semibold))
                .frame(width: compact ? 20 : 26, height: compact ? 20 : 26)
                .background(Palette.peach, in: Circle())
                .offset(x: 4, y: 2)
        }
        .foregroundStyle(Palette.onAccent)
        .padding(.trailing, 4)
        .accessibilityHidden(true)
    }
}

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    private let continueFree: (() -> Void)?

    init(continueFree: (() -> Void)? = nil) {
        self.continueFree = continueFree
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PremiumHero(title: purchased ? L.t("pay.premium") : L.t("pay.title"))
                if let status {
                    Label(status, systemImage: purchased ? "checkmark.seal.fill" : "clock")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.link)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Palette.raised, in: Capsule())
                        .accessibilityLabel(Text(status))
                        .accessibilityIdentifier("paywall.status")
                }
                comparison
                VStack(alignment: .leading, spacing: 12) {
                    feature(L.t("premium.charts"), benefit: L.t("premium.chartsBenefit"), symbol: "chart.bar.xaxis", color: Palette.accent)
                    feature(L.t("pay.csv"), benefit: L.t("pay.csvBenefit"), symbol: "square.and.arrow.up", color: Palette.sky)
                    feature(L.t("pay.profiles"), benefit: L.t("pay.profilesBenefit"), symbol: "person.2.fill", color: Palette.peach)
                    feature(L.t("premium.widgets"), benefit: L.t("premium.widgetsBenefit"), symbol: "square.grid.2x2.fill", color: Palette.sky)
                    feature(L.t("premium.reminders"), benefit: L.t("premium.remindersBenefit"), symbol: "bell.badge.fill", color: Palette.peach)
                    feature(L.t("premium.theme"), benefit: L.t("premium.themeBenefit"), symbol: "paintpalette.fill", color: Palette.accent)
                }
                if typeSize.isAccessibilitySize { actions }
            }
            .padding(.horizontal, 20)
            .padding(.top, 5)
            .padding(.bottom, 14)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Button {
                if let continueFree { continueFree() } else { dismiss() }
            } label: {
                if continueFree != nil {
                    HStack(spacing: 6) {
                        Text(L.t("pay.continueFree"))
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "xmark")
                            .accessibilityHidden(true)
                    }
                } else {
                    Text(L.t("action.done"))
                }
            }
            .buttonStyle(LinkStyle())
            .accessibilityIdentifier(continueFree == nil ? "sheet.done" : "paywall.continueFree")
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 20)
            .background(Palette.background)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !typeSize.isAccessibilitySize {
                actions
                    .padding(.horizontal, 20)
                    .frame(maxWidth: 600)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .background(Palette.background)
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .presentationBackground(Palette.background)
        .task { if !purchased { await purchases.load() } }
        .onChange(of: purchased) { _, purchased in
            if purchased { continueFree?() }
        }
    }

    private var purchased: Bool { purchases.entitlement?.purchasedPro == true }
    private var canBuy: Bool {
        !purchases.busy && (Launch.testing || (purchases.pro != nil && purchases.entitlement != nil))
    }

    private var status: String? {
        if purchased { return L.t("pay.purchased") }
        let days = purchases.entitlement?.remainingDays(at: max(model.now, Launch.now)) ?? 0
        if days == 1 { return L.t("pay.lastDay") }
        return days > 0 ? L.f("pay.days", Int64(days)) : nil
    }

    private func feature(_ title: String, benefit: String, symbol: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.onAccent)
                .frame(width: 40, height: 40)
                .background(color, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.bold())
                Text(benefit).font(.footnote).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var plans: [(title: String, free: String, pro: String)] {
        [
            (L.t("pay.core"), L.f("premium.freeRecords", Int64(LogAccess.dailyLimit)), L.t("premium.unlimited")),
            (L.t("history.title"), L.f("premium.freeHistory", Int64(LogAccess.historyDays)), L.t("premium.allHistory")),
            (L.t("pay.profileLabel"), L.t("pay.oneBaby"), L.t("pay.moreBabies")),
            (L.t("premium.widgets"), L.t("premium.basicWidget"), L.t("premium.allWidgets")),
            (L.t("premium.reminderLabel"), L.t("premium.basicReminder"), L.t("premium.earlyReminder"))
        ]
    }

    private var comparison: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(plans.indices, id: \.self) { index in
                        let plan = plans[index]
                        if index > 0 { Divider() }
                        stackedRow(plan.title, free: plan.free, pro: plan.pro)
                    }
                }
            } else {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                    GridRow {
                        Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
                        Text(L.t("pay.free")).fontWeight(.semibold).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        Text(L.t("pay.premium")).fontWeight(.semibold).foregroundStyle(Palette.link)
                            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    }
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(plans.indices, id: \.self) { index in
                        let plan = plans[index]
                        comparisonRow(plan.title, free: plan.free, pro: plan.pro)
                    }
                }
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.line))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall.comparison")
    }

    private func comparisonRow(_ title: String, free: String, pro: String) -> some View {
        GridRow {
            Text(title).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
            planValue(free, plan: L.t("pay.free")).foregroundStyle(Palette.muted)
            planValue(pro, plan: L.t("pay.premium")).foregroundStyle(Palette.link)
        }
    }

    private func planValue(_ value: String, plan: String) -> some View {
        Text(value)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(Text(plan + " · " + value))
    }

    private func stackedRow(_ title: String, free: String, pro: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fontWeight(.semibold)
            Text(L.t("pay.free") + " · " + free).foregroundStyle(Palette.muted)
            Text(L.t("pay.premium") + " · " + pro).foregroundStyle(Palette.link)
        }
    }

    private var actions: some View {
        VStack(spacing: 3) {
            if !purchased {
                Button {
                    Task { await purchases.buyPro() }
                } label: {
                    Label(buyLabel, systemImage: "lock.open.fill")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Palette.premiumButton, in: RoundedRectangle(cornerRadius: 14))
                        .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("paywall.buy")
                .disabled(!canBuy)
                .opacity(canBuy ? 1 : 0.55)
            }
            Text(L.t("pay.noAds")).font(.footnote).foregroundStyle(Palette.muted)
                .padding(.top, 5)
            Button(L.t("pay.restore")) { Task { await purchases.restore() } }
                .buttonStyle(LinkStyle())
                .accessibilityIdentifier("paywall.restore")
                .disabled(purchases.busy)
            InlineProblem(message: purchases.message)
            if !purchased, (purchases.pro == nil || purchases.entitlement == nil), purchases.message != nil, !Launch.testing {
                Button(L.t("action.retry")) { Task { await purchases.load() } }
                    .buttonStyle(LinkStyle())
                    .accessibilityIdentifier("paywall.retry")
            }
        }
    }

    private var buyLabel: String {
        guard let price = purchases.pro?.displayPrice ?? (Launch.testing ? "US$3.99" : nil) else { return L.t("pay.title") }
        return L.f("pay.price", price) + " · " + L.t("premium.permanent")
    }
}
