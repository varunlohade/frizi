import SwiftUI

/// Profile > Tutor log: every tool call the Tutor agent made, newest run first, with the model's real source.
struct TutorLogScreen: View {
    @EnvironmentObject var app: AppState
    @State private var entries: [TutorLogEntry] = TutorLog.load()
    @State private var plan: DailyPlan? = DailyPlan.load(language: Language.current.code)
    @State private var running = false

    private var runs: [(String, [TutorLogEntry])] {
        var order: [String] = []
        var byRun: [String: [TutorLogEntry]] = [:]
        for e in entries {
            if byRun[e.run] == nil { order.append(e.run) }
            byRun[e.run, default: []].append(e)
        }
        return order.reversed().map { ($0, byRun[$0] ?? []) }
    }

    var body: some View {
        VStack(spacing: 0) {
            PlainNav()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Tutor log").fzDisplay()
                    Text("Frizi plans your quiz and explains mistakes by calling these tools.")
                        .font(FZ.T.body).foregroundStyle(FZ.C.ink3).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    if let plan { planCard(plan).padding(.top, 16) }
                    Button(running ? "Frizi is planning…" : "Plan my day again") { replan() }
                        .buttonStyle(PillButtonStyle(kind: running ? .off : .primary, height: 44))
                        .disabled(running || app.words.isEmpty)
                        .padding(.top, 16)
                        .accessibilityIdentifier("tutor.plan")
                    if entries.isEmpty {
                        Text("No tool calls yet. Start today's quiz and Frizi plans it.")
                            .font(FZ.T.caption).foregroundStyle(FZ.C.ink3).padding(.top, 20)
                    }
                    ForEach(runs, id: \.0) { run, lines in
                        runCard(run, lines).padding(.top, 16)
                    }
                }
                .padding(.horizontal, FZ.gutter)
                .padding(.bottom, 40)
            }
        }
        .background(FZ.C.groupedPage.ignoresSafeArea())
        .accessibilityIdentifier("tutor.log")
    }

    private func planCard(_ p: DailyPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Today's plan").font(FZ.T.captionHeavy).foregroundStyle(FZ.C.ink3)
            Text(zip(p.words, p.exercises).map { "\($0.0) (\($0.1))" }.joined(separator: ", "))
                .font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink).fixedSize(horizontal: false, vertical: true)
            Text("Difficulty: \(p.difficulty)").font(FZ.T.caption).foregroundStyle(FZ.C.ink2)
            Text("Nudge: \(p.nudge)").font(FZ.T.caption).foregroundStyle(FZ.C.ink2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityIdentifier("tutor.planCard")
    }

    private func runCard(_ run: String, _ lines: [TutorLogEntry]) -> some View {
        let source = lines.last?.source
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(run.hasPrefix("explain") ? "Explain a mistake" : run.hasPrefix("learn") ? "Learn a word" : "Plan the day").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink)
                switch source {
                case "on-device": SourceBadge(source: .onDevice)
                case "cloud": SourceBadge(source: .cloud)
                case "failed": Text("failed").font(FZ.T.micro).foregroundStyle(FZ.C.coral)
                default: EmptyView()
                }
                Spacer()
                Text(lines.first?.date ?? Date(), format: .dateTime.hour().minute().second()).font(FZ.T.micro).foregroundStyle(FZ.C.ink3)
            }
            .padding(.bottom, 6)
            ForEach(lines.filter { $0.tool != "start" }) { e in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(e.date, format: .dateTime.hour().minute().second()).font(FZ.T.micro).foregroundStyle(FZ.C.ink3).monospacedDigit()
                        Text(e.tool).font(FZ.font(14, .heavy)).foregroundStyle(e.tool == "failed" || e.result.hasPrefix("rejected") ? FZ.C.coral : FZ.C.cobalt)
                    }
                    if !e.args.isEmpty {
                        Text(e.args).font(FZ.T.micro).foregroundStyle(FZ.C.ink2).lineLimit(3)
                    }
                    Text(e.result).font(FZ.T.caption).foregroundStyle(FZ.C.ink).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().fill(Color(hex: 0xEEF0F5)).frame(height: 1) }
                .accessibilityIdentifier("tutor.tool.\(e.tool)")
            }
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func replan() {
        running = true
        try? FileManager.default.removeItem(at: DailyPlan.url(app.language.code))
        UserDefaults.standard.removeObject(forKey: "fz.planFailedAt.\(app.language.code)")
        Task {
            _ = await TutorAgent.ensurePlan(language: app.language, deckEmpty: app.words.isEmpty)
            app.reloadDeck()
            entries = TutorLog.load()
            plan = DailyPlan.load(language: app.language.code)
            running = false
        }
    }
}
