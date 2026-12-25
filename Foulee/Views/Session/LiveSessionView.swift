import SwiftUI
import TreadCore

/// Séance en cours : gros chiffres, peu de texte, commandes toujours visibles.
struct LiveSessionView: View {
    @Environment(AppModel.self) private var model
    let service: SessionService
    @State private var actionError: String?
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// iPad (ou grand écran) : indicateurs sur 4 colonnes.
    private var regular: Bool { sizeClass == .regular }
    private var snap: SessionSnapshot { service.snapshot }
    private var tm: TreadmillService { model.treadmill }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                banners
                if !snap.isFreeRun { phaseHeader }
                if snap.autoActive { autopilotCard }
                metricsGrid
                manualControls
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .readableWidth(regular ? 1100 : 760)
        .screenBackground()
        .safeAreaInset(edge: .bottom) { mainControls }
        .onChange(of: model.banner) { _, new in
            guard new != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { model.banner = nil }
        }
        .onChange(of: model.notice) { _, new in
            guard new != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { model.notice = nil }
        }
    }

    // MARK: Bandeaux

    @ViewBuilder private var banners: some View {
        if let n = model.notice { Banner(text: n, color: Theme.accent, systemImage: "applewatch") }
        if isLinkLost {
            Banner(text: "Connexion perdue : l'état du tapis est inconnu. Utilisez son bouton ou la clé de sécurité. Rien ne redémarrera sans votre action.",
                   color: Theme.danger, systemImage: "antenna.radiowaves.left.and.right.slash")
        }
        if case let .paused(.machineStopped(reason)) = snap.status {
            Banner(text: "Tapis arrêté (\(reason)). Appuyez sur Reprendre quand vous êtes prêt.", color: Theme.warning)
        }
        if snap.status == .starting || snap.status == .resuming {
            Banner(text: tm.beltState == .startUnconfirmed
                   ? "Start acquitté mais aucun mouvement observé. Aucun nouvel essai automatique."
                   : "Démarrage : \(tm.beltState.label)",
                   color: tm.beltState == .startUnconfirmed ? Theme.danger : Theme.accent,
                   systemImage: tm.beltState == .startUnconfirmed ? "exclamationmark.octagon.fill" : "hourglass")
        }
        if tm.settlingInitialSpeed {
            Banner(text: String(format: "Démarrage : le tapis se stabilise à %@ km/h, la consigne de %.1f km/h suit dans quelques secondes",
                                Format.speed(freshSpeed), snap.targetSpeed),
                   color: Theme.accent, systemImage: "hourglass")
        }
        if tm.speed.status == .mismatch, let req = tm.speed.verifying {
            Banner(text: String(format: "Écart vitesse : consigne %.1f %@, mesure %@ km/h", req,
                                tm.speed.unanswered != nil ? "sans réponse" : "acquittée", Format.speed(tm.telemetry.speedKmh))
                   + (tm.speed.machineReported.map { String(format: " · le tapis annonce %.1f", $0) } ?? ""))
        }
        if case let .failed(m) = tm.speed.status { Banner(text: "Vitesse : \(m)", color: Theme.danger) }
        if let cap = snap.intensityCap {
            HStack(spacing: 8) {
                Banner(text: "Intensité réduite : efforts plafonnés à \(Format.speed(cap)) km/h",
                       color: Theme.speed, systemImage: "tortoise.fill")
                Button("Rétablir") { service.session.restoreIntensity() }
                    .buttonStyle(.borderedProminent).tint(Theme.speed)
                    .accessibilityLabel("Rétablir l'intensité prévue des efforts")
            }
        } else if snap.overrideActive && !snap.autoActive {
            Banner(text: "Consigne manuelle jusqu'au prochain palier", color: Theme.speed, systemImage: "hand.raised.fill")
        }
        if snap.canExtendCooldown {
            HStack(spacing: 8) {
                Banner(text: "Retour au calme : prolongeable au-delà de la durée prévue", color: Theme.accent, systemImage: "figure.walk")
                Button("Prolonger") { service.session.extendCooldown() }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .accessibilityLabel("Prolonger le retour au calme jusqu'à l'arrêt")
            }
        } else if snap.cooldownExtended {
            Banner(text: "Retour au calme prolongé : le tapis continue à la même vitesse après la fin du programme. Arrêtez quand vous voulez.",
                   color: Theme.accent, systemImage: "figure.walk")
        }
        if snap.lockedProtocol && snap.protocolModified {
            Banner(text: "Programme modifié pendant la séance : elle ne sera pas comparée aux autres.",
                   color: Theme.warning, systemImage: "lock.open.fill")
        }
        if let a = model.banner { Banner(text: a, color: Theme.heart, systemImage: "heart.text.square.fill") }
        if let e = actionError { Banner(text: e, color: Theme.danger) }
    }

    private var isLinkLost: Bool {
        if tm.beltState == .linkLost { return true }
        if case .paused(.connectionLost) = snap.status { return true }
        return false
    }

    // MARK: Phase

    private var phaseHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Circle().fill(Theme.phaseColor(snap.currentPhaseKind)).frame(width: 12, height: 12)
                Text(snap.currentPhaseName ?? "—").font(.title3.bold()).lineLimit(1)
                Spacer()
                Text(Format.duration(snap.phaseRemaining))
                    .font(.system(.title2, design: .rounded).bold()).monospacedDigit()
                    .accessibilityLabel("Reste \(Format.duration(snap.phaseRemaining)) dans la phase")
            }
            if let el = snap.phaseElapsed, let rem = snap.phaseRemaining, el + rem > 0 {
                ProgressView(value: el, total: el + rem).tint(Theme.phaseColor(snap.currentPhaseKind))
            }
            if let p = service.program {
                ProgramTimeline(program: p, elapsed: Double(p.totalDurationSeconds) - (snap.programRemaining ?? 0))
                    .frame(height: 10)
                HStack {
                    if let i = snap.phaseIndex { Text("Phase \(i + 1)/\(snap.phaseCount)") }
                    Spacer()
                    Text("Programme : reste \(Format.duration(snap.programRemaining))").monospacedDigit()
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            if let next = snap.nextPhaseName {
                Label("Ensuite : \(next) · \(snap.nextPhaseSummary ?? "")", systemImage: "arrow.right.circle")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Label("Dernière phase", systemImage: "flag.checkered").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .card(padding: 12)
        .accessibilityElement(children: .combine)
    }

    // MARK: Pilotage FC

    private var autopilotColor: Color {
        switch snap.autoMode {
        case .regulating?: return Theme.accent
        case .heartRateLost?: return Theme.danger
        case .heartRateGap?, .suspended?: return Theme.warning
        case .manual?: return Theme.speed
        default: return .secondary
        }
    }

    private var autopilotCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "heart.circle.fill").foregroundStyle(autopilotColor)
                Text("Pilotage FC · zone \(snap.autoZone?.zone ?? 2)").font(.headline)
                Spacer()
                Text("\(snap.autoAdjustments) ajust.").font(.caption).foregroundStyle(.secondary)
            }
            if let z = snap.autoZone {
                Text("Zone visée \(z.lower)–\(z.upper) bpm · FC filtrée \(snap.autoFilteredBPM.map(String.init) ?? "—")")
                    .font(.subheadline).monospacedDigit()
            }
            Text(snap.autoStatus ?? "").font(.subheadline).foregroundStyle(autopilotColor)
            if snap.autoMode == .manual {
                Button {
                    service.session.resumeAutopilot()
                } label: {
                    Label("Réactiver le pilotage FC", systemImage: "arrow.uturn.backward.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            } else {
                Text("Les boutons de vitesse reprennent la main immédiatement.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
    }

    // MARK: Indicateurs

    private var metricsGrid: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: regular ? 4 : 2)
        return LazyVGrid(columns: cols, spacing: 10) {
            MetricTile(title: "Vitesse réelle", value: Format.speed(freshSpeed), unit: "km/h",
                       detail: speedDetail, color: Theme.speed, large: true)
            heartTile
            MetricTile(title: "Allure", value: Format.pace(freshSpeed), unit: "min/km",
                       detail: String(format: "cible %@", Format.pace(snap.targetSpeed)), color: Theme.speed)
            MetricTile(title: "Zone", value: Theme.zoneName(snap.zone), detail: zoneDetail, color: Theme.zoneColor(snap.zone))
            MetricTile(title: "Pas", value: snap.steps.map { "\($0)" } ?? "—",
                       detail: snap.steps == nil ? "aucune source" : snap.stepsSource.label)
            MetricTile(title: "Distance", value: Format.distance(snap.distanceMeters),
                       detail: snap.distanceSource == .estimated ? "calculée depuis la vitesse" : snap.distanceSource.label)
            MetricTile(title: "Temps actif", value: Format.duration(snap.activeTime))
            MetricTile(title: snap.isFreeRun ? "Énergie" : "Restant",
                       value: snap.isFreeRun ? kcalValue : Format.duration(snap.programRemaining),
                       detail: snap.isFreeRun ? kcalDetail : nil)
        }
    }

    private var freshSpeed: Double? {
        tm.telemetry.isFresh(now: MonotonicClock.now()) ? tm.telemetry.speedKmh : nil
    }

    private var speedDetail: String {
        var s = String(format: "Cible %.1f", snap.targetSpeed)
        if let v = freshSpeed { s += String(format: " · écart %+.1f", v - snap.targetSpeed) }
        switch tm.speed.status {
        case .pending: s += " · envoyée"
        case .acknowledged: s += " · acquittée"
        case .unanswered: s += " · sans réponse"
        case .deferred: s += tm.settlingInitialSpeed ? " · envoi après stabilisation" : " · en attente"
        default: break
        }
        return s
    }

    @ViewBuilder private var heartTile: some View {
        switch model.heartRate.status {
        case let .live(bpm, source, age):
            MetricTile(title: "Cardio", value: "\(bpm)", unit: "bpm",
                       detail: "\(source.shortLabel) · \(Int(age)) s · \(Theme.zoneName(snap.zone))", color: Theme.heart, large: true)
        case let .stale(bpm, source, age):
            MetricTile(title: "Cardio", value: "—", unit: "bpm",
                       detail: "\(source.shortLabel) : \(bpm) il y a \(Int(age)) s", color: .secondary, large: true,
                       accessibilityValue: "Mesure périmée")
        case .unavailable:
            MetricTile(title: "Cardio", value: "—", unit: "bpm", detail: "indisponible", color: .secondary, large: true)
        }
    }

    private var zoneDetail: String {
        var parts: [String] = []
        if let t = snap.currentTargetZone { parts.append("cible Z\(t)") }
        if let z = snap.zone, z >= 0, z < snap.zoneSeconds.count {
            parts.append(Format.duration(snap.zoneSeconds[z]) + " dans la zone")
        }
        return parts.joined(separator: " · ")
    }

    private var kcalValue: String {
        if let k = snap.watchKcal { return String(format: "%.0f", k) }
        if let k = snap.treadmillKcal { return String(format: "%.0f", k) }
        if let k = snap.estimatedKcal { return String(format: "%.0f", k) }
        return "—"
    }

    private var kcalDetail: String {
        if snap.watchKcal != nil { return "kcal actives (Watch)" }
        if snap.treadmillKcal != nil { return "kcal (tapis)" }
        if snap.estimatedKcal != nil { return "kcal estimées" }
        return "kcal"
    }

    // MARK: Commandes

    private var manualControls: some View {
        VStack(spacing: 10) {
            adjustRow(title: "Consigne vitesse", value: String(format: "%.1f km/h", snap.targetSpeed), color: Theme.speed,
                      minus: { act { try service.session.adjustSpeed(by: -max(tm.capabilities.speed.incrementKmh, 0.1) * 5).get() } },
                      minusSmall: { act { try service.session.adjustSpeed(by: -max(tm.capabilities.speed.incrementKmh, 0.1)).get() } },
                      plusSmall: { act { try service.session.adjustSpeed(by: max(tm.capabilities.speed.incrementKmh, 0.1)).get() } },
                      plus: { act { try service.session.adjustSpeed(by: max(tm.capabilities.speed.incrementKmh, 0.1) * 5).get() } })
            if !snap.isFreeRun && snap.nextPhaseName != nil {
                Button {
                    service.session.skipToNextPhase()
                } label: {
                    Label("Phase suivante", systemImage: "forward.end.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func adjustRow(title: String, value: String, color: Color,
                           minus: (() -> Void)?, minusSmall: @escaping () -> Void,
                           plusSmall: @escaping () -> Void, plus: (() -> Void)?) -> some View {
        HStack(spacing: 8) {
            if let minus { stepButton("chevron.down.2", label: "\(title) moins 5 crans", action: minus) }
            stepButton("minus", label: "\(title) moins", action: minusSmall)
            VStack(spacing: 0) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value).font(.title3.bold()).monospacedDigit().foregroundStyle(color)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            stepButton("plus", label: "\(title) plus", action: plusSmall)
            if let plus { stepButton("chevron.up.2", label: "\(title) plus 5 crans", action: plus) }
        }
    }

    private func stepButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title3.bold()).frame(width: 48, height: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(label)
    }

    private func act(_ f: () throws -> Void) {
        do { try f(); actionError = nil } catch { actionError = "\(error)" }
    }

    private var mainControls: some View {
        HStack(spacing: 12) {
            if service.session.isPaused {
                Button {
                    actionError = model.resumeSession()
                } label: {
                    Label("Reprendre", systemImage: "play.fill").font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!tm.connection.isReady)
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
                Label("Arrêter", systemImage: "stop.fill").font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.danger)
            .accessibilityHint("Arrête le tapis et termine la séance")
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }
}

/// Résumé de fin de séance.
struct FinishedSessionView: View {
    @Environment(AppModel.self) private var model
    let service: SessionService

    var body: some View {
        let stored = service.session.record
        let r = model.displayRecord(stored)
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 56)).foregroundStyle(Theme.accent)
                Text("Séance terminée").font(.title.bold())
                PerceivedExertionCard(recordID: r.id, initial: r.perceivedExertion)
                let treadmillFree = r.program?.isTreadmillFree == true
                if !treadmillFree, model.treadmill.beltState != .stopped && model.treadmill.beltState != .idle && model.treadmill.beltState != .disconnected {
                    Banner(text: "Arrêt non confirmé par la télémétrie (\(model.treadmill.beltState.label)). Vérifiez le tapis.",
                           color: Theme.danger)
                }
                if treadmillFree {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        MetricTile(title: "Temps actif", value: Format.duration(r.activeSeconds))
                        let reps = RepetitionAnalysis.summary(r)
                        MetricTile(title: "Accélérations", value: "\(reps?.completed ?? 0)/\(reps?.planned ?? 0)", detail: "validées")
                        if let steps = r.steps { MetricTile(title: "Pas", value: "\(steps)", detail: r.stepsSourceLabel) }
                    }
                } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    MetricTile(title: "Temps actif", value: Format.duration(r.activeSeconds))
                    MetricTile(title: "Distance", value: Format.distance(r.distanceMeters))
                    // Sans podomètre : pas de case vide, l'allure moyenne prend la ligne.
                    if let steps = r.steps {
                        MetricTile(title: "Pas", value: "\(steps)", detail: r.stepsSourceLabel)
                        MetricTile(title: "Allure moy.", value: Format.pace(r.avgSpeed), unit: "min/km")
                    }
                }
                if r.steps == nil {
                    MetricTile(title: "Allure moy.", value: Format.pace(r.avgSpeed), unit: "min/km")
                }
                }
                if let warning = r.stepCheck(walkingStepLength: model.settings.session.strideLengthMeters,
                                             calibration: model.stepCalibration)?.warning {
                    Banner(text: warning)
                }
                SessionInsightsView(record: r)
                ZoneBars(seconds: r.zoneSeconds)
                ZoneMethodNote(record: stored, zones: model.settings.session.zones)
                Button {
                    model.closeFinishedSession()
                } label: {
                    Text("Nouvelle séance").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
            }
            .padding()
        }
        .readableWidth()
        .screenBackground()
    }
}
