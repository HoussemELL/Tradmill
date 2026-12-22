import SwiftUI
import TreadCore

/// Bandeau « séance en cours », affiché en haut des onglets Programmes, Historique et Réglages
/// pendant une séance : temps, vitesse, FC. Un appui ramène à l'écran Séance.
struct ActiveSessionBanner: View {
    @Environment(AppModel.self) private var model
    let service: SessionService
    let open: () -> Void

    private var snap: SessionSnapshot { service.snapshot }

    private var paused: Bool {
        if case .paused = snap.status { return true }
        return false
    }

    private var title: String {
        let name = service.session.program?.name ?? "Séance libre"
        switch snap.status {
        case .starting, .resuming: return "\(name) · démarrage…"
        case .paused: return "\(name) · en pause"
        default: return name
        }
    }

    private var details: String {
        var parts = [Format.duration(snap.activeTime)]
        if service.session.isTreadmillFree {
            parts.append("\(service.session.repetitionsDone)/\(service.session.program?.plannedRepetitions ?? 0) accélérations")
        } else {
            let speed = model.treadmill.telemetry.isFresh(now: MonotonicClock.now()) ? model.treadmill.telemetry.speedKmh : nil
            parts.append("\(Format.speed(speed ?? snap.targetSpeed)) km/h")
        }
        if let bpm = model.heartRate.status.liveBPM { parts.append("\(bpm) bpm") }
        if let phase = snap.currentPhaseName, !snap.isFreeRun { parts.append(phase) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: paused ? "pause.circle.fill" : "figure.run.circle.fill")
                    .font(.title2)
                    .foregroundStyle(paused ? Theme.warning : Theme.accent)
                    .symbolEffect(.pulse, isActive: !paused)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.subheadline.bold()).lineLimit(1)
                    Text(details).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text("Ouvrir").font(.caption.bold()).foregroundStyle(Theme.accent)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .background(.regularMaterial)
            .overlay(alignment: .bottom) { Divider() }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Séance en cours : \(title), \(details)")
        .accessibilityHint("Ouvre l'écran de la séance")
    }
}

extension SessionSnapshot {
    /// Séance commencée et pas terminée (bandeau affiché hors de l'onglet Séance).
    var isInProgress: Bool {
        switch status {
        case .starting, .running, .resuming, .paused: return true
        case .ready, .finished: return false
        }
    }
}
