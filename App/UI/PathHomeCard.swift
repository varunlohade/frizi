import SwiftUI

/// Home's entry to the Path: the next lesson of the starter unit, then of the trip unit.
struct PathHomeCard: View {
    @EnvironmentObject var app: AppState
    let open: () -> Void

    private var line: String {
        guard let starter = PathUnit.starter(app.language) else { return "" }
        let done = PathProgress.done(starter.lang, starter.unit)
        let trip = PathUnit.trip(app.language)
        // The unit the learner works on now: the trip once it is open and not finished, else the starter.
        if let trip, PathUnit.tripOpen(starter: starter, level: app.level) {
            let tripDone = PathProgress.done(trip.lang, trip.unit)
            if tripDone < trip.lessons.count && (done >= starter.lessons.count || tripDone > 0) {
                return "\(trip.unit) · lesson \(tripDone + 1) of \(trip.lessons.count)"
            }
        }
        if done < starter.lessons.count { return "\(starter.unit) · lesson \(done + 1) of \(starter.lessons.count)" }
        return "\(trip?.unit ?? starter.unit) done · Your words next"
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                ZStack {
                    FurFill(shape: Circle())
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your path").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink)
                    Text(line).font(FZ.T.caption).foregroundStyle(FZ.C.ink3).lineLimit(1)
                }
                Spacer(minLength: 0)
                FZIcon(name: "chev", variant: "grey", size: 18)
            }
            .padding(14)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(SquashStyle())
        .accessibilityIdentifier("home.path")
    }
}
