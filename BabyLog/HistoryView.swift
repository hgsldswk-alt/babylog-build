import Charts
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @State private var selectedDay = LogTime.day(Launch.now, zone: Launch.zone)
    @State private var milestone = false
    @State private var exporting = false
    @State private var charting = false
    @State private var sampledHistory = false
    @State private var gate = PremiumGate()
    var showSheet: (LogSheet) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Group {
                    if canBrowseAll {
                        DatePicker(L.t("history.date"), selection: dateSelection, in: ...model.now, displayedComponents: .date)
                    } else {
                        DatePicker(L.t("history.date"), selection: dateSelection, in: firstDate...model.now, displayedComponents: .date)
                    }
                }
                .environment(\.timeZone, model.zone)
                .frame(minHeight: 44)
                .accessibilityIdentifier("history.date")
                HStack {
                    Button(L.t("history.previous")) { move(-1) }
                        .buttonStyle(LinkStyle())
                        .accessibilityIdentifier("history.previous")
                    Spacer()
                    Button(L.t("history.next")) { move(1) }
                        .buttonStyle(LinkStyle())
                        .disabled(key >= today)
                        .accessibilityIdentifier("history.next")
                }
                if !canBrowseAll {
                    Button(L.t("premium.history")) { openOlderHistory() }
                        .buttonStyle(KeyStyle(height: 44))
                        .accessibilityIdentifier("history.full")
                }
                Button(L.t("editor.add")) { showSheet(.add(day)) }
                    .buttonStyle(KeyStyle())
                    .accessibilityIdentifier("history.backfill")
                if model.snapshot?.earnedMilestone == true && model.snapshot?.milestoneSeen == false {
                    Button(L.t("history.milestone")) { milestone = true }
                        .buttonStyle(KeyStyle())
                        .accessibilityIdentifier("history.milestone")
                }
                if entries.isEmpty {
                    Text(L.t("status.empty"))
                        .foregroundStyle(Palette.muted)
                        .padding(.vertical, 14)
                        .accessibilityIdentifier("history.empty")
                }
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    Button {
                        showSheet(.edit(entry))
                    } label: {
                        RecordRow(entry: entry, now: model.now, zone: model.zone)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("history.record.\(index)")
                    Divider()
                }
                Button(L.t("home.handoff")) { showSheet(.handoff(key)) }
                    .buttonStyle(KeyStyle(prominent: true))
                    .accessibilityIdentifier("history.handoff")
                Button(L.t("premium.charts")) {
                    gate.request(.charts, using: purchases) { _ in charting = true }
                }
                .buttonStyle(KeyStyle())
                .accessibilityIdentifier("history.charts")
                Button(L.t("history.csv")) {
                    if purchases.hasPro(at: Launch.now) || !purchases.samples.hasUsed(.csv) {
                        exporting = true
                    } else {
                        gate.showingPaywall = true
                    }
                }
                    .buttonStyle(KeyStyle())
                    .accessibilityIdentifier("history.csv")
            }
            .padding(20)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(L.t("history.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(isPresented: $milestone) { MilestoneView() }
        .sheet(isPresented: $exporting) { CSVExportView(day: day) }
        .sheet(isPresented: $charting) { LogTrendView() }
        .premiumGate($gate)
    }

    private var day: Date {
        let localDay = LogTime.dayDate(key, zone: model.zone) ?? model.now
        return LogTime.calendar(model.zone).startOfDay(for: localDay)
    }
    private var key: String { canBrowseAll ? min(selectedDay, today) : min(max(selectedDay, firstDay), today) }
    private var today: String { LogTime.day(model.now, zone: model.zone) }
    private var canBrowseAll: Bool { sampledHistory || purchases.hasPro(at: model.now) }
    private var firstDay: String { LogAccess(premium: false).firstVisibleDay(at: model.now, zone: model.zone) }
    private var firstDate: Date { LogTime.dayDate(firstDay, zone: model.zone) ?? model.now }
    private var entries: [LogRecord] { model.snapshot?.entries.filter { $0.day == key } ?? [] }
    private var dateSelection: Binding<Date> {
        Binding(get: { day }, set: { selectedDay = LogTime.day($0, zone: model.zone) })
    }

    private func move(_ amount: Int) {
        if let date = LogTime.calendar(model.zone).date(byAdding: .day, value: amount, to: day),
           LogTime.day(date, zone: model.zone) <= today {
            let target = LogTime.day(date, zone: model.zone)
            if canBrowseAll || target >= firstDay { selectedDay = target }
            else { openOlderHistory(on: target) }
        }
    }

    private func openOlderHistory(on target: String? = nil) {
        gate.request(.history, using: purchases) { sampled in
            sampledHistory = sampled
            if let target { selectedDay = target }
            else if let older = model.snapshot?.entries.first(where: { $0.day < firstDay }) {
                selectedDay = older.day
            }
        }
    }
}

private struct CSVExportView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var purchases: Purchases
    @State private var start: Date
    @State private var end: Date
    @State private var output: ActivityPayload?
    @State private var problem: String?
    @State private var busy = false
    @State private var gate = PremiumGate()

    init(day: Date) {
        _start = State(initialValue: day)
        _end = State(initialValue: day)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: L.t("history.csv"))
                if let selected = model.snapshot?.selected { Text(selected.displayName).foregroundStyle(Palette.muted) }
                DatePicker(L.t("history.start"), selection: $start, in: ...model.now, displayedComponents: .date)
                    .accessibilityIdentifier("csv.start")
                DatePicker(L.t("history.end"), selection: $end, in: ...model.now, displayedComponents: .date)
                    .accessibilityIdentifier("csv.end")
                InlineProblem(message: problem)
                Button(L.t("history.csv")) { export() }
                    .buttonStyle(KeyStyle(prominent: true))
                    .accessibilityIdentifier("csv.export")
                    .disabled(busy)
            }
            .padding(20)
        }
        .environment(\.timeZone, model.zone)
        .presentationBackground(Palette.surface)
        .shareActivity($output)
        .premiumGate($gate)
    }

    private func export() {
        guard !busy, let snapshot = model.snapshot else { return }
        problem = nil
        let zone = model.zone
        let from = LogTime.day(start, zone: zone)
        let through = LogTime.day(end, zone: zone)
        guard from <= through else { problem = L.t("error.range"); return }
        gate.request(.csv, using: purchases) { sampled in
            writeCSV(snapshot.entries, from: from, through: through, sampled: sampled)
        }
    }

    private func writeCSV(_ entries: [LogRecord], from: String, through: String, sampled: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let url = try await Task.detached {
                    let data = try LogCSV.encode(entries, from: from, through: through)
                    return try ShareFiles.write(data, suffix: "csv")
                }.value
                output = ActivityPayload.file(url)
            } catch {
                if sampled { purchases.samples.setUsed(false, for: .csv) }
                self.problem = L.t("error.export")
            }
        }
    }
}

private struct LogTrendView: View {
    @EnvironmentObject private var model: AppModel

    private var days: [Date] {
        let calendar = LogTime.calendar(model.zone)
        let today = calendar.startOfDay(for: model.now)
        return ((1 - LogAccess.historyDays)...0).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: L.t("premium.charts"))
                Text(L.t("premium.chartRange")).foregroundStyle(Palette.muted)
                let records = Dictionary(grouping: model.snapshot?.entries ?? [], by: \.day)
                Chart(days, id: \.self) { day in
                    let date = day.formatted(Date.FormatStyle(timeZone: model.zone).month(.abbreviated).day(.defaultDigits))
                    BarMark(x: .value(L.t("history.date"), date),
                            y: .value(L.t("premium.recordCount"), records[LogTime.day(day, zone: model.zone)]?.count ?? 0))
                        .foregroundStyle(Palette.link.gradient)
                }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                .frame(height: 200)
                .accessibilityIdentifier("history.trendChart")
                .padding(14)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
            }
            .padding(20)
        }
        .presentationBackground(Palette.background)
    }
}

