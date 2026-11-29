import SwiftUI

@MainActor
struct PremiumGate {
    var showingPaywall = false
    private(set) var offer: PremiumFeature?
    private var perform: ((Bool) -> Void)?

    mutating func request(_ feature: PremiumFeature, using purchases: Purchases, perform: @escaping (Bool) -> Void) {
        if purchases.hasPro(at: Launch.now) {
            perform(false)
        } else if purchases.samples.hasUsed(feature) {
            showingPaywall = true
        } else {
            offer = feature
            self.perform = perform
        }
    }

    mutating func confirm(using purchases: Purchases) {
        guard let feature = offer, let perform else { return }
        cancel()
        if purchases.hasPro(at: Launch.now) {
            perform(false)
        } else if purchases.samples.hasUsed(feature) {
            showingPaywall = true
        } else {
            purchases.samples.setUsed(true, for: feature)
            perform(true)
        }
    }

    mutating func cancel() {
        offer = nil
        perform = nil
    }
}

private struct PremiumGatePresentation: ViewModifier {
    @EnvironmentObject private var purchases: Purchases
    @Binding var gate: PremiumGate
    @State private var confirming = false

    func body(content: Content) -> some View {
        content
            .onChange(of: gate.offer) { _, feature in confirming = feature != nil }
            .alert(L.t("pay.sample"), isPresented: $confirming) {
                Button(L.t("pay.sampleContinue")) { gate.confirm(using: purchases) }
                Button(L.t("action.cancel"), role: .cancel) { gate.cancel() }
            } message: {
                Text(L.t("pay.sampleDetail"))
            }
            .sheet(isPresented: $gate.showingPaywall) { PaywallView() }
    }
}

extension View {
    func premiumGate(_ gate: Binding<PremiumGate>) -> some View {
        modifier(PremiumGatePresentation(gate: gate))
    }
}
