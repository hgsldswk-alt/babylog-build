import SwiftUI
import UserNotifications

struct DiaperSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @State private var problem: String?
    @State private var gate = PremiumGate()

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                SheetHeader(title: L.t("home.diaper"))
                ForEach(Diaper.allCases, id: \.self) { diaper in
                    Button { save(diaper) } label: { ArrowLabel(text: diaper.label) }
                        .buttonStyle(KeyStyle())
                        .accessibilityIdentifier("diaper.\(diaper.rawValue)")
                        .disabled(model.busy)
                }
                InlineProblem(message: problem)
            }
            .padding(20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.surface)
        .interactiveDismissDisabled(model.busy)
        .premiumGate($gate)
    }

    private func save(_ diaper: Diaper) {
        guard let baby = model.snapshot?.selected else { return }
        let now = Launch.now
        var draft = LogDraft(kind: .diaper, date: now, zone: Launch.zone)
        draft.diaper = diaper
        Task {
            do {
                try await model.perform(.record(draft, babyID: baby.id, editing: nil, now: now),
                                        premium: purchases.hasPro(at: Launch.now),
                                        quickKey: "\(baby.id)-diaper-\(diaper.rawValue)")
                dismiss()
            } catch LogProblem.duplicate {
                return
            } catch LogProblem.locked {
                gate.showingPaywall = true
            } catch {
                self.problem = L.t("error.save")
            }
        }
    }
}

struct EditorSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @FocusState private var amountFocused: Bool
    @State private var draft: LogDraft
    @State private var problem: String?
    @State private var confirmingDelete = false
    @State private var quickDate: Date?
    @State private var gate = PremiumGate()

    let panel: LogSheet
    let baby: BabyProfile

    init(panel: LogSheet, baby: BabyProfile) {
        self.panel = panel
        self.baby = baby
        let initial: LogDraft
        if case .edit(let record) = panel {
            initial = LogDraft(record: record)
        } else if case .add(let day) = panel, let day {
            initial = LogDraft(kind: .bottle, date: min(day, Launch.now), zone: Launch.zone, unit: baby.presets.unit)
        } else {
            initial = LogDraft(kind: .bottle, date: Launch.now, zone: Launch.zone, unit: baby.presets.unit)
        }
        _draft = State(initialValue: initial)
    }

    var editing: LogRecord? {
        if case .edit(let entry) = panel { return entry }
        return nil
    }

    var isQuick: Bool { if case .amount = panel { return true }; return false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: L.t(isQuick ? "home.other" : editing == nil ? "editor.add" : "editor.edit"))
                if !isQuick { typeButtons }
                details
                if !isQuick { dates }
                InlineProblem(message: problem)
                Button(L.t("action.save")) { save() }
                    .buttonStyle(KeyStyle(prominent: true))
                    .accessibilityIdentifier("editor.save")
                    .disabled(model.busy)
                if editing != nil {
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Text(L.t("action.delete")).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .accessibilityIdentifier("editor.delete")
                    .disabled(model.busy)
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .presentationBackground(Palette.surface)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.busy)
        .premiumGate($gate)
        .task { if isQuick && !Launch.testing { amountFocused = true } }
        .confirmationDialog(L.t("editor.confirmDelete"), isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button(L.t("action.delete"), role: .destructive) { delete() }
            Button(L.t("action.cancel"), role: .cancel) {}
        }
    }

    private var typeButtons: some View {
        let content = ForEach(LogKind.allCases, id: \.self) { kind in
            Button(kind.label) {
                if draft.kind != .bottle && kind == .bottle && draft.amount.isEmpty { draft.unit = baby.presets.unit }
                draft.kind = kind
            }
            .buttonStyle(KeyStyle(prominent: draft.kind == kind, height: 44))
            .accessibilityAddTraits(draft.kind == kind ? .isSelected : [])
            .accessibilityIdentifier("editor.kind.\(kind.rawValue)")
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { content }
            VStack(spacing: 6) { content }
        }
    }

    @ViewBuilder
    private var details: some View {
        switch draft.kind {
        case .bottle:
            HStack(spacing: 8) {
                TextField(L.t("editor.amount"), text: $draft.amount)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .padding(11)
                    .frame(minHeight: 46)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityIdentifier("editor.amount")
                if isQuick {
                    Text(draft.unit.label).foregroundStyle(Palette.muted)
                } else {
                    Picker(L.t("settings.unit"), selection: $draft.unit) {
                        ForEach(MilkUnit.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .accessibilityIdentifier("editor.unit")
                }
            }
        case .nursing:
            if editing != nil {
                Picker(L.t("editor.side"), selection: $draft.side) {
                    Text(L.t("action.none")).tag(Side?.none)
                    ForEach(Side.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                }
                .accessibilityIdentifier("editor.side")
            }
        case .mom:
            VStack(spacing: 8) {
                TextField(L.t("mom.name"), text: $draft.medName)
                    .padding(11).frame(minHeight: 46)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityIdentifier("editor.medName")
                TextField(L.t("mom.note"), text: $draft.medNote)
                    .padding(11).frame(minHeight: 46)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityIdentifier("editor.medNote")
            }
        case .diaper:
            Picker(L.t("home.diaper"), selection: $draft.diaper) {
                ForEach(Diaper.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("editor.diaper")
        }
    }

    private var dates: some View {
        VStack(alignment: .leading, spacing: 8) {
            DatePicker(L.t("editor.time"), selection: $draft.date, in: ...model.now,
                       displayedComponents: [.date, .hourAndMinute])
                .environment(\.timeZone, draft.zone)
                .frame(minHeight: 44)
                .accessibilityIdentifier("editor.time")
            if let entry = editing, !LogTime.sameZone(entry.zone, model.zone, at: entry.date) {
                Picker(L.t("csv.zone"), selection: $draft.zone) {
                    Text(entry.zone.identifier).tag(entry.zone)
                    Text(model.zone.identifier).tag(model.zone)
                }
                .accessibilityIdentifier("editor.zone")
            }
            let times = Array(Set(LogTime.wallTimes(draft.date, in: draft.zone))).sorted()
            if times.count > 1 {
                Picker(L.t("editor.offset"), selection: Binding(
                    get: { draft.zone.secondsFromGMT(for: draft.date) },
                    set: { offset in
                        if let date = times.first(where: { draft.zone.secondsFromGMT(for: $0) == offset && $0 <= Launch.now }) {
                            draft.date = date
                        }
                    }
                )) {
                    ForEach(times.filter { $0 <= model.now }, id: \.self) { time in
                        let offset = draft.zone.secondsFromGMT(for: time)
                        Text(draft.zone.abbreviation(for: time) ?? draft.zone.identifier).tag(offset)
                    }
                }
                .accessibilityIdentifier("editor.offset")
            }
        }
    }

    private func save() {
        amountFocused = false
        self.problem = nil
        let now = Launch.now
        var value = draft
        if isQuick {
            let date = quickDate ?? now
            quickDate = date
            value.date = date
        }
        Task {
            do {
                try await model.perform(.record(value, babyID: baby.id, editing: editing?.id, now: now),
                                        premium: purchases.hasPro(at: Launch.now))
                dismiss()
            } catch LogProblem.locked {
                gate.showingPaywall = true
            } catch LogProblem.amount {
                self.problem = L.t("error.amount")
            } catch LogProblem.future {
                self.problem = L.t("error.future")
            } catch LogProblem.medName {
                self.problem = L.t("error.medName")
            } catch {
                self.problem = L.t("error.save")
            }
        }
    }

    private func delete() {
        guard let editing else { return }
        Task {
            do {
                try await model.perform(.delete(id: editing.id, babyID: editing.babyID))
                dismiss()
            } catch {
                self.problem = L.t("error.save")
            }
        }
    }
}

struct MomSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @AppStorage("mom.remind") private var remind = false
    @AppStorage("mom.hours") private var hours = 4
    @State private var name = ""
    @State private var note = ""
    @State private var problem: String?
    @State private var gate = PremiumGate()
    @State private var advancedReminder = false
    @State private var scheduledReminderHours: Int?
    @FocusState private var nameFocused: Bool

    private var recent: [String] {
        let entries = LogAccess(premium: purchases.hasPro(at: model.now))
            .visibleRecords(model.snapshot?.entries ?? [], at: model.now, zone: model.zone)
        return MomMed.recent(entries)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SheetHeader(title: L.t("kind.mom"))
                if !recent.isEmpty {
                    Text(L.t("mom.recent")).font(.subheadline).foregroundStyle(Palette.muted)
                    LazyVGrid(columns: [GridItem(.flexible(minimum: 0), spacing: 8), GridItem(.flexible(minimum: 0), spacing: 8)], spacing: 8) {
                        ForEach(Array(recent.enumerated()), id: \.offset) { index, med in
                            Button { save(name: med, note: "") } label: {
                                Text(med).lineLimit(2).minimumScaleFactor(0.7)
                            }
                            .buttonStyle(KeyStyle(prominent: true, height: 52))
                            .accessibilityIdentifier("mom.recent.\(index)")
                            .disabled(model.busy)
                        }
                    }
                }
                Text(L.t("mom.other")).font(.subheadline).foregroundStyle(Palette.muted)
                field(L.t("mom.name"), text: $name, id: "mom.name").focused($nameFocused)
                field(L.t("mom.note"), text: $note, id: "mom.note")
                Button(L.t("mom.save")) { save(name: name, note: note) }
                    .buttonStyle(KeyStyle(prominent: recent.isEmpty, height: 48))
                    .accessibilityIdentifier("mom.save")
                    .disabled(model.busy || advancedReminder || name.trimmingCharacters(in: .whitespaces).isEmpty)
                Toggle(L.t("mom.remind"), isOn: Binding(get: { remind }, set: { setRemind($0) }))
                    .tint(Palette.link)
                    .frame(minHeight: 44)
                    .disabled(advancedReminder)
                    .accessibilityIdentifier("mom.remind")
                if remind {
                    Picker(L.t("mom.remind"), selection: $hours) {
                        ForEach([2, 4, 6, 8], id: \.self) { Text(L.f("mom.hours", Int64($0))).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(advancedReminder)
                    .accessibilityIdentifier("mom.hours")
                    Button(L.t("premium.reminders")) {
                        gate.request(.reminders, using: purchases) { sampled in
                            scheduleAdvanced(sampled: sampled)
                        }
                    }
                    .buttonStyle(KeyStyle(height: 44))
                    .accessibilityIdentifier("mom.advancedReminder")
                    .disabled(advancedReminder || model.busy)
                    if scheduledReminderHours == hours {
                        Text(L.t("premium.remindersSaved")).font(.footnote).foregroundStyle(Palette.muted)
                    }
                }
                InlineProblem(message: problem)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.surface)
        .interactiveDismissDisabled(model.busy || advancedReminder)
        .premiumGate($gate)
        .task { if recent.isEmpty && !Launch.testing { nameFocused = true } }
    }

    private func field(_ title: String, text: Binding<String>, id: String) -> some View {
        TextField(title, text: text)
            .submitLabel(.done)
            .padding(11)
            .frame(minHeight: 46)
            .background(Palette.raised, in: RoundedRectangle(cornerRadius: 9))
            .accessibilityIdentifier(id)
    }

    private func setRemind(_ on: Bool) {
        guard on else { remind = false; scheduledReminderHours = nil; MomReminder.cancel(); return }
        remind = true
        problem = nil
        if Launch.testing { return }
        Task {
            if !(await MomReminder.authorize()) {
                remind = false
                problem = L.t("mom.denied")
            }
        }
    }

    private func scheduleAdvanced(sampled: Bool) {
        problem = nil
        advancedReminder = true
        let delay = hours
        Task {
            defer { advancedReminder = false }
            do {
                if !Launch.testing {
                    guard await MomReminder.authorize() else { throw LogProblem.locked }
                    try await MomReminder.schedule(after: delay, advance: true)
                }
                scheduledReminderHours = delay
            } catch {
                if sampled { purchases.samples.setUsed(false, for: .reminders) }
                problem = L.t("premium.remindersFailed")
            }
        }
    }

    private func save(name: String, note: String) {
        guard !advancedReminder, let baby = model.snapshot?.selected else { return }
        problem = nil
        let now = Launch.now
        var draft = LogDraft(kind: .mom, date: now, zone: Launch.zone)
        draft.medName = name
        draft.medNote = note
        Task {
            do {
                try await model.perform(.record(draft, babyID: baby.id, editing: nil, now: now),
                                        premium: purchases.hasPro(at: Launch.now),
                                        quickKey: "\(baby.id)-mom-\(name)")
                if remind && scheduledReminderHours != hours && !Launch.testing { try? await MomReminder.schedule(after: hours) }
                dismiss()
            } catch LogProblem.duplicate {
                return
            } catch LogProblem.locked {
                gate.showingPaywall = true
            } catch LogProblem.medName {
                self.problem = L.t("error.medName")
            } catch {
                self.problem = L.t("error.save")
            }
        }
    }
}

enum MomReminder {
    static let id = "mom.next"
    static let advanceID = "mom.advance"

    static func authorize() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default: return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
    }

    static func schedule(after hours: Int, advance: Bool = false) async throws {
        let content = UNMutableNotificationContent()
        content.title = L.t("kind.mom")
        content.body = L.t("mom.notify")
        content.sound = .default
        let delay = TimeInterval(max(1, hours) * 3600)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        let center = UNUserNotificationCenter.current()
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        if advance {
            let earlyTrigger = UNTimeIntervalNotificationTrigger(timeInterval: delay - 1800, repeats: false)
            center.removePendingNotificationRequests(withIdentifiers: [advanceID])
            try await center.add(UNNotificationRequest(identifier: advanceID, content: content, trigger: earlyTrigger))
        } else {
            center.removePendingNotificationRequests(withIdentifiers: [advanceID])
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id, advanceID])
    }
}
