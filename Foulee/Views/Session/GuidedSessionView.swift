import SwiftUI
import TreadCore

/// Séance sans tapis (Football – RSA) : chronomètre guidé, bouton « Accélération terminée »,
/// FC. Aucune commande n'est envoyée au tapis.
struct GuidedSessionView: View {
    @Environment(AppModel.self) private var model
    let service: SessionService
    @State private var actionError: String?
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var session: WorkoutSession { service.session }
    private var snap: SessionSnapshot { service.snapshot }
    private var paused: Bool {
        if case .paused = snap.status { return true }
        return false
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let n = model.notice { Banner(text: n, color: Theme.accent, systemImage: "applewatch") }
                if let e = actionError { Banner(text: e, color: Theme.danger) }
                phaseCard
                if session.isOpenPhase { sprintDoneButton }
                metrics
                Label("Séance sans tapis : aucune commande n'est envoyée au tapis.", systemImage: "figure.run")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .readableWidth(sizeClass == .regular ? 900 : 760)
        .screenBackground()
        .safeAreaInset(edge: .bottom) { controls }
        .onChange(of: model.notice) { _, new in
            guard new != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { model.notice = nil }
        }
    }

    // MARK: Phase en cours

    private var phaseCard: some View {
        let current = session.engine.currentPhase
        let pos = session.position
        let open = current?.phase.isOpenEnded == true
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle().fill(Theme.phaseColor(current?.phase.kind)).frame(width: 10, height: 10)
                Text(paused ? "En pause" : (current?.displayName ?? "Démarrage"))
                    .font(.title2.bold()).lineLimit(2)
                Spacer()
            }
            if open {
                Text(String(format: "%.1f s", pos.phaseElapsed))
                    .font(.system(size: 72, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Theme.heart)
                Text("Appuyez à la fin de l'accélération (15 à 20 m) · au plus \(current?.phase.durationSeconds ?? 0) s")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text(Format.duration(pos.phaseIndex != nil ? pos.phaseRemaining : nil))
                    .font(.system(size: 72, weight: .bold, design: .rounded)).monospacedDigit()
                Text(nextText).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var nextText: String {
        guard let next = session.nextPhase else { return "Dernière étape" }
        return next.phase.isOpenEnded ? "Ensuite : \(next.displayName) — décompte 3, 2, 1" : "Ensuite : \(next.displayName)"
    }

    private var sprintDoneButton: some View {
        Button {
            session.completeOpenPhase()
        } label: {
            Label("Accélération terminée", systemImage: "flag.checkered")
                .font(.title.bold())
                .frame(maxWidth: .infinity, minHeight: 110)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
        .accessibilityHint("Termine l'accélération et démarre la récupération")
    }

    // MARK: Indicateurs

    private var metrics: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: sizeClass == .regular ? 4 : 2)
        let planned = session.program?.plannedRepetitions ?? 0
        return LazyVGrid(columns: cols, spacing: 10) {
            heartTile
            MetricTile(title: "Zone", value: Theme.zoneName(snap.zone), color: Theme.zoneColor(snap.zone))
            MetricTile(title: "Accélérations", value: "\(session.repetitionsDone)/\(planned)", detail: "validées")
            MetricTile(title: "Temps actif", value: Format.duration(snap.activeTime))
            MetricTile(title: "Restant", value: "≈ " + Format.duration(snap.programRemaining),
                       detail: "selon la durée des accélérations")
            MetricTile(title: "Pas", value: snap.steps.map { "\($0)" } ?? "—",
                       detail: snap.steps == nil ? "montre" : snap.stepsSource.label)
        }
    }

    @ViewBuilder private var heartTile: some View {
        switch model.heartRate.status {
        case let .live(bpm, source, age):
            MetricTile(title: "Cardio", value: "\(bpm)", unit: "bpm", detail: "\(source.shortLabel) · \(Int(age)) s",
                       color: Theme.heart, large: true)
        case let .stale(bpm, source, age):
            MetricTile(title: "Cardio", value: "—", unit: "bpm", detail: "\(source.shortLabel) : \(bpm) il y a \(Int(age)) s",
                       color: .secondary, large: true)
        case .unavailable:
            MetricTile(title: "Cardio", value: "—", unit: "bpm", detail: "lancez l'exercice sur la montre", color: .secondary, large: true)
        }
    }

    // MARK: Commandes

    private var controls: some View {
        HStack(spacing: 12) {
            if paused {
                Button {
                    actionError = model.resumeSession()
                } label: {
                    Label("Reprendre", systemImage: "play.fill").font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    model.pauseSession()
                } label: {
                    Label("Pause", systemImage: "pause.fill").font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.warning)
            }
            Button(role: .destructive) {
                model.stopSession()
            } label: {
                Label("Terminer", systemImage: "stop.fill").font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.danger)
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }
}
