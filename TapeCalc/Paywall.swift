import StoreKit
import SwiftUI

struct Paywall: View {
    @ObservedObject var purchases: Purchases
    var continueFree: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PurchaseContent(purchases: purchases)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(action: close) {
                            Image(systemName: "xmark").font(.body.weight(.bold))
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(L.t(continueFree == nil ? "done" : "continueFree"))
                        .accessibilityIdentifier("paywall.done")
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if continueFree != nil && !purchases.entitlement.purchasedPro {
                        Button(L.t("continueFree"), action: close)
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Palette.paper)
                            .accessibilityIdentifier("paywall.continueFree")
                    }
                }
        }
        .onChange(of: purchases.entitlement.purchasedPro) { _, purchased in
            if purchased { close() }
        }
    }

    private func close() {
        if let continueFree { continueFree() }
        else { dismiss() }
    }
}

struct PurchaseContent: View {
    @ObservedObject var purchases: Purchases

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PremiumHero()
                if let status {
                    Label(status, systemImage: "checkmark.seal")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.link)
                        .accessibilityIdentifier("paywall.status")
                }
                VStack(spacing: 14) {
                    PremiumFeature(icon: "doc.on.doc", color: Palette.blue, title: "featureTapes", detail: "benefitTapes")
                    PremiumFeature(icon: "clock.arrow.circlepath", color: .teal, title: "featureHistory", detail: "benefitHistory")
                    PremiumFeature(icon: "chart.bar.xaxis", color: Palette.blue, title: "featureStats", detail: "benefitStats")
                    PremiumFeature(icon: "square.and.arrow.up", color: .orange, title: "featureExport", detail: "benefitExport")
                    PremiumFeature(icon: "paintpalette", color: .teal, title: "featureTheme", detail: "benefitTheme")
                    PremiumFeature(icon: "bell.badge", color: .orange, title: "featureReminders", detail: "benefitReminders")
                }
                .padding(16)
                .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
                comparison
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 18)
            .padding(.bottom, 20)
        }
        .background(Palette.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) { purchaseActions }
        .task { await purchases.loadProducts() }
    }

    private var status: String? {
        if purchases.entitlement.purchasedPro { return L.t("unlocked") }
        let remaining = purchases.entitlement.remainingDays(at: purchases.now)
        if purchases.hasPro && remaining > 0 { return L.f("legacyPremiumRemaining", remaining) }
        return nil
    }

    private var purchaseActions: some View {
        VStack(spacing: 4) {
            if !purchases.entitlement.purchasedPro {
                let price = purchases.product?.displayPrice ?? (Launch.testing ? L.t("demoPrice") : nil)
                Button {
                    if let product = purchases.product { Task { await purchases.buy(product) } }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "lock.open.fill").accessibilityHidden(true)
                        VStack(spacing: 2) {
                            Text(price.map { L.f("buyPrice", $0) } ?? L.t("lifetime"))
                                .font(.headline)
                            Text(L.t("permanentPurchase"))
                                .font(.caption).foregroundStyle(.white.opacity(0.9))
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .padding(.horizontal, 8)
                    .foregroundStyle(.white)
                    .background(Palette.blue, in: RoundedRectangle(cornerRadius: 14))
                    .opacity(price == nil ? 0.55 : 1)
                }
                .buttonStyle(.plain)
                .disabled(purchases.busy || price == nil || !purchases.ready)
                .accessibilityIdentifier("paywall.buy")
            }
            Text(L.t("noSubscriptionAds")).font(.caption).foregroundStyle(Palette.muted)
            if let message = purchases.error {
                Text(message)
                    .font(.footnote).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                if purchases.product == nil || !purchases.ready {
                    Button(L.t("retry")) {
                        Task {
                            await purchases.start()
                            await purchases.loadProducts()
                        }
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("paywall.retry")
                }
            }
            Button(L.t("restore")) { Task { await purchases.restore() } }
                .font(.footnote.weight(.semibold))
                .frame(minHeight: 44)
                .disabled(purchases.busy || !purchases.ready)
                .accessibilityIdentifier("paywall.restore")
        }
        .overlay(alignment: .bottomTrailing) {
            if purchases.busy { ProgressView().padding(10) }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .background(Palette.paper.shadow(color: .black.opacity(0.06), radius: 12, y: -4))
    }

    private var comparison: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 11) {
            GridRow {
                Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
                Text(L.t("freeEdition")).foregroundStyle(Palette.muted)
                Text(L.t("premiumEdition")).foregroundStyle(Palette.link)
            }
            .font(.subheadline.weight(.bold))
            Divider().gridCellUnsizedAxes(.horizontal)
            comparisonRow("tapes", "oneTape", "unlimited")
            comparisonRow("itemsPerTape", "fiveItems", "unlimited")
            comparisonRow("history", "recentHistory", "fullHistory")
            comparisonRow("featureReminders", "basicReminder", "advancedReminder")
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
    }

    private func comparisonRow(_ feature: String, _ free: String, _ premium: String) -> some View {
        GridRow {
            Text(L.t(feature)).fontWeight(.semibold)
            Text(L.t(free)).foregroundStyle(Palette.muted)
            Text(L.t(premium)).foregroundStyle(Palette.link)
        }
        .font(.footnote)
    }
}

struct PremiumHero: View {
    var compact = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                Text(L.t("unlockPremium"))
                    .font(compact ? .headline : .title.weight(.bold))
                    .accessibilityIdentifier(compact ? "settings.proTitle" : "paywall.title")
                Text(L.t(compact ? "permanentPurchase" : "premiumHeadline"))
                    .font(compact ? .caption : .subheadline)
                    .foregroundStyle(.white.opacity(0.94))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                ZStack {
                    Image(systemName: "plus.forwardslash.minus")
                        .font(.system(size: compact ? 37 : 63, weight: .bold)).rotationEffect(.degrees(12))
                        .foregroundStyle(.white.opacity(0.20))
                    Image(systemName: "receipt.fill")
                        .font(.system(size: compact ? 26 : 42, weight: .semibold)).rotationEffect(.degrees(-12))
                        .foregroundStyle(.white)
                }
                .frame(width: compact ? 52 : 90)
                .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.white)
        .padding(compact ? 14 : 20)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [Palette.blue, Color(red: 0.10, green: 0.22, blue: 0.61)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }
}

private struct PremiumFeature: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(L.t(title)).font(.subheadline.weight(.bold)).foregroundStyle(Palette.ink)
                Text(L.t(detail)).font(.footnote).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

