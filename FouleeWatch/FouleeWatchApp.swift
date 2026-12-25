import SwiftUI
import HealthKit
import WatchKit
import TreadCore

@main
struct FouleeWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(WorkoutManager.shared)
                .onAppear { WatchScenario.start(WorkoutManager.shared) }
        }
    }
}

/// Reçoit la configuration d'exercice envoyée par l'iPhone (`startWatchApp(with:)`) quand une
/// séance est lancée sur l'iPhone.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        let activity = workoutConfiguration.activityType
        let outdoor = workoutConfiguration.locationType == .outdoor
        Task { @MainActor in
            await WorkoutManager.shared.start(activity: activity, outdoor: outdoor)
        }
    }

    /// watchOS relance l'app alors qu'un exercice était en cours (plantage, fermeture) :
    /// on reprend ce même exercice.
    func handleActiveWorkoutRecovery() {
        Task { @MainActor in
            await WorkoutManager.shared.recoverActiveWorkout()
        }
    }
}

struct WatchRootView: View {
    @Environment(WorkoutManager.self) private var manager

    var body: some View {
        switch manager.phase {
        case .ended:
            EndedView()
        case .starting, .running, .paused, .ending:
            LiveView()
        case .idle, .failed:
            HomeView()
        }
    }
}

// MARK: - Style commun (mêmes couleurs que l'iPhone)

enum WatchStyle {
    static let accent = Color(red: 0.20, green: 0.83, blue: 0.60)
    static let speed = Color(red: 0.22, green: 0.74, blue: 0.97)
    static let incline = Color(red: 0.98, green: 0.75, blue: 0.14)
    static let heart = Color(red: 0.96, green: 0.30, blue: 0.40)

    static func zoneColor(_ zone: Int?) -> Color {
        switch zone {
        case 1: return Color(red: 0.55, green: 0.62, blue: 0.70)
        case 2: return Color(red: 0.22, green: 0.62, blue: 0.95)
        case 3: return Color(red: 0.20, green: 0.80, blue: 0.45)
        case 4: return Color(red: 0.98, green: 0.62, blue: 0.10)
        case 5: return Color(red: 0.94, green: 0.25, blue: 0.30)
        default: return Color(white: 0.45)
        }
    }

    static func phaseColor(_ kind: PhaseKind) -> Color {
        switch kind {
        case .warmup: return Color(red: 0.98, green: 0.75, blue: 0.14)
        case .work: return Color(red: 0.94, green: 0.33, blue: 0.31)
        case .recovery: return Color(red: 0.22, green: 0.62, blue: 0.95)
        case .cooldown: return Color(red: 0.55, green: 0.50, blue: 0.95)
        case .steady: return accent
        }
    }

    static func zoneName(_ zone: Int?) -> String {
        switch zone {
        case 0: return "Sous Z1"
        case let z?: return "Zone \(z)"
        default: return "—"
        }
    }

    static func duration(_ t: Double?) -> String {
        guard let t, t.isFinite else { return "—" }
        let s = max(0, Int(t))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }

    static func minutes(_ seconds: Int) -> String {
        seconds % 60 == 0 ? "\(seconds / 60) min" : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    static func speed(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "—" }

    /// Allure « 5'32" » (s/km).
    static func pace(_ secondsPerKm: Double?) -> String {
        guard let p = secondsPerKm, p.isFinite, p > 0, p < 3600 else { return "—" }
        let s = Int(p.rounded())
        return String(format: "%d'%02d\"", s / 60, s % 60)
    }

    /// « 4,32 » km (2 décimales sous 10 km).
    static func km(_ meters: Double?) -> String {
        guard let m = meters else { return "—" }
        return String(format: m < 10_000 ? "%.2f" : "%.1f", m / 1000).replacingOccurrences(of: ".", with: ",")
    }
    static func incline(_ v: Double?) -> String { v.map { String(format: "%.0f", $0) } ?? "—" }
}

// MARK: - Accueil : Mes programmes

struct HomeView: View {
    @Environment(WorkoutManager.self) private var manager
    @State private var path: [WatchProgramSummary] = []
    @State private var confirmFree = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section { PhoneStatusRow() }
                launchSection
                if let follow = manager.phoneSessionToFollow {
                    Section {
                        Button {
                            manager.followPhoneSession()
                        } label: {
                            Label {
                                VStack(alignment: .leading) {
                                    Text("Séance en cours").font(.headline)
                                    Text("\(follow.name) · suivre ici").font(.caption2).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "figure.walk.motion").foregroundStyle(WatchStyle.accent)
                            }
                        }
                    }
                }
                Section {
                    if manager.programs.isEmpty {
                        Text(manager.context == nil
                             ? "Ouvrez Foulée sur l'iPhone pour recevoir vos programmes."
                             : "Aucun programme sur l'iPhone.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(manager.programs) { p in
                        NavigationLink(value: p) { ProgramRow(program: p) }
                    }
                } header: {
                    Text("Mes programmes")
                }
                Section {
                    Button { confirmFree = true } label: {
                        Label("Séance libre sur le tapis", systemImage: "speedometer")
                    }
                    .disabled(!canStart)
                    NavigationLink {
                        FreeWorkoutView()
                    } label: {
                        Label("Exercice sans tapis", systemImage: "heart.text.square")
                    }
                } header: {
                    Text("Autres")
                }
            }
            .navigationTitle("Foulée")
            .navigationDestination(for: WatchProgramSummary.self) { p in
                ProgramDetailView(program: p) { path.removeAll() }
            }
            .confirmationDialog("Démarrer le tapis ?", isPresented: $confirmFree, titleVisibility: .visible) {
                Button("Démarrer") { manager.startProgram(nil) }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Séance libre à la vitesse de départ réglée sur l'iPhone.")
            }
            .onAppear {
                manager.requestContext()
                if let name = WatchScenario.value("-FouleeOpen"), let p = manager.programs.first(where: { $0.name == name }), path.isEmpty {
                    path = [p]
                }
            }
        }
    }

    private var canStart: Bool {
        (manager.context?.treadmill.ready ?? false) && manager.phoneReachable && manager.context?.activeSessionID == nil
    }

    @ViewBuilder private var launchSection: some View {
        switch manager.launch {
        case let .requesting(name):
            Section {
                HStack(spacing: 8) {
                    ProgressView().frame(width: 24)
                    VStack(alignment: .leading) {
                        Text("Démarrage…").font(.headline)
                        Text(name).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        case let .refused(why):
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Non démarré", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(why).font(.caption2)
                    Button("OK") { manager.dismissLaunchMessage() }
                }
            }
        case .none:
            EmptyView()
        }
    }
}

/// iPhone joignable et état du tapis.
struct PhoneStatusRow: View {
    @Environment(WorkoutManager.self) private var manager

    var body: some View {
        let t = manager.context?.treadmill
        let ready = (t?.ready ?? false) && manager.phoneReachable
        HStack(spacing: 8) {
            Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(ready ? WatchStyle.accent : .orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(title(t)).font(.footnote.weight(.semibold)).lineLimit(1)
                Text(detail(t)).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func title(_ t: WatchTreadmillBrief?) -> String {
        guard manager.phoneReachable else { return "iPhone injoignable" }
        guard let t else { return "iPhone relié" }
        return t.ready ? (t.name ?? "Tapis") + " prêt" : "Tapis non connecté"
    }

    private func detail(_ t: WatchTreadmillBrief?) -> String {
        guard manager.phoneReachable else { return "Ouvrez Foulée sur l'iPhone, à proximité." }
        guard let t else { return "En attente des programmes…" }
        if t.ready { return t.simulated ? "Simulateur (aucun vrai tapis)" : "Prêt à démarrer depuis la montre" }
        return "Connectez le tapis dans Foulée sur l'iPhone."
    }
}

struct ProgramRow: View {
    let program: WatchProgramSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(program.name).font(.headline).lineLimit(2)
                if program.isAuto { Image(systemName: "heart.circle.fill").foregroundStyle(WatchStyle.accent).font(.caption) }
                if program.isLocked && !program.isTemplate { Image(systemName: "lock.fill").foregroundStyle(.orange).font(.caption2) }
            }
            if let v = program.variantLabel {
                Text(v + (program.advanced ? " · avancé" : ""))
                    .font(.caption2).foregroundStyle(program.advanced ? Color.orange : Color.secondary)
            } else if program.level != nil || program.advanced {
                Text([program.level.map { $0 == 1 ? "Niveau 1" : "Niveau \($0) · progression" }, program.advanced ? "Avancé" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption2).foregroundStyle(program.advanced ? Color.orange : Color.secondary)
            }
            Text(program.treadmillFree == true
                 ? "≈ \(WatchStyle.minutes(program.totalSeconds)) · dehors, sans tapis"
                 : "\(WatchStyle.minutes(program.totalSeconds)) · max \(WatchStyle.speed(program.maxSpeedKmh)) km/h")
                .font(.caption2).foregroundStyle(.secondary)
            StepStrip(program: program).frame(height: 5)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(program.name), \(program.totalSeconds / 60) minutes\(program.isAuto ? ", vitesse pilotée par la fréquence cardiaque" : "")")
    }
}

/// Bande colorée des étapes, proportionnelle à leur durée.
struct StepStrip: View {
    let program: WatchProgramSummary

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 1) {
                ForEach(Array(flat.enumerated()), id: \.offset) { _, s in
                    Rectangle().fill(WatchStyle.phaseColor(s.kind))
                        .frame(width: max(1, geo.size.width * Double(s.seconds) / Double(max(program.totalSeconds, 1)) - 1))
                }
            }
        }
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private var flat: [WatchProgramStep] {
        program.groups.flatMap { g in (0..<max(g.repeatCount, 1)).flatMap { _ in g.steps } }
    }
}

// MARK: - Détail d'un programme

struct ProgramDetailView: View {
    @Environment(WorkoutManager.self) private var manager
    let program: WatchProgramSummary
    let onStart: () -> Void
    @State private var confirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(program.name).font(.title3.bold())
                HStack(spacing: 10) {
                    stat(WatchStyle.minutes(program.totalSeconds), "durée")
                    stat(WatchStyle.speed(program.maxSpeedKmh), "km/h max")
                }
                StepStrip(program: program).frame(height: 6)
                startButton
                if program.isAuto {
                    Label("Vitesse réglée par votre FC pour rester en zone 2.", systemImage: "heart.circle")
                        .font(.caption2).foregroundStyle(WatchStyle.accent)
                }
                Text("Étapes").font(.headline).padding(.top, 4)
                ForEach(Array(program.groups.enumerated()), id: \.offset) { _, g in
                    if g.isBlock {
                        Text(g.title).font(.caption.bold()).foregroundStyle(.secondary)
                    }
                    ForEach(Array(g.steps.enumerated()), id: \.offset) { _, s in
                        StepRow(step: s).padding(.leading, g.isBlock ? 8 : 0)
                    }
                }
                if !program.notes.isEmpty {
                    Text(program.notes).font(.caption2).foregroundStyle(.secondary).padding(.top, 4)
                }
            }
        }
        .navigationTitle("Programme")
        .confirmationDialog("Démarrer le tapis ?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Démarrer") {
                manager.startProgram(program)
                onStart()
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text((program.advanced ? "Programme avancé, à réserver après validation des niveaux précédents. " : "")
                 + "Le tapis démarre lentement puis suit « \(program.name) ». Gardez la clé de sécurité attachée.")
        }
    }

    private var ready: Bool {
        (manager.context?.treadmill.ready ?? false) && manager.phoneReachable && manager.context?.activeSessionID == nil
    }

    @ViewBuilder private var startButton: some View {
        Button { confirm = true } label: {
            Label("Démarrer", systemImage: "play.fill").frame(maxWidth: .infinity)
        }
        .tint(WatchStyle.accent)
        .disabled(!ready)
        if !ready {
            Text(notReadyReason).font(.caption2).foregroundStyle(.orange)
        }
    }

    private var notReadyReason: String {
        if !manager.phoneReachable { return "iPhone injoignable." }
        if manager.context?.activeSessionID != nil { return "Une séance est déjà en cours." }
        return "Tapis non connecté à l'iPhone."
    }

    private func stat(_ v: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(.system(.body, design: .rounded).bold()).monospacedDigit()
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct StepRow: View {
    let step: WatchProgramStep

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(WatchStyle.phaseColor(step.kind)).frame(width: 4)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(step.name).font(.footnote.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(WatchStyle.minutes(step.seconds)).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                }
                if !step.speedText.isEmpty {
                    Text(step.speedText)
                        .font(.caption2).foregroundStyle(step.autoRange != nil ? WatchStyle.accent : .secondary)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// Exercice sans tapis (FC seulement) : option secondaire.
struct FreeWorkoutView: View {
    @Environment(WorkoutManager.self) private var manager

    var body: some View {
        List {
            Section {
                start("Course extérieure", "figure.run", .running, outdoor: true)
                start("Marche extérieure", "figure.walk", .walking, outdoor: true)
            } header: {
                Text("Dehors (GPS)")
            }
            Section {
                start("Course en salle", "figure.run.treadmill", .running, outdoor: false)
                start("Marche en salle", "figure.walk.treadmill", .walking, outdoor: false)
            } header: {
                Text("En salle")
            } footer: {
                Text("Fonctionne sans iPhone : FC et zones, temps, distance, allure, pas, cadence, calories. Enregistré dans Santé (avec le tracé GPS dehors).")
            }
            if case let .failed(m) = manager.phase {
                Text(m).font(.footnote).foregroundStyle(.red)
            }
        }
        .navigationTitle("Sans tapis")
    }

    private func start(_ title: String, _ icon: String, _ activity: HKWorkoutActivityType, outdoor: Bool) -> some View {
        Button {
            Task { await manager.start(activity: activity, outdoor: outdoor, standaloneTitle: title) }
        } label: {
            Label(title, systemImage: icon)
        }
    }
}

// MARK: - Séance en cours

/// Pages horizontales, comme l'app Exercice : commandes à gauche, mesures au centre,
/// programme puis temps par zone à droite.
struct LiveView: View {
    @Environment(WorkoutManager.self) private var manager
    @State private var page = WatchScenario.intValue("-FouleePage") ?? 1

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            TabView(selection: $page) {
                ControlsPage(now: context.date).tag(0)
                if manager.isStandalone {
                    SoloMetricsPage(now: context.date).tag(1)
                    SoloDetailsPage(now: context.date).tag(2)
                } else {
                    MetricsPage(now: context.date).tag(1)
                    if manager.live?.treadmillFree != true { SpeedPage(now: context.date).tag(4) }
                    ProgramPage(now: context.date).tag(2)
                }
                ZoneTimePage().tag(3)
            }
            .tabViewStyle(.page)
        }
    }
}

/// Vitesse du tapis : +/− envoyés à l'iPhone, qui pilote le tapis (séance lancée depuis l'iPhone
/// ou depuis la montre).
struct SpeedPage: View {
    @Environment(WorkoutManager.self) private var manager
    let now: Date

    var body: some View {
        let linked = manager.isPhoneLinked(now: now)
        let l = linked ? manager.live : nil
        let active = l.map { $0.state == .running || $0.state == .paused } ?? false
        let target = manager.displayedTargetSpeed(now: now)
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(WatchStyle.speed(l?.speedKmh))
                    .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(WatchStyle.speed)
                Text("km/h").font(.caption2).foregroundStyle(.secondary)
            }
            Text(target.map { String(format: "Consigne %.1f", $0) } ?? "Consigne —")
                .font(.caption2).monospacedDigit()
                .foregroundStyle(manager.pendingSpeed != nil ? Color.orange : Color.secondary)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    step(-0.5, "−0,5")
                    step(0.5, "+0,5")
                }
                GridRow {
                    step(-0.1, "−0,1")
                    step(0.1, "+0,1")
                }
            }
            .disabled(!active)
            if !linked {
                Text("iPhone non relié").font(.caption2).foregroundStyle(.orange)
            } else if l?.canExtendCooldown == true {
                Button { manager.requestExtendCooldown() } label: {
                    Text("Prolonger le retour au calme").font(.system(size: 11)).frame(maxWidth: .infinity)
                }
                .tint(WatchStyle.speed)
            } else if l?.cooldownExtended == true {
                Text("Retour au calme prolongé : arrêtez quand vous voulez").font(.system(size: 10)).foregroundStyle(.secondary)
            } else if let cap = l?.intensityCapKmh {
                Button { manager.requestRestoreIntensity() } label: {
                    Text(String(format: "Efforts ≤ %.1f · Rétablir", cap)).font(.system(size: 11)).frame(maxWidth: .infinity)
                }
                .tint(WatchStyle.speed)
                .accessibilityLabel(String(format: "Efforts plafonnés à %.1f km/h. Rétablir l'intensité prévue.", cap))
            } else if let a = l?.autopilotStatus, l?.autopilotManual != true {
                Text("Pilotage FC actif : changer la vitesse le suspend").font(.system(size: 10)).foregroundStyle(.secondary)
                    .accessibilityLabel(a)
            } else if let a = l?.alert, a.hasPrefix("Vitesse") {
                Text(a).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(2)
            }
        }
    }

    private func step(_ delta: Double, _ label: String) -> some View {
        Button { manager.requestSpeedChange(by: delta) } label: {
            Text(label).font(.headline.monospacedDigit()).frame(maxWidth: .infinity)
        }
        .tint(delta > 0 ? WatchStyle.speed : .gray)
        .accessibilityLabel(delta > 0 ? "Accélérer de \(label.dropFirst()) km/h" : "Ralentir de \(label.dropFirst()) km/h")
    }
}

/// FC, zone, phase et tapis : l'essentiel d'un coup d'œil.
struct MetricsPage: View {
    @Environment(WorkoutManager.self) private var manager
    let now: Date

    private var bpm: Int? {
        guard let hr = manager.heartRate, let d = manager.heartRateDate, now.timeIntervalSince(d) < 15 else { return nil }
        return Int(hr.rounded())
    }

    var body: some View {
        let linked = manager.isPhoneLinked(now: now)
        let l = linked ? manager.live : nil
        let zone = bpm.flatMap { WatchLiveStatus.zone(for: $0, bounds: manager.zoneBounds) }
        VStack(alignment: .leading, spacing: 3) {
            if let l {
                statusLine(l)
            } else {
                Text(manager.phase == .paused ? "En pause" : "iPhone non relié").font(.caption2).foregroundStyle(.orange)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(bpm.map(String.init) ?? "—")
                    .font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(bpm == nil ? Color.secondary : Color.primary)
                Image(systemName: "heart.fill").font(.footnote).foregroundStyle(WatchStyle.heart)
                Spacer(minLength: 0)
                ZoneBadge(zone: zone, bounds: manager.zoneBounds)
            }
            if let z = zone, let b = bpm {
                ZoneGauge(bpm: b, zone: z, bounds: manager.zoneBounds)
            }
            if let l, l.treadmillFree == true {
                guidedBlock(l)
            } else if let l {
                HStack {
                    metric(WatchStyle.speed(l.speedKmh), "km/h", WatchStyle.speed)
                    Spacer()
                    metric(WatchStyle.pace(l.speedKmh.flatMap { $0 >= 0.5 ? 3600 / $0 : nil }), "/km", WatchStyle.speed)
                    Spacer()
                    metric(WatchStyle.duration(l.activeSeconds), "", .primary)
                }
                stepsLine
            } else {
                Text(WatchStyle.duration(manager.startDate.map { now.timeIntervalSince($0) })).font(.title3.monospacedDigit())
            }
        }
        .padding(.horizontal, 2)
    }

    /// Séance sans tapis : chrono de l'étape (temps écoulé pendant une accélération, restant
    /// sinon), accélérations validées et bouton « Terminé ».
    @ViewBuilder private func guidedBlock(_ l: WatchLiveStatus) -> some View {
        if l.openPhase == true {
            Button { manager.requestCompletePhase() } label: {
                VStack(spacing: 0) {
                    Text("Terminé").font(.title3.bold())
                    Text(l.phaseElapsed.map { String(format: "%.0f s", $0) } ?? "").font(.caption2).monospacedDigit()
                }
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .tint(WatchStyle.accent)
            .accessibilityLabel("Accélération terminée")
        } else {
            HStack {
                metric(WatchStyle.duration(l.phaseRemaining), "", .primary)
                Spacer()
                metric("\(l.repetitionsDone ?? 0)/\(l.repetitionsPlanned ?? 0)", "accél.", WatchStyle.accent)
            }
        }
    }

    /// Pas comptés par la montre depuis le début de l'exercice, et cadence de la dernière minute.
    private var stepsLine: some View {
        HStack(spacing: 4) {
            Image(systemName: "figure.walk").font(.caption2).foregroundStyle(.secondary)
            Text(manager.steps.map { "\(Int($0)) pas" } ?? "— pas")
                .font(.footnote.weight(.semibold)).monospacedDigit()
            Spacer(minLength: 2)
            Text(manager.cadence.map { "\(Int($0.rounded())) /min" } ?? "")
                .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(manager.steps.map { "\(Int($0)) pas" + (manager.cadence.map { ", cadence \(Int($0.rounded())) par minute" } ?? "") }
                            ?? "Pas indisponibles")
    }

    @ViewBuilder private func statusLine(_ l: WatchLiveStatus) -> some View {
        if l.treadmillLinkLost == true {
            Text("Tapis déconnecté").font(.caption2.bold()).foregroundStyle(.red)
        } else if let a = l.alert, a.hasPrefix("Reprise impossible") {
            Text("Reprise impossible").font(.caption2.bold()).foregroundStyle(.orange)
        } else if l.state == .paused {
            Text(l.stateLabel).font(.caption2.bold()).foregroundStyle(.orange).lineLimit(1)
        } else if let name = l.phaseName {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.caption2.bold()).lineLimit(1)
                Spacer(minLength: 2)
                // Temps restant dans l'étape : bien lisible d'un coup d'œil.
                // Accélération : temps écoulé (elle se termine sur « Terminé »), sinon temps restant.
                Text(l.openPhase == true ? String(format: "%.0f s", l.phaseElapsed ?? 0) : WatchStyle.duration(l.phaseRemaining))
                    .font(.system(size: 19, weight: .bold, design: .rounded)).monospacedDigit()
                    .accessibilityLabel("Reste \(WatchStyle.duration(l.phaseRemaining)) dans l'étape")
            }
        } else {
            Text(l.stateLabel).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func metric(_ v: String, _ unit: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(v).font(.system(.title3, design: .rounded).bold()).monospacedDigit().foregroundStyle(color)
            if !unit.isEmpty { Text(unit).font(.system(size: 10)).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ZoneBadge: View {
    let zone: Int?
    let bounds: [Int]

    var body: some View {
        Text(zone.map { "Z\($0)" } ?? "—").font(.system(.title3, design: .rounded).bold())
            .foregroundStyle(WatchStyle.zoneColor(zone))
            .accessibilityLabel(zone.map { "Zone \($0)" } ?? "Zone inconnue")
    }
}

/// Où se situe la FC dans sa zone : un repère sur la plage de la zone, bornes aux extrémités
/// (bpm compris dans la zone). Ce n'est pas une progression de séance : rien ne s'y remplit.
struct ZoneGauge: View {
    let bpm: Int
    let zone: Int
    let bounds: [Int]

    var body: some View {
        if let r = WatchLiveStatus.range(of: zone, bounds: bounds),
           let p = WatchLiveStatus.progress(of: bpm, in: zone, bounds: bounds) {
            let color = WatchStyle.zoneColor(zone)
            // Z1 sans plancher : pas de borne basse ; Z5 : jusqu'à la FC max.
            let low = r.lower == 0 ? "" : "\(r.lower)"
            let high = zone == 5 ? "\(r.upper)" : "\(r.upper - 1)"
            HStack(spacing: 4) {
                Text(low)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(color.opacity(0.3)).frame(height: 4)
                        Circle().fill(color).frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color.black, lineWidth: 1.5))
                            .offset(x: (geo.size.width - 10) * p)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 10)
                Text(high)
            }
            .font(.system(size: 10, weight: .semibold)).monospacedDigit()
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("FC \(bpm) dans la zone \(zone), de \(low.isEmpty ? "moins de" : low) à \(high) bpm")
        }
    }
}

/// Étape en cours, temps restant, étape suivante, pilotage FC.
struct ProgramPage: View {
    @Environment(WorkoutManager.self) private var manager
    let now: Date

    var body: some View {
        ScrollView {
            if let l = manager.live, manager.isPhoneLinked(now: now) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l.programName ?? "Séance libre").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    if let name = l.phaseName {
                        Text(name).font(.headline).lineLimit(2)
                        HStack {
                            Text("reste \(WatchStyle.duration(l.phaseRemaining))").monospacedDigit()
                            Spacer()
                            if let i = l.phaseIndex { Text("\(i + 1)/\(l.phaseCount)").foregroundStyle(.secondary) }
                        }
                        .font(.footnote)
                        if let rem = l.programRemaining {
                            ProgressView(value: l.activeSeconds, total: max(l.activeSeconds + rem, 1)).tint(WatchStyle.accent)
                            Text("Programme : reste \(WatchStyle.duration(rem))").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    Text(String(format: "Consigne %.1f km/h", l.targetSpeedKmh))
                        .font(.caption2)
                    if let next = l.nextPhaseName {
                        Label(next, systemImage: "arrow.right.circle").font(.caption2).foregroundStyle(.secondary)
                    }
                    if let a = l.autopilotStatus {
                        Label(a, systemImage: "heart.circle").font(.caption2).foregroundStyle(WatchStyle.accent)
                    }
                    if let alert = l.alert {
                        Text(alert).font(.caption2).foregroundStyle(.orange)
                    }
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "iphone.slash").font(.title2).foregroundStyle(.secondary)
                    Text("iPhone non relié").font(.headline)
                    Text("Le programme s'affiche quand Foulée tourne sur l'iPhone à proximité.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
        }
    }
}

/// Temps passé dans chaque zone.
// MARK: - Exercice autonome (sans tapis ni iPhone)

/// Temps, FC et zone, distance et allure : l'essentiel d'une course ou d'une marche.
struct SoloMetricsPage: View {
    @Environment(WorkoutManager.self) private var manager
    let now: Date

    private var bpm: Int? {
        guard let hr = manager.heartRate, let d = manager.heartRateDate, now.timeIntervalSince(d) < 15 else { return nil }
        return Int(hr.rounded())
    }

    var body: some View {
        let zone = bpm.flatMap { WatchLiveStatus.zone(for: $0, bounds: manager.zoneBounds) }
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(manager.standaloneActivity ?? "Exercice").font(.caption2.bold()).lineLimit(1)
                Spacer(minLength: 2)
                if manager.phase == .paused { Text("Pause").font(.caption2.bold()).foregroundStyle(.orange) }
            }
            Text(WatchStyle.duration(manager.elapsed(at: now)))
                .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(manager.phase == .paused ? Color.orange : WatchStyle.accent)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(bpm.map(String.init) ?? "—")
                    .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                Image(systemName: "heart.fill").font(.footnote).foregroundStyle(WatchStyle.heart)
                Spacer(minLength: 0)
                ZoneBadge(zone: zone, bounds: manager.zoneBounds)
            }
            if let z = zone, let b = bpm {
                ZoneGauge(bpm: b, zone: z, bounds: manager.zoneBounds)
            }
            HStack(alignment: .firstTextBaseline) {
                value(WatchStyle.km(manager.distance), "km", WatchStyle.speed)
                Spacer()
                value(WatchStyle.pace(manager.currentPace), "/km", .primary)
            }
        }
        .padding(.horizontal, 2)
    }

    private func value(_ v: String, _ unit: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(v).font(.system(.title3, design: .rounded).bold()).monospacedDigit().foregroundStyle(color)
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

/// Pas, cadence, calories, FC moyenne, allure moyenne, GPS.
struct SoloDetailsPage: View {
    @Environment(WorkoutManager.self) private var manager
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row("Pas", manager.steps.map { "\(Int($0))" } ?? "—", "figure.walk")
            row("Cadence", manager.cadence.map { "\(Int($0.rounded())) /min" } ?? "—", "metronome")
            row("Calories", manager.activeEnergy.map { "\(Int($0.rounded())) kcal" } ?? "—", "flame.fill")
            row("FC moyenne", manager.averageHeartRate.map { "\(Int($0.rounded()))" } ?? "—", "heart")
            row("Allure moy.", WatchStyle.pace(manager.averagePace(at: now)) + " /km", "speedometer")
            if manager.gpsPoints > 0 || manager.gpsActive {
                row("GPS", manager.gpsPoints > 0 ? "actif" : "recherche…", "location.fill")
            }
        }
        .font(.footnote)
    }

    private func row(_ label: String, _ value: String, _ icon: String) -> some View {
        HStack {
            Label(label, systemImage: icon).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            Text(value).bold().monospacedDigit()
        }
    }
}

struct ZoneTimePage: View {
    @Environment(WorkoutManager.self) private var manager

    var body: some View {
        let secs = manager.zoneSeconds
        let total = max(secs.reduce(0, +), 1)
        VStack(alignment: .leading, spacing: 3) {
            Text("Temps par zone").font(.headline)
            ForEach((1...5).reversed(), id: \.self) { z in
                HStack(spacing: 4) {
                    Text("Z\(z)").font(.caption2.bold()).frame(width: 22, alignment: .leading)
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 3).fill(WatchStyle.zoneColor(z))
                            .frame(width: max(2, geo.size.width * (z < secs.count ? secs[z] : 0) / total))
                    }
                    .frame(height: 10)
                    Text(WatchStyle.duration(z < secs.count ? secs[z] : 0)).font(.caption2.monospacedDigit())
                        .frame(width: 44, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Zone \(z) : \(Int((z < secs.count ? secs[z] : 0) / 60)) minutes")
            }
        }
    }
}

/// Arrêter, Pause/Reprendre, Pilotage FC.
struct ControlsPage: View {
    @Environment(WorkoutManager.self) private var manager
    let now: Date
    @State private var confirmEnd = false

    private var paused: Bool {
        if manager.isPhoneLinked(now: now), let l = manager.live { return l.state == .paused }
        return manager.phase == .paused
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Button(role: .destructive) {
                    // Exercice autonome : confirmation (pas d'arrêt sur un appui involontaire).
                    if manager.isStandalone { confirmEnd = true } else { manager.requestStop() }
                } label: {
                    Label(manager.isStandalone ? "Terminer" : (manager.stopRequestedAt == nil ? "Arrêter" : "Arrêt en cours…"),
                          systemImage: "stop.fill")
                        .frame(maxWidth: .infinity)
                }
                .tint(.red)
                .accessibilityHint(manager.isStandalone ? "Termine l'exercice" : "Arrête le tapis et termine la séance")
                if paused {
                    Button { manager.requestResume() } label: {
                        Label("Reprendre", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .tint(WatchStyle.accent)
                } else {
                    Button { manager.requestPause() } label: {
                        Label("Pause", systemImage: "pause.fill").frame(maxWidth: .infinity)
                    }
                    .tint(.orange)
                }
                if manager.live?.autopilotManual == true, manager.isPhoneLinked(now: now) {
                    Button { manager.requestAutopilot() } label: {
                        Label("Pilotage FC", systemImage: "heart.circle").frame(maxWidth: .infinity)
                    }
                }
                if manager.isStandalone {
                    Label("Exercice autonome : enregistré par la montre", systemImage: "applewatch")
                        .font(.caption2).foregroundStyle(.secondary)
                } else {
                    Label(manager.isPhoneLinked(now: now) ? "Tapis piloté par l'iPhone" : "iPhone non relié : exercice seulement",
                          systemImage: manager.isPhoneLinked(now: now) ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let w = manager.warning { Text(w).font(.caption2).foregroundStyle(.red) }
                if manager.isPhoneLinked(now: now), let a = manager.live?.alert {
                    Text(a).font(.caption2).foregroundStyle(.orange)
                }
            }
        }
        .confirmationDialog("Terminer l'exercice ?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("Terminer et enregistrer") { manager.requestStop() }
            Button("Continuer", role: .cancel) {}
        }
    }
}

struct EndedView: View {
    @Environment(WorkoutManager.self) private var manager

    private func summary(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value).bold().monospacedDigit()
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(WatchStyle.accent)
                Text("Séance terminée").font(.headline)
                if let t = manager.linkedTitle { Text(t).font(.footnote).foregroundStyle(.secondary) }
                if case let .ended(saved) = manager.phase {
                    Text(saved ? "Enregistrée dans Santé" : (manager.simulated ? "Exercice simulé (non enregistré)" : "Non enregistrée dans Santé"))
                        .font(.caption2).multilineTextAlignment(.center)
                }
                if manager.isStandalone {
                    VStack(alignment: .leading, spacing: 2) {
                        summary("Durée", WatchStyle.duration(manager.elapsed(at: Date())))
                        summary("Distance", WatchStyle.km(manager.distance) + " km")
                        summary("Allure moy.", WatchStyle.pace(manager.averagePace(at: Date())) + " /km")
                        summary("Pas", manager.steps.map { "\(Int($0))" } ?? "—")
                        summary("Calories", manager.activeEnergy.map { "\(Int($0.rounded())) kcal" } ?? "—")
                        summary("FC moyenne", manager.averageHeartRate.map { "\(Int($0.rounded()))" } ?? "—")
                    }
                    .font(.footnote)
                }
                if let w = manager.warning { Text(w).font(.caption2).foregroundStyle(.red).multilineTextAlignment(.center) }
                Button("OK") { manager.reset() }
            }
        }
    }
}
