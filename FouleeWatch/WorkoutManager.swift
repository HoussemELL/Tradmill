import Foundation
import HealthKit
import WatchConnectivity
import Observation
import WatchKit
import TreadCore

/// Cœur de l'app Watch :
/// - catalogue des programmes et état du tapis publiés par l'iPhone (WatchConnectivity) ;
/// - lancement d'un programme depuis la montre : l'iPhone démarre le tapis (FTMS), la montre
///   démarre son exercice (HKWorkoutSession + HKLiveWorkoutBuilder) et fournit la FC ;
/// - état de séance en direct reçu de l'iPhone, commandes Pause/Reprise/Arrêt liées à la séance.
///
/// L'iPhone reste la seule autorité sur le tapis : la montre ne fait que demander.
@Observable
final class WorkoutManager {
    static let shared = WorkoutManager()

    enum Phase: Equatable { case idle, starting, running, paused, ending, ended(saved: Bool), failed(String) }

    /// Étape d'un lancement demandé à l'iPhone.
    enum LaunchState: Equatable {
        case none
        case requesting(String)
        case refused(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var launch: LaunchState = .none
    private(set) var heartRate: Double?
    private(set) var heartRateDate: Date?
    private(set) var steps: Double?
    private(set) var activeEnergy: Double?
    /// Distance de l'exercice (m) : GPS dehors, accéléromètre en salle.
    private(set) var distance: Double?
    private(set) var averageHeartRate: Double?
    /// Exercice autonome (course, marche… sans tapis ni iPhone) : son nom, sinon nil.
    private(set) var standaloneActivity: String?
    var isStandalone: Bool { standaloneActivity != nil }
    @ObservationIgnored private var motionHistory: [(t: Date, distance: Double?, steps: Double?)] = []
    @ObservationIgnored private var route: RouteRecorder?
    private(set) var startDate: Date?
    private(set) var mirroring = false
    /// Données (FC, pas, énergie, état) envoyées aussi par WatchConnectivity : activé quand l'iPhone
    /// signale qu'il ne reçoit pas la FC alors que le miroir semble établi.
    private(set) var connectivityBackup = false
    @ObservationIgnored private var lastMirrorError: String?
    private(set) var linkedTitle: String?
    /// Programmes, tapis et séance publiés par l'iPhone (mémorisés pour l'affichage hors connexion).
    private(set) var context: WatchPhoneContext?
    private(set) var phoneReachable = false
    /// Dernier état de séance reçu de l'iPhone.
    private(set) var live: WatchLiveStatus?
    private(set) var liveReceivedAt: Date?
    /// Bornes des zones (reçues de l'iPhone, mémorisées pour une séance sans iPhone).
    private(set) var zoneBounds: [Int]
    /// Temps par zone mesuré par la montre (utilisé quand l'iPhone n'est pas relié).
    private(set) var localZoneSeconds: [Double] = Array(repeating: 0, count: 6)
    /// Arrêt demandé à l'iPhone (le tapis s'arrête, puis l'iPhone termine l'exercice).
    private(set) var stopRequestedAt: Date?
    /// Message important à afficher (iPhone injoignable pendant un arrêt…).
    var warning: String?
    /// Séance de l'iPhone suivie par cet exercice (mémorisée : reprise après fermeture de l'app).
    private(set) var linkedSessionID: UUID? {
        didSet { UserDefaults.standard.set(linkedSessionID?.uuidString, forKey: Self.linkedKey) }
    }
    private static let linkedKey = "foulee.watch.linkedSession"
    /// Nom de l'exercice autonome en cours (reprise après fermeture de l'app).
    private static let standaloneKey = "foulee.watch.standalone"
    /// Exercice simulé (tests dans le simulateur : pas de HealthKit, FC calculée).
    let simulated: Bool

    @ObservationIgnored let healthStore = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private let proxy = WorkoutProxy()
    @ObservationIgnored private let wcProxy = WatchConnectivityProxy()
    @ObservationIgnored private var discardOnEnd = false
    /// Métadonnées Foulée reçues avant que le builder existe : appliquées au démarrage.
    @ObservationIgnored private var pendingMetadata: [String: Any] = [:]
    @ObservationIgnored private var lastZoneSampleAt: Date?
    @ObservationIgnored private var pendingRequest: (request: WatchStartRequest, summary: WatchProgramSummary?)?
    @ObservationIgnored private var simTimer: Timer?
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var lastPollAt = Date.distantPast
    @ObservationIgnored private var simHeart = SimulatedHeartModel(restBPM: 38)
    /// Coupure volontaire de la FC simulée (test de perte de FC), en secondes depuis le départ.
    @ObservationIgnored var simulatedHeartGap: ClosedRange<Double>?
    @ObservationIgnored var onEvent: ((String) -> Void)?
    @ObservationIgnored private static let boundsKey = "foulee.zoneBounds"
    @ObservationIgnored private static let contextKey = "foulee.context"

    private init() {
        simulated = ProcessInfo.processInfo.arguments.contains("-FouleeSimulated")
        zoneBounds = UserDefaults.standard.array(forKey: Self.boundsKey) as? [Int] ?? HeartZoneSettings().bounds
        if let data = UserDefaults.standard.data(forKey: Self.contextKey), let c = try? WatchPhoneContext.decode(data) {
            context = c
        }
        proxy.owner = self
        wcProxy.owner = self
        if WCSession.isSupported() {
            WCSession.default.delegate = wcProxy
            WCSession.default.activate()
        }
        // Filet de sécurité : la montre réclame catalogue, résultat de démarrage et état de
        // séance (souvent pendant un lancement ou si l'état en direct n'arrive plus).
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
    }

    /// Un contexte de l'iPhone a été reçu depuis le lancement (le contexte mémorisé ou de
    /// démonstration ne compte pas).
    private(set) var hasFreshContext = false

    /// Dernier essai de (ré)établissement du miroir vers l'iPhone.
    @ObservationIgnored private var lastMirrorAttemptAt = Date.distantPast

    /// Miroir perdu (iPhone hors de portée, app iPhone relancée…) : on le rétablit au plus vite.
    fileprivate func mirroringLost(_ error: Error?) {
        mirroring = false
        onEvent?("mirror-lost:\(error?.localizedDescription ?? "-")")
        diag("miroir perdu (\(error?.localizedDescription ?? "sans erreur"))")
        lastMirrorAttemptAt = .distantPast
        ensureMirroring()
    }

    /// Exercice en cours sans miroir (échec au démarrage ou coupure) : nouvel essai toutes les
    /// 10 s. Le miroir est le canal fiable pendant l'exercice (FC, état, commandes) ;
    /// WatchConnectivity seul se perd dès que l'iPhone n'est plus « joignable ».
    private func ensureMirroring() {
        guard !simulated, !isStandalone, isActive, phase != .ending, !mirroring, let s = session,
              Date().timeIntervalSince(lastMirrorAttemptAt) >= 10 else { return }
        lastMirrorAttemptAt = Date()
        Task { @MainActor [weak self] in
            do {
                try await s.startMirroringToCompanionDevice()
                guard let self, self.session === s else { return }
                self.mirroring = true
                self.lastMirrorError = nil
                self.onEvent?("mirror-restored")
                self.diag("miroir rétabli")
                // L'iPhone rattache la séance : on lui renvoie l'état et le lien de séance.
                self.send(.workoutState(self.phase == .paused ? .paused : .running, startDate: self.startDate))
                self.requestContext()
            } catch {
                self?.onEvent?("mirror-retry-failed:\(error.localizedDescription)")
                self?.diagMirrorError("nouvel essai de miroir échoué", error)
            }
        }
    }

    private func poll() {
        ensureMirroring()
        checkConnectivityBackup()
        let now = Date()
        var urgent = context == nil || !hasFreshContext
        if case .requesting = launch { urgent = true }
        if isActive, !(liveReceivedAt.map { now.timeIntervalSince($0) < 2.5 } ?? false) { urgent = true }
        let interval: TimeInterval = urgent ? (isActive ? 1 : 2) : 15
        if now.timeIntervalSince(lastPollAt) >= interval { requestContext() }
    }

    var isActive: Bool {
        switch phase {
        case .starting, .running, .paused, .ending: return true
        default: return false
        }
    }

    var programs: [WatchProgramSummary] { context?.programs ?? [] }

    // MARK: - Contexte de l'iPhone

    fileprivate func connectivityActivated() {
        phoneReachable = WCSession.default.isReachable
        if let data = WCSession.default.receivedApplicationContext[WatchPhoneContext.key] as? Data {
            apply(contextData: data)
        }
        requestContext()
    }

    fileprivate func reachabilityChanged() {
        let was = phoneReachable
        phoneReachable = WCSession.default.isReachable
        if phoneReachable && !was { requestContext() }
    }

    /// Demande programmes, tapis, résultat de démarrage et état de séance ; l'iPhone répond
    /// directement (fonctionne même s'il ne peut pas envoyer de lui-même).
    func requestContext() {
        lastPollAt = Date()
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable,
              let data = try? WatchMessage.requestContext.encoded() else { return }
        WCSession.default.sendMessage([WatchMessage.wcKey: data], replyHandler: { [weak self] reply in
            let ctx = reply[WatchPhoneContext.key] as? Data
            let live = reply[WatchPhoneContext.liveKey] as? Data
            DispatchQueue.main.async {
                if let ctx { self?.apply(contextData: ctx) }
                if let live { self?.receive(live) }
            }
        }, errorHandler: nil)
    }

    fileprivate func apply(contextData data: Data) {
        guard let c = try? WatchPhoneContext.decode(data) else { return }
        hasFreshContext = true
        apply(context: c)
    }

    func apply(context c: WatchPhoneContext) {
        if let old = context, old.sentAt > c.sentAt { return }
        context = c
        if c.zoneBounds.count == 6, c.zoneBounds != zoneBounds {
            zoneBounds = c.zoneBounds
            UserDefaults.standard.set(c.zoneBounds, forKey: Self.boundsKey)
        }
        if let data = try? c.encoded() { UserDefaults.standard.set(data, forKey: Self.contextKey) }
        onEvent?("context:\(c.programs.count)")
        if let r = c.lastStartResult { handle(startResult: r) }
    }

    /// L'iPhone a envoyé son état de séance il y a moins de 5 s.
    func isPhoneLinked(now: Date = Date()) -> Bool {
        guard let at = liveReceivedAt, live != nil else { return false }
        return now.timeIntervalSince(at) < 5
    }

    /// Séance en cours sur l'iPhone que la montre ne suit pas encore.
    var phoneSessionToFollow: (id: UUID, name: String)? {
        guard !isActive, let c = context, let id = c.activeSessionID else { return nil }
        return (id, c.activeProgramName ?? "Séance")
    }

    // MARK: - Lancement depuis la montre

    /// Demande à l'iPhone de démarrer le programme (nil = séance libre) sur le tapis. L'exercice
    /// de la montre ne démarre qu'une fois le tapis lancé.
    func startProgram(_ summary: WatchProgramSummary?) {
        guard !isActive else { return }
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable else {
            launch = .refused("iPhone injoignable. Ouvrez Foulée sur l'iPhone, à proximité.")
            return
        }
        let r = WatchStartRequest(programID: summary?.id, issuedAt: Date())
        pendingRequest = (r, summary)
        launch = .requesting(summary?.name ?? "Séance libre")
        onEvent?("startRequest:\(summary?.name ?? "libre")")
        guard let data = try? WatchMessage.startRequest(r).encoded() else { return }
        WCSession.default.sendMessage([WatchMessage.wcKey: data], replyHandler: { _ in }, errorHandler: { [weak self] error in
            DispatchQueue.main.async {
                guard let self, self.pendingRequest?.request.requestID == r.requestID else { return }
                self.pendingRequest = nil
                self.launch = .refused("iPhone injoignable : \(error.localizedDescription)")
            }
        })
        DispatchQueue.main.asyncAfter(deadline: .now() + WatchStartPolicy.watchGiveUpAfter) { [weak self] in
            guard let self, self.pendingRequest?.request.requestID == r.requestID else { return }
            self.pendingRequest = nil
            self.launch = .refused("Pas de réponse de l'iPhone. Rien n'a été démarré.")
        }
    }

    func dismissLaunchMessage() { launch = .none }

    /// Tests (simulateur) : état de séance de démonstration, sans iPhone.
    func injectDemo(live s: WatchLiveStatus) {
        live = s
        liveReceivedAt = Date()
        zoneBounds = s.zoneBounds
    }

    private func handle(startResult res: WatchStartResult) {
        guard let p = pendingRequest, p.request.requestID == res.requestID else { return }
        pendingRequest = nil
        onEvent?("startResult:\(res.accepted)")
        guard res.accepted else {
            launch = .refused(res.message)
            return
        }
        launch = .none
        linkedSessionID = res.sessionID
        linkedTitle = p.summary?.name ?? "Séance libre"
        Task { @MainActor in
            if p.summary?.treadmillFree == true {
                // Séance sans tapis (sprints dehors) : fractionné en extérieur, avec tracé GPS.
                await self.start(activity: .highIntensityIntervalTraining, outdoor: true)
            } else {
                await self.start(activity: (p.summary?.suggestsRunning ?? false) ? .running : .walking)
            }
        }
    }

    /// Suit une séance lancée sur l'iPhone : démarre l'exercice de la montre (FC).
    /// Séances de l'iPhone dont l'exercice montre a déjà été terminé (jamais relancé automatiquement).
    private var finishedPhoneSessions: [String] {
        get { UserDefaults.standard.stringArray(forKey: "foulee.watch.finishedSessions") ?? [] }
        set { UserDefaults.standard.set(Array(newValue.suffix(10)), forKey: "foulee.watch.finishedSessions") }
    }

    /// App montre ouverte pendant une séance de l'iPhone sans exercice en cours (lancement par
    /// l'iPhone raté, montre verrouillée…) : l'enregistrement démarre tout seul, aligné sur le
    /// démarrage de la bande. Jamais pour une séance dont l'exercice a déjà été terminé.
    private func autoFollowPhoneSession(_ s: WatchLiveStatus) {
        guard !simulated, !isActive, let id = s.sessionID,
              s.state == .starting || s.state == .running || s.state == .paused,
              Date().timeIntervalSince(s.sentAt) < 20,
              !finishedPhoneSessions.contains(id.uuidString) else { return }
        switch phase {
        case .idle, .ended, .failed: break
        default: return
        }
        linkedSessionID = id
        linkedTitle = s.programName
        onEvent?("auto-follow")
        Task { @MainActor in await self.start(activity: s.targetSpeedKmh >= 8 ? .running : .walking) }
    }

    func followPhoneSession() {
        guard let s = phoneSessionToFollow else { return }
        linkedSessionID = s.id
        linkedTitle = s.name
        Task { @MainActor in await self.start(activity: .walking) }
    }

    // MARK: - Exercice (HealthKit)

    func requestAuthorization() async {
        // Sans ces clés, HealthKit lève une exception Objective-C (plantage).
        for key in ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription"] {
            guard let v = Bundle.main.object(forInfoDictionaryKey: key) as? String, !v.isEmpty else { return }
        }
        let share: Set<HKSampleType> = [HKObjectType.workoutType(), HKSeriesType.workoutRoute(),
                                        HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned),
                                        HKQuantityType(.distanceWalkingRunning), HKQuantityType(.stepCount)]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.restingHeartRate), HKQuantityType(.stepCount),
                                       HKQuantityType(.activeEnergyBurned), HKQuantityType(.distanceWalkingRunning),
                                       HKObjectType.workoutType(), HKSeriesType.workoutRoute()]
        // Une seule fois : la fenêtre ne réapparaît que si une donnée n'a jamais été proposée.
        let status = try? await healthStore.statusForAuthorizationRequest(toShare: share, read: read)
        guard status != .unnecessary else { return }
        try? await healthStore.requestAuthorization(toShare: share, read: read)
    }

    /// Démarre l'exercice (après un lancement accepté, depuis l'iPhone, ou exercice libre).
    @MainActor
    /// - Parameters:
    ///   - outdoor: exercice en extérieur (GPS, tracé dans Santé).
    ///   - standaloneTitle: exercice autonome, sans tapis ni iPhone (nom affiché).
    func start(activity: HKWorkoutActivityType, outdoor: Bool = false, standaloneTitle: String? = nil) async {
        guard !isActive else { return }
        // Un exercice tourne encore (app fermée puis relancée) : on le reprend au lieu d'en
        // démarrer un second, qui couperait la séance en deux dans Santé.
        if !simulated, await recoverActiveWorkout() { return }
        phase = .starting
        standaloneActivity = standaloneTitle
        UserDefaults.standard.set(standaloneTitle, forKey: Self.standaloneKey)
        if let title = standaloneTitle {
            // Rien à voir avec une séance de l'iPhone.
            live = nil
            liveReceivedAt = nil
            linkedSessionID = nil
            linkedTitle = title
        }
        heartRate = nil
        steps = nil
        activeEnergy = nil
        distance = nil
        averageHeartRate = nil
        motionHistory = []
        localZoneSeconds = Array(repeating: 0, count: 6)
        lastZoneSampleAt = nil
        stopRequestedAt = nil
        warning = nil
        if simulated {
            startSimulatedWorkout()
            return
        }
        await requestAuthorization()
        if !isStandalone { await refreshLiveBeforeStart() }
        let config = HKWorkoutConfiguration()
        config.activityType = activity
        config.locationType = outdoor ? .outdoor : .indoor
        do {
            let s = try HKWorkoutSession(healthStore: healthStore, configuration: config)
            let b = s.associatedWorkoutBuilder()
            let source = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: config)
            // Pas de la montre seulement : sans ce filtre, les pas de l'iPhone arrivés en bloc
            // faisaient recalculer le total (5 209 → 4 753 le 20/11).
            source.enableCollection(for: HKQuantityType(.stepCount),
                                    predicate: HKQuery.predicateForObjects(from: [HKDevice.local()]))
            b.dataSource = source
            s.delegate = proxy
            b.delegate = proxy
            session = s
            builder = b
            discardOnEnd = false
            // Bande déjà en route (montre lancée en retard) : début aligné sur la bande.
            let date = WatchWorkoutAlignment.startDate(now: Date(), live: live)
            if Date().timeIntervalSince(date) > 1 { onEvent?("start-aligned:\(Int(Date().timeIntervalSince(date)))") }
            startDate = date
            s.startActivity(with: date)
            try await b.beginCollection(at: date)
            // Début aligné sur la bande : les pauses déjà faites sont reportées dans l'exercice.
            let past = WatchWorkoutAlignment.pastPauses(start: date, now: Date(), live: live)
            if !past.isEmpty {
                let events = past.flatMap { p in
                    [HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: p.start, duration: 0), metadata: nil),
                     HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: p.end, duration: 0), metadata: nil)]
                }
                try? await b.addWorkoutEvents(events)
                onEvent?("past-pauses:\(past.count)")
            }
            if let title = standaloneTitle {
                // Nom de l'exercice, repris par l'iPhone dans son historique.
                try? await b.addMetadata(["FouleeActivity": title, HKMetadataKeyIndoorWorkout: !outdoor])
            }
            if outdoor {
                let r = RouteRecorder()
                r.start(healthStore: healthStore)
                route = r
            }
            if isStandalone {
                // Exercice autonome : rien n'est envoyé à l'iPhone.
                mirroring = false
                return
            }
            do {
                try await s.startMirroringToCompanionDevice()
                mirroring = true
                diag("exercice démarré, miroir établi")
            } catch {
                // Repli : WatchConnectivity si l'iPhone est joignable.
                mirroring = false
                diagMirrorError("exercice démarré, miroir impossible", error)
            }
            send(.workoutState(.running, startDate: date))
            if let id = linkedSessionID { addLinkMetadata(id) }
            if !pendingMetadata.isEmpty {
                try? await b.addMetadata(pendingMetadata)
                pendingMetadata = [:]
            }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Avant de démarrer : état de séance récent de l'iPhone (au plus ~2 s d'attente), pour
    /// savoir si la bande tourne déjà et depuis quand.
    @MainActor
    private func refreshLiveBeforeStart() async {
        if let at = liveReceivedAt, Date().timeIntervalSince(at) < 5 { return }
        guard WCSession.isSupported(), WCSession.default.isReachable else { return }
        let asked = Date()
        requestContext()
        for _ in 0..<10 {
            if let at = liveReceivedAt, at >= asked { return }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    /// Reprend l'exercice resté actif après une fermeture de l'app (plantage, mémoire, mise à jour) :
    /// même exercice, même séance Santé. Renvoie vrai si un exercice a été repris.
    @MainActor
    @discardableResult
    func recoverActiveWorkout() async -> Bool {
        guard !isActive, !simulated else { return false }
        let recovered: HKWorkoutSession? = await withCheckedContinuation { cont in
            healthStore.recoverActiveWorkoutSession { s, _ in cont.resume(returning: s) }
        }
        guard let s = recovered else { return false }
        let b = s.associatedWorkoutBuilder()
        b.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: s.workoutConfiguration)
        s.delegate = proxy
        b.delegate = proxy
        session = s
        builder = b
        discardOnEnd = false
        startDate = b.startDate ?? s.startDate ?? Date()
        phase = s.state == .paused ? .paused : .running
        if let title = UserDefaults.standard.string(forKey: Self.standaloneKey) {
            // Exercice autonome repris : même séance Santé ; le tracé GPS repart d'ici.
            standaloneActivity = title
            linkedTitle = title
            linkedSessionID = nil
            if s.workoutConfiguration.locationType == .outdoor {
                let r = RouteRecorder()
                r.start(healthStore: healthStore)
                route = r
            }
            onEvent?("recovered-standalone")
            return true
        }
        if linkedSessionID == nil, let id = UserDefaults.standard.string(forKey: Self.linkedKey).flatMap(UUID.init) {
            linkedSessionID = id
        }
        let age = startDate.map { Int(Date().timeIntervalSince($0)) } ?? -1
        do {
            try await s.startMirroringToCompanionDevice()
            mirroring = true
            diag("exercice en cours repris (commencé il y a \(age) s), miroir établi")
        } catch {
            mirroring = false
            diagMirrorError("exercice en cours repris (commencé il y a \(age) s), miroir impossible", error)
        }
        send(.workoutState(phase == .paused ? .paused : .running, startDate: startDate))
        onEvent?("recovered")
        requestContext()
        return true
    }

    func pause() {
        if simulated { if phase == .running { phase = .paused; send(.workoutState(.paused, startDate: startDate)) }; return }
        session?.pause()
    }

    func resume() {
        if simulated { if phase == .paused { phase = .running; send(.workoutState(.running, startDate: startDate)) }; return }
        session?.resume()
    }

    func end(discard: Bool = false) {
        discardOnEnd = discard
        if simulated {
            simTimer?.invalidate()
            simTimer = nil
            phase = .ended(saved: false)
            send(.workoutState(.ended, startDate: startDate))
            onEvent?("ended")
            return
        }
        phase = .ending
        session?.end()
    }

    func reset() {
        phase = .idle
        connectivityBackup = false
        lastMirrorError = nil
        standaloneActivity = nil
        UserDefaults.standard.removeObject(forKey: Self.standaloneKey)
        distance = nil
        averageHeartRate = nil
        motionHistory = []
        route = nil
        session = nil
        builder = nil
        startDate = nil
        linkedTitle = nil
        linkedSessionID = nil
        live = nil
        liveReceivedAt = nil
        stopRequestedAt = nil
        warning = nil
    }

    // MARK: - Commandes de séance (le tapis est piloté par l'iPhone)

    private var sessionIDForControl: UUID? { live?.sessionID ?? linkedSessionID ?? context?.activeSessionID }

    private func sendControl(_ c: WatchRemoteCommand) {
        send(.control(WatchControl(command: c, sessionID: sessionIDForControl, issuedAt: Date())))
        onEvent?("control:\(c.rawValue)")
    }

    /// Pause : met en pause le tapis via l'iPhone (qui met ensuite l'exercice en pause),
    /// ou seulement l'exercice si l'iPhone n'est pas relié.
    func requestPause() {
        if isPhoneLinked() { sendControl(.pause) } else { pause() }
    }

    /// Reprise : toujours une action explicite ; jamais rejouée en retard par l'iPhone.
    func requestResume() {
        if isPhoneLinked() { sendControl(.resume) }
        if phase == .paused { resume() }
    }

    /// Arrêt : arrête le tapis via l'iPhone, qui termine ensuite l'exercice avec les métadonnées
    /// Foulée. Sans réponse en 8 s, l'exercice est terminé ici. Sans iPhone : avertissement, car
    /// le tapis ne peut être arrêté que par l'iPhone, son bouton ou la clé de sécurité.
    func requestStop() {
        guard isPhoneLinked() else {
            if live != nil || linkedSessionID != nil {
                warning = "iPhone injoignable : arrêtez le tapis avec son bouton ou la clé de sécurité."
                sendControl(.stop)
            }
            end()
            return
        }
        stopRequestedAt = Date()
        sendControl(.stop)
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.stopRequestedAt != nil, self.isActive, self.phase != .ending else { return }
            self.end()
        }
    }

    func requestAutopilot() { sendControl(.resumeAutopilot) }

    /// Prolonge le retour au calme final (le tapis continue jusqu'à l'arrêt).
    func requestExtendCooldown() {
        guard isPhoneLinked(), live?.canExtendCooldown == true else { return }
        sendControl(.extendCooldown)
        WKInterfaceDevice.current().play(.click)
    }

    /// Lève le plafond des efforts posé par une baisse durable (simulation de match).
    func requestRestoreIntensity() {
        guard isPhoneLinked(), live?.intensityCapKmh != nil else { return }
        sendControl(.restoreIntensity)
        WKInterfaceDevice.current().play(.click)
    }

    /// « Accélération terminée » (séance sans tapis, chrono sur l'iPhone).
    func requestCompletePhase() {
        guard isPhoneLinked(), live?.openPhase == true else { return }
        sendControl(.completePhase)
        WKInterfaceDevice.current().play(.click)
    }

    @ObservationIgnored private var guidedPhaseIndex: Int?
    @ObservationIgnored private var guidedCountdown: Int?

    /// Séance sans tapis : vibration et son à chaque changement de phase, décompte avant chaque
    /// accélération (3, 2, 1). L'iPhone annonce aussi les phases à la voix.
    private func guidedCues(_ s: WatchLiveStatus) {
        guard !simulated, s.treadmillFree == true, s.state == .running, let idx = s.phaseIndex else {
            if s.treadmillFree != true || s.state == .finished { guidedPhaseIndex = nil; guidedCountdown = nil }
            return
        }
        if idx != guidedPhaseIndex {
            let first = guidedPhaseIndex == nil
            guidedPhaseIndex = idx
            guidedCountdown = nil
            if !first || s.openPhase == true {
                WKInterfaceDevice.current().play(s.openPhase == true ? .start : .stop)
            }
        }
        if s.nextOpenPhase == true, s.openPhase != true, let rem = s.phaseRemaining {
            let r = Int(rem.rounded(.up))
            if (1...3).contains(r), r != guidedCountdown {
                guidedCountdown = r
                WKInterfaceDevice.current().play(.click)
            }
        }
    }

    /// Vitesse demandée à l'iPhone et pas encore confirmée par son état en direct.
    private(set) var pendingSpeed: Double?
    @ObservationIgnored private var pendingSpeedAt: Date?

    /// Vitesse visée affichée : celle demandée (moins de 4 s, non confirmée), sinon la consigne.
    func displayedTargetSpeed(now: Date = Date()) -> Double? {
        if let p = pendingSpeed, let at = pendingSpeedAt, now.timeIntervalSince(at) < 4 { return p }
        return live?.targetSpeedKmh
    }

    /// +/− sur la montre : vitesse cible absolue envoyée à l'iPhone, qui pilote le tapis (séance
    /// lancée depuis l'iPhone ou depuis la montre). Comme sur l'iPhone, une vitesse choisie à la
    /// main suspend le pilotage FC jusqu'à sa réactivation.
    func requestSpeedChange(by delta: Double) {
        guard isPhoneLinked(), let l = live, l.state == .running || l.state == .paused else { return }
        let now = Date()
        let pending = (pendingSpeedAt.map { now.timeIntervalSince($0) < 4 } ?? false) ? pendingSpeed : nil
        let v = WatchControl.nextSpeed(pending: pending, phoneTarget: l.targetSpeedKmh, delta: delta)
        pendingSpeed = v
        pendingSpeedAt = now
        send(.control(WatchControl(command: .setSpeed, sessionID: sessionIDForControl, issuedAt: now, speedKmh: v)))
        onEvent?("control:setSpeed:\(v)")
    }

    /// Zone de la FC de la montre, avec les bornes reçues.
    var currentZone: Int? {
        guard let bpm = heartRate else { return nil }
        return WatchLiveStatus.zone(for: Int(bpm.rounded()), bounds: zoneBounds)
    }

    /// Temps par zone : celui de l'iPhone s'il est relié, sinon celui mesuré par la montre.
    var zoneSeconds: [Double] {
        if isPhoneLinked(), let l = live { return l.zoneSeconds }
        return localZoneSeconds
    }

    private func accumulateZone(bpm: Double, at date: Date) {
        defer { lastZoneSampleAt = date }
        guard phase == .running, let last = lastZoneSampleAt else { return }
        let dt = min(max(date.timeIntervalSince(last), 0), 5)
        if let z = WatchLiveStatus.zone(for: Int(bpm.rounded()), bounds: zoneBounds), z < localZoneSeconds.count {
            localZoneSeconds[z] += dt
        }
    }

    // MARK: - Exercice simulé (simulateur)

    /// Sans HealthKit : FC calculée à partir de la vitesse mesurée par l'iPhone, envoyée comme
    /// une vraie mesure de la montre (même chemin WatchConnectivity).
    private func startSimulatedWorkout() {
        let date = Date()
        startDate = date
        phase = .running
        simHeart = SimulatedHeartModel(restBPM: 38)
        send(.workoutState(.running, startDate: date))
        onEvent?("workoutStarted")
        simTimer?.invalidate()
        simTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.simulatedTick()
        }
    }

    private func simulatedTick() {
        guard phase == .running || phase == .paused, let start = startDate else { return }
        let now = Date()
        let speed = isPhoneLinked(now: now) ? (live?.speedKmh ?? 0) : 0
        let incline = live?.inclinePercent ?? 0
        let bpm = simHeart.advance(dt: 2, speedKmh: speed, inclinePercent: incline)
        let t = now.timeIntervalSince(start)
        if let gap = simulatedHeartGap, gap.contains(t) {
            heartRate = nil
            return
        }
        heartRate = Double(bpm)
        heartRateDate = now
        accumulateZone(bpm: Double(bpm), at: now)
        send(.heartRate(bpm: Double(bpm), sampleDate: now))
        onEvent?("hr")
    }

    // MARK: - Échanges avec l'iPhone

    func send(_ message: WatchMessage) {
        guard !isStandalone, let data = try? message.encoded() else { return }
        if mirroring, let s = session {
            s.sendToRemoteWorkoutSession(data: data) { [weak self] ok, _ in
                if !ok { DispatchQueue.main.async { self?.sendViaConnectivity(data, message: message) } }
            }
            if connectivityBackup, Self.isWorkoutData(message) { sendViaConnectivity(data, message: message) }
        } else {
            sendViaConnectivity(data, message: message)
        }
    }

    private static func isWorkoutData(_ m: WatchMessage) -> Bool {
        switch m {
        case .heartRate, .steps, .activeEnergy, .workoutState: return true
        default: return false
        }
    }

    /// L'iPhone (état en direct récent) ne reçoit pas la FC de la montre alors qu'elle en mesure :
    /// les données partent aussi par WatchConnectivity jusqu'à la fin de l'exercice.
    private func checkConnectivityBackup(now: Date = Date()) {
        guard !simulated, !isStandalone, phase == .running, !connectivityBackup, isPhoneLinked(now: now),
              let l = live else { return }
        let hasHR = heartRateDate.map { now.timeIntervalSince($0) < 10 } ?? false
        guard WatchLinkPolicy.needsConnectivityBackup(workoutElapsed: elapsed(at: now), watchHasHeartRate: hasHR,
                                                      phoneWatchHeartRateAge: l.watchHeartRateAge) else { return }
        connectivityBackup = true
        onEvent?("connectivity-backup")
        diag("l'iPhone ne reçoit pas la FC (miroir \(mirroring ? "établi" : "absent"), dernière FC reçue "
             + (l.watchHeartRateAge.map { "il y a \(Int($0)) s" } ?? "jamais") + ") : envoi doublé par WatchConnectivity")
    }

    /// Événement de liaison écrit dans le journal de l'iPhone (file d'attente si l'iPhone est injoignable).
    func diag(_ text: String) {
        onEvent?("diag:\(text)")
        guard !simulated, WCSession.isSupported(), WCSession.default.activationState == .activated,
              let data = try? WatchMessage.watchLog(text).encoded() else { return }
        if WCSession.default.isReachable {
            WCSession.default.sendMessage([WatchMessage.wcKey: data], replyHandler: nil) { _ in
                _ = WCSession.default.transferUserInfo([WatchMessage.wcKey: data])
            }
        } else {
            _ = WCSession.default.transferUserInfo([WatchMessage.wcKey: data])
        }
    }

    /// Même erreur de miroir répétée (nouvel essai toutes les 10 s) : journalisée une seule fois.
    private func diagMirrorError(_ context: String, _ error: Error) {
        let text = error.localizedDescription
        guard text != lastMirrorError else { return }
        lastMirrorError = text
        diag("\(context) : \(text)")
    }

    private func sendViaConnectivity(_ data: Data, message: WatchMessage) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        if WCSession.default.isReachable {
            WCSession.default.sendMessage([WatchMessage.wcKey: data], replyHandler: nil) { _ in
                // Un arrêt ou une pause non remis est mis en file (l'iPhone vérifie la séance et l'âge).
                if case let .control(c) = message, c.command == .stop || c.command == .pause {
                    _ = WCSession.default.transferUserInfo([WatchMessage.wcKey: data])
                }
            }
        } else if case let .control(c) = message, c.command == .stop || c.command == .pause {
            _ = WCSession.default.transferUserInfo([WatchMessage.wcKey: data])
        }
    }

    fileprivate func receive(_ data: Data) {
        guard let msg = try? WatchMessage.decode(data) else { return }
        switch msg {
        case let .linkSession(id, title):
            linkedSessionID = id
            linkedTitle = title
            addLinkMetadata(id)
        case let .workoutMetadata(standard, foulee):
            var meta: [String: Any] = [
                HKMetadataKeySyncIdentifier: standard.syncIdentifier,
                HKMetadataKeySyncVersion: NSNumber(value: standard.syncVersion),
                HKMetadataKeyExternalUUID: standard.syncIdentifier,
                HKMetadataKeyIndoorWorkout: NSNumber(value: standard.indoor),
            ]
            for (k, v) in foulee {
                switch v {
                case let .string(x): meta[k] = x
                case let .number(x): meta[k] = NSNumber(value: x)
                case let .integer(x): meta[k] = NSNumber(value: x)
                case let .bool(x): meta[k] = NSNumber(value: x)
                }
            }
            if let b = builder, isActive {
                b.addMetadata(meta) { _, _ in }
            } else {
                pendingMetadata.merge(meta) { _, new in new }
            }
        case let .liveStatus(s):
            if let l = live, let at = liveReceivedAt, l.sentAt > s.sentAt, Date().timeIntervalSince(at) < 5 { return }
            live = s
            liveReceivedAt = Date()
            if let p = pendingSpeed, abs(p - s.targetSpeedKmh) < 0.05 { pendingSpeed = nil; pendingSpeedAt = nil }
            if s.zoneBounds.count == 6, s.zoneBounds != zoneBounds {
                zoneBounds = s.zoneBounds
                UserDefaults.standard.set(s.zoneBounds, forKey: Self.boundsKey)
            }
            onEvent?("live:\(s.state.rawValue):\(s.phaseName ?? "-"):\(s.targetSpeedKmh)")
            guidedCues(s)
            followPhoneState(s)
            autoFollowPhoneSession(s)
        case let .context(c):
            hasFreshContext = true
            apply(context: c)
        case let .startResult(r):
            handle(startResult: r)
        case let .command(c):
            onEvent?("command:\(c.rawValue)")
            switch c {
            // Pause de la séance iPhone : l'exercice continue (FC mesurée pendant la pause, pas de
            // reprise perdue) ; les pauses sont reportées dans la séance Santé à la fin.
            case .pause: if !isPhoneLinked() { pause() }
            case .resume: resume()
            case .end: stopRequestedAt = nil; end()
            case .discard: end(discard: true)
            }
        default:
            break
        }
    }

    /// L'exercice de la montre suit l'état de la séance de l'iPhone (pause, reprise, fin), même
    /// si la commande directe de l'iPhone s'est perdue.
    private func followPhoneState(_ s: WatchLiveStatus) {
        guard isActive, phase != .ending, s.sessionID == nil || linkedSessionID == nil || s.sessionID == linkedSessionID else { return }
        switch s.state {
        // Une séance iPhone en cours relance l'exercice s'il est resté en pause (jamais l'inverse).
        case .running where phase == .paused: resume()
        case .finished:
            // L'iPhone envoie normalement « terminer » avec les métadonnées ; sinon on termine ici.
            let id = s.sessionID
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
                guard let self, self.isActive, self.phase != .ending, self.live?.state == .finished, self.live?.sessionID == id else { return }
                self.onEvent?("ended-after-phone")
                self.end()
            }
        default:
            break
        }
    }

    private func addLinkMetadata(_ id: UUID) {
        // Identifiant de la séance iPhone : même clé que la séance Foulée (anti-doublon).
        builder?.addMetadata([HKMetadataKeyExternalUUID: id.uuidString,
                              HKMetadataKeySyncIdentifier: id.uuidString,
                              HKMetadataKeySyncVersion: NSNumber(value: 1),
                              HKMetadataKeyIndoorWorkout: true]) { _, _ in }
    }

    // MARK: - Délégués

    fileprivate func stateChanged(_ state: HKWorkoutSessionState, date: Date) {
        switch state {
        case .running:
            phase = .running
            send(.workoutState(.running, startDate: startDate))
        case .paused:
            phase = .paused
            send(.workoutState(.paused, startDate: startDate))
        case .ended:
            finish(at: date)
        default:
            break
        }
    }

    private func finish(at date: Date) {
        if let id = linkedSessionID { finishedPhoneSessions.append(id.uuidString) }
        guard let b = builder else { return }
        let discard = discardOnEnd
        // Pauses de la séance iPhone (l'exercice, lui, n'a pas été mis en pause) : reportées pour
        // que la durée dans Santé soit la durée active, comme dans Foulée.
        let start = startDate ?? .distantPast
        let pauses = (live?.pauses ?? []).compactMap { p -> DateInterval? in
            guard p.count == 2, p[0] >= start, p[1] > p[0], p[1] <= date else { return nil }
            return DateInterval(start: p[0], end: p[1])
        }
        let events = pauses.flatMap {
            [HKWorkoutEvent(type: .pause, dateInterval: DateInterval(start: $0.start, duration: 0), metadata: nil),
             HKWorkoutEvent(type: .resume, dateInterval: DateInterval(start: $0.end, duration: 0), metadata: nil)]
        }
        guard !events.isEmpty else { return endAndSave(b, at: date, discard: discard) }
        b.addWorkoutEvents(events) { [weak self] _, _ in
            DispatchQueue.main.async { self?.endAndSave(b, at: date, discard: discard) }
        }
    }

    private func endAndSave(_ b: HKLiveWorkoutBuilder, at date: Date, discard: Bool) {
        b.endCollection(withEnd: date) { [weak self] _, _ in
            if discard {
                b.discardWorkout()
                DispatchQueue.main.async {
                    self?.route?.finish(with: nil)
                    self?.phase = .ended(saved: false)
                    self?.send(.workoutState(.ended, startDate: self?.startDate))
                }
            } else {
                b.finishWorkout { workout, _ in
                    DispatchQueue.main.async {
                        self?.route?.finish(with: workout)
                        self?.phase = .ended(saved: workout != nil)
                        self?.send(.workoutState(.ended, startDate: self?.startDate))
                    }
                }
            }
        }
    }

    fileprivate func failed(_ error: Error) {
        phase = .failed(error.localizedDescription)
        send(.workoutState(.failed, startDate: startDate))
    }

    // MARK: - Mesures de l'exercice autonome

    /// Temps actif (pauses exclues).
    func elapsed(at date: Date) -> TimeInterval {
        if let b = builder { return b.elapsedTime(at: date) }
        return startDate.map { date.timeIntervalSince($0) } ?? 0
    }

    private func recordMotion() {
        let now = Date()
        motionHistory.append((now, distance, steps))
        motionHistory.removeAll { now.timeIntervalSince($0.t) > 90 }
    }

    /// Allure actuelle (s/km) sur la dernière minute environ ; nil à l'arrêt ou sans données.
    var currentPace: Double? {
        let pts = motionHistory.filter { $0.distance != nil }
        guard let a = pts.first, let b = pts.last, let da = a.distance, let db = b.distance else { return nil }
        let dt = b.t.timeIntervalSince(a.t), dd = db - da
        guard dt >= 20, dd > 5 else { return nil }
        return dt / (dd / 1000)
    }

    /// Cadence actuelle (pas/min) sur la dernière minute environ.
    var cadence: Double? {
        let pts = motionHistory.filter { $0.steps != nil }
        guard let a = pts.first, let b = pts.last, let sa = a.steps, let sb = b.steps else { return nil }
        let dt = b.t.timeIntervalSince(a.t)
        guard dt >= 20, sb > sa else { return nil }
        return (sb - sa) / dt * 60
    }

    /// Allure moyenne (s/km).
    func averagePace(at date: Date) -> Double? {
        guard let d = distance, d > 50 else { return nil }
        return elapsed(at: date) / (d / 1000)
    }

    var gpsActive: Bool { route?.isAuthorized ?? false }
    var gpsPoints: Int { route?.pointCount ?? 0 }

    fileprivate func collected(_ types: Set<HKSampleType>) {
        guard let b = builder else { return }
        for type in types {
            guard let qt = type as? HKQuantityType, let stats = b.statistics(for: qt) else { continue }
            let date = stats.mostRecentQuantityDateInterval()?.end ?? Date()
            switch qt {
            case HKQuantityType(.distanceWalkingRunning):
                if let q = stats.sumQuantity() {
                    distance = q.doubleValue(for: .meter())
                    recordMotion()
                }
            case HKQuantityType(.heartRate):
                if let avg = stats.averageQuantity() {
                    averageHeartRate = avg.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
                }
                if let q = stats.mostRecentQuantity() {
                    let bpm = q.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
                    heartRate = bpm
                    heartRateDate = date
                    accumulateZone(bpm: bpm, at: date)
                    send(.heartRate(bpm: bpm, sampleDate: date))
                }
            case HKQuantityType(.stepCount):
                if let q = stats.sumQuantity() {
                    let v = q.doubleValue(for: .count())
                    steps = v
                    recordMotion()
                    send(.steps(total: v, sampleDate: date))
                }
            case HKQuantityType(.activeEnergyBurned):
                if let q = stats.sumQuantity() {
                    let v = q.doubleValue(for: .kilocalorie())
                    activeEnergy = v
                    send(.activeEnergy(kcal: v, sampleDate: date))
                }
            default:
                break
            }
        }
    }
}

private final class WorkoutProxy: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    weak var owner: WorkoutManager?

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async { self.owner?.stateChanged(toState, date: date) }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async { self.owner?.failed(error) }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) {
        DispatchQueue.main.async { self.owner?.mirroringLost(error) }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        DispatchQueue.main.async { data.forEach { self.owner?.receive($0) } }
    }

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        DispatchQueue.main.async { self.owner?.collected(collectedTypes) }
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}

private final class WatchConnectivityProxy: NSObject, WCSessionDelegate {
    weak var owner: WorkoutManager?

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { self.owner?.connectivityActivated() }
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.owner?.reachabilityChanged() }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let data = applicationContext[WatchPhoneContext.key] as? Data else { return }
        DispatchQueue.main.async { self.owner?.apply(contextData: data) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let data = message[WatchMessage.wcKey] as? Data else { return }
        DispatchQueue.main.async { self.owner?.receive(data) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler([:])
        guard let data = message[WatchMessage.wcKey] as? Data else { return }
        DispatchQueue.main.async { self.owner?.receive(data) }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let data = userInfo[WatchMessage.wcKey] as? Data else { return }
        DispatchQueue.main.async { self.owner?.receive(data) }
    }
}
