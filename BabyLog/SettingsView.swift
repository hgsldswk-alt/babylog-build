import StoreKit
import SwiftUI
import UniformTypeIdentifiers
import UIKit

private enum SettingsSheet: String, Identifiable {
    case add, rename, presets, importCode
    var id: Self { self }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.requestReview) private var requestReview
    @State private var panel: SettingsSheet?
    @State private var output: ActivityPayload?
    @State private var problem: String?
    @State private var gate = PremiumGate()
    @AppStorage("premium.theme") private var theme = CareTheme.mint
    var showPaywall: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                if !Launch.isFree {
                    Button(action: showPaywall) {
                        PremiumHero(title: L.t(purchases.entitlement?.purchasedPro == true ? "pay.purchased" : "pay.title"),
                                    compact: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings.paywall")
                }
                if let baby = model.snapshot?.selected {
                    profiles(baby)
                    section("settings.milk") {
                        row(baby.presets.amounts.map { MilkAmount.label($0) }.joined(separator: " · ") + " " + baby.presets.unit.label,
                            id: "settings.presets") { panel = .presets }
                            .accessibilityLabel(L.t("settings.presets"))
                            .accessibilityValue(baby.presets.code)
                        row(L.t("settings.shareCode"), id: "settings.shareCode") {
                            gate.request(.presetShare, using: purchases) { _ in
                                output = ActivityPayload(items: [baby.presets.code])
                            }
                        }
                        row(L.t("settings.importCode"), id: "settings.importCode") { panel = .importCode }
                    }
                }
                section("premium.appearance") {
                    Menu {
                        ForEach(CareTheme.allCases, id: \.self) { choice in
                            Button {
                                guard choice != theme else { return }
                                if choice == .mint { theme = choice }
                                else { gate.request(.theme, using: purchases) { _ in theme = choice } }
                            } label: {
                                Label(choice.label, systemImage: choice == theme ? "checkmark.circle" : "circle.fill")
                            }
                        }
                    } label: {
                        HStack {
                            Circle().fill(theme.color).frame(width: 18, height: 18).accessibilityHidden(true)
                            ArrowLabel(text: theme.label)
                        }
                    }
                    .buttonStyle(KeyStyle(height: 44))
                    .accessibilityLabel(L.t("premium.theme"))
                    .accessibilityValue(theme.label)
                    .accessibilityIdentifier("settings.theme")
                    Text(L.t("widget.instructions"))
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                }
                section("settings.recommend") {
                    if let url = Launch.downloadURL {
                        row(L.t("settings.shareApp"), id: "settings.shareApp") { output = ActivityPayload(items: [url]) }
                    }
                    row(L.t("settings.rate"), id: "settings.rate") { if !Launch.testing { requestReview() } }
                }
                if !Launch.isFree {
                    row(L.t("pay.restore"), id: "settings.restore") { Task { await purchases.restore() } }
                        .disabled(purchases.busy)
                    InlineProblem(message: purchases.message)
                }
                InlineProblem(message: problem)
            }
            .padding(20)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(L.t("settings.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .shareActivity($output)
        .premiumGate($gate)
        .sheet(item: $panel) { sheet in
            if let baby = model.snapshot?.selected {
                switch sheet {
                case .add, .rename: ProfileEditor(baby: baby, adding: sheet == .add)
                case .presets: PresetsEditor(baby: baby)
                case .importCode: CodeImporter(baby: baby)
                }
            }
        }
    }

    private func profiles(_ baby: BabyProfile) -> some View {
        section("settings.babies") {
            ForEach(Array((model.snapshot?.babies ?? []).enumerated()), id: \.element.id) { index, profile in
                Button {
                    Task {
                        do { try await model.perform(.select(profile.id)) }
                        catch { self.problem = L.t("error.save") }
                    }
                } label: {
                    HStack {
                        Text(profile.displayName)
                        Spacer()
                        if profile.id == baby.id { Image(systemName: "checkmark").accessibilityHidden(true) }
                    }
                    .padding(.horizontal, 5)
                }
                .buttonStyle(KeyStyle(height: 44))
                .accessibilityIdentifier("settings.baby.\(index)")
                .accessibilityAddTraits(profile.id == baby.id ? .isSelected : [])
            }
            row(L.t("settings.rename"), id: "settings.rename") { panel = .rename }
            let locked = !purchases.hasPro(at: model.now)
            row(L.t("settings.addBaby"), id: "settings.addBaby", locked: locked) {
                if purchases.hasPro(at: Launch.now) {
                    panel = .add
                } else {
                    showPaywall()
                }
            }
            .accessibilityHint(Text(locked ? L.t("pay.profilesLocked") : ""))
        }
    }

    private func section<Content: View>(_ key: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L.t(key)).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func row(_ title: String, id: String, locked: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if locked {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(Palette.link)
                        .padding(.leading, 5)
                        .accessibilityHidden(true)
                }
                ArrowLabel(text: title)
            }
        }
        .buttonStyle(KeyStyle(height: 44))
        .accessibilityIdentifier(id)
    }
}

private struct ProfileEditor: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var problem: String?
    @State private var showingPaywall = false
    let baby: BabyProfile
    let adding: Bool

    init(baby: BabyProfile, adding: Bool) {
        self.baby = baby
        self.adding = adding
        _name = State(initialValue: adding ? "" : baby.name)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                SheetHeader(title: L.t(adding ? "settings.addBaby" : "settings.rename"))
                TextField(L.t("profile.name"), text: $name)
                    .padding(11)
                    .frame(minHeight: 44)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityIdentifier("profile.name")
                InlineProblem(message: problem)
                Button(L.t("action.save")) { save() }
                    .buttonStyle(KeyStyle(prominent: true))
                    .accessibilityIdentifier("profile.save")
                    .disabled(model.busy)
            }
            .padding(20)
        }
        .presentationBackground(Palette.surface)
        .sheet(isPresented: $showingPaywall) { PaywallView() }
    }

    private func save() {
        Task {
            do {
                let mutation: LogMutation = adding ? .addBaby(name, allowed: purchases.hasPro(at: Launch.now)) : .rename(baby.id, name)
                try await model.perform(mutation)
                dismiss()
            } catch LogProblem.locked {
                showingPaywall = true
            } catch {
                self.problem = L.t("error.save")
            }
        }
    }
}

private struct PresetsEditor: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @State private var unit: MilkUnit
    @State private var amounts: [String]
    @State private var problem: String?
    @State private var gate = PremiumGate()
    let baby: BabyProfile

    init(baby: BabyProfile) {
        self.baby = baby
        _unit = State(initialValue: baby.presets.unit)
        _amounts = State(initialValue: baby.presets.amounts.map { MilkAmount.label($0) })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SheetHeader(title: L.t("settings.presets"))
                Picker(L.t("settings.unit"), selection: $unit) {
                    ForEach(MilkUnit.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("presets.unit")
                .onChange(of: unit) { _, value in
                    amounts = value == baby.presets.unit ? baby.presets.amounts.map { MilkAmount.label($0) } : value.defaults
                }
                Text(L.t("presets.help")).font(.footnote).foregroundStyle(Palette.muted)
                ForEach(amounts.indices, id: \.self) { index in
                    HStack {
                        Text(L.f("presets.item", Int64(index + 1))).foregroundStyle(Palette.muted)
                        TextField(L.t("editor.amount"), text: $amounts[index])
                            .keyboardType(.decimalPad)
                            .padding(9)
                            .frame(minHeight: 44)
                            .background(Palette.raised, in: RoundedRectangle(cornerRadius: 9))
                            .accessibilityIdentifier("presets.amount.\(index)")
                        if index >= 3 {
                            Button {
                                amounts.remove(at: index)
                            } label: {
                                Image(systemName: "minus.circle")
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel(L.f("presets.remove", Int64(index + 1)))
                            .accessibilityIdentifier("presets.remove.\(index)")
                        }
                    }
                }
                if amounts.count < 6 {
                    Button(L.t("presets.append")) {
                        if purchases.hasPro(at: Launch.now) || amounts.count < max(3, baby.presets.amounts.count) {
                            amounts.append("")
                        } else {
                            gate.showingPaywall = true
                        }
                    }
                        .buttonStyle(LinkStyle())
                        .accessibilityIdentifier("presets.append")
                }
                InlineProblem(message: problem)
                Button(L.t("action.save")) { save() }
                    .buttonStyle(KeyStyle(prominent: true))
                    .accessibilityIdentifier("presets.save")
                    .disabled(model.busy)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .presentationBackground(Palette.surface)
        .premiumGate($gate)
    }

    private func save() {
        Task {
            do {
                let checked = try MilkPresets.checked(unit: unit, amounts: amounts)
                try await model.perform(.presets(baby.id, checked), premium: purchases.hasPro(at: Launch.now))
                dismiss()
            } catch LogProblem.locked {
                gate.showingPaywall = true
            } catch LogProblem.amount {
                self.problem = L.t("error.amount")
            } catch LogProblem.duplicate {
                self.problem = L.t("error.presetsDuplicate")
            } catch {
                self.problem = L.t("error.save")
            }
        }
    }
}

private struct CodeImporter: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    @State private var input = ""
    @State private var preview: MilkPresets?
    @State private var problem: String?
    @State private var picking = false
    @State private var gate = PremiumGate()
    let baby: BabyProfile

    init(baby: BabyProfile) {
        self.baby = baby
        let seeded = Launch.testing ? ProcessInfo.processInfo.environment["BABYLOG_UI_CODE"] : nil
        _input = State(initialValue: seeded ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SheetHeader(title: L.t("settings.importCode"))
                Text(L.t("code.input")).font(.subheadline).foregroundStyle(Palette.muted)
                TextEditor(text: $input)
                    .focused($typing)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 78)
                    .padding(5)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityLabel(L.t("code.input"))
                    .accessibilityIdentifier("code.input")
                Button(L.t("code.file")) { picking = true }
                    .buttonStyle(LinkStyle())
                    .accessibilityIdentifier("code.file")
                if let preview {
                    Text(L.f("code.target", baby.displayName)).font(.subheadline)
                    Text(preview.amounts.map { MilkAmount.label($0) }.joined(separator: " · ") + " " + preview.unit.label)
                        .font(.headline)
                        .accessibilityIdentifier("code.previewValues")
                    Button(L.t("code.apply")) { apply(preview) }
                        .buttonStyle(KeyStyle(prominent: true))
                        .accessibilityIdentifier("code.apply")
                        .disabled(model.busy)
                } else {
                    Button(L.t("code.preview")) { parse(input) }
                        .buttonStyle(KeyStyle(prominent: true))
                        .accessibilityIdentifier("code.preview")
                }
                InlineProblem(message: problem)
            }
            .padding(20)
        }
        .presentationBackground(Palette.surface)
        .premiumGate($gate)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: input) { _, _ in preview = nil; problem = nil }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.plainText]) { result in
            Task {
                do {
                    let url = try result.get()
                    let code = try await Task.detached {
                        let granted = url.startAccessingSecurityScopedResource()
                        defer { if granted { url.stopAccessingSecurityScopedResource() } }
                        let handle = try FileHandle(forReadingFrom: url)
                        defer { try? handle.close() }
                        guard let data = try handle.read(upToCount: 257), data.count <= 256,
                              let text = String(data: data, encoding: .utf8) else { throw LogProblem.importFile }
                        return text
                    }.value
                    input = code
                } catch {
                    self.problem = L.t("error.codeFile")
                }
            }
        }
    }

    private func parse(_ text: String) {
        typing = false
        do {
            preview = try MilkPresets(code: text)
            problem = nil
        } catch {
            self.problem = L.t("error.code")
        }
    }

    private func apply(_ value: MilkPresets) {
        guard purchases.hasPro(at: Launch.now) || value.amounts.count <= max(3, baby.presets.amounts.count) else {
            gate.showingPaywall = true
            return
        }
        gate.request(.presetImport, using: purchases) { sampled in apply(value, sampled: sampled) }
    }

    private func apply(_ value: MilkPresets, sampled: Bool) {
        Task {
            do {
                try await model.perform(.presets(baby.id, value), premium: purchases.hasPro(at: Launch.now))
                dismiss()
            } catch LogProblem.locked {
                if sampled { purchases.samples.setUsed(false, for: .presetImport) }
                gate.showingPaywall = true
            } catch {
                if sampled { purchases.samples.setUsed(false, for: .presetImport) }
                self.problem = L.t("error.save")
            }
        }
    }
}


