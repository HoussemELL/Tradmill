import Foundation

/// Type de phase, utilisé pour l'affichage et la couleur.
public enum PhaseKind: String, Codable, CaseIterable, Sendable {
    case warmup, work, recovery, steady, cooldown

    public var label: String {
        switch self {
        case .warmup: return "Échauffement"
        case .work: return "Effort"
        case .recovery: return "Récupération"
        case .steady: return "Allure stable"
        case .cooldown: return "Retour au calme"
        }
    }
}

/// Une phase : durée, vitesse cible, inclinaison cible, zone cardiaque indicative.
public struct ProgramPhase: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: PhaseKind
    public var durationSeconds: Int
    public var speedKmh: Double
    public var inclinePercent: Double
    /// Zone 1…5 indicative : affichage et alertes, jamais de pilotage (sauf `autoSpeed`).
    public var targetZone: Int?
    /// Vitesse de fin d'une phase progressive : la consigne passe linéairement de
    /// `speedKmh` à `endSpeedKmh` par incréments du tapis (nil = vitesse constante).
    public var endSpeedKmh: Double?
    /// Phase dont la vitesse est réglée automatiquement par la FC (programme « Zone 2 auto »).
    /// `speedKmh` vaut alors la vitesse de départ. Seules ces phases pilotent le tapis par la FC.
    public var autoSpeed: AutoSpeedSettings?
    /// Phase terminée par l'utilisateur (« accélération terminée ») dans une séance sans tapis ;
    /// `durationSeconds` est alors la durée maximale, au-delà de laquelle la phase suivante démarre.
    public var openEnded: Bool?

    public init(id: UUID = UUID(), name: String, kind: PhaseKind = .steady, durationSeconds: Int,
                speedKmh: Double, inclinePercent: Double = 0, targetZone: Int? = nil,
                endSpeedKmh: Double? = nil, autoSpeed: AutoSpeedSettings? = nil, openEnded: Bool? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.durationSeconds = durationSeconds
        self.speedKmh = speedKmh
        self.inclinePercent = inclinePercent
        self.targetZone = targetZone
        self.endSpeedKmh = endSpeedKmh
        self.autoSpeed = autoSpeed
        self.openEnded = openEnded
    }

    public var isOpenEnded: Bool { openEnded ?? false }

    public var isRamp: Bool { endSpeedKmh.map { abs($0 - speedKmh) > 0.001 } ?? false }

    /// Période « Gardien » d'une simulation de match (marche lente, récupération analysée à part).
    public var isGoalkeeper: Bool { Self.isGoalkeeperName(name) }

    public static func isGoalkeeperName(_ name: String) -> Bool {
        name.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("gardien")
    }

    public var isAuto: Bool { autoSpeed != nil }

    /// Vitesse prévue après `elapsed` secondes dans la phase (rampe incluse), avant arrondi
    /// à l'incrément du tapis. Pour une phase automatique : la vitesse de départ.
    public func plannedSpeed(at elapsed: TimeInterval) -> Double {
        guard let end = endSpeedKmh, isRamp, durationSeconds > 0 else { return speedKmh }
        let f = min(max(elapsed / TimeInterval(durationSeconds), 0), 1)
        return speedKmh + (end - speedKmh) * f
    }

    /// Vitesses extrêmes que la phase peut demander.
    public var speedBounds: (min: Double, max: Double) {
        if let a = autoSpeed { return (min(a.minKmh, speedKmh), max(a.maxKmh, speedKmh)) }
        let e = endSpeedKmh ?? speedKmh
        return (min(speedKmh, e), max(speedKmh, e))
    }

    public func withNewID() -> ProgramPhase {
        var p = self
        p.id = UUID()
        return p
    }
}

/// Bloc répété N fois (ex. 6 × [1 min rapide, 2 min lent]).
public struct RepeatBlock: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var repeatCount: Int
    public var phases: [ProgramPhase]

    public init(id: UUID = UUID(), name: String, repeatCount: Int, phases: [ProgramPhase]) {
        self.id = id
        self.name = name
        self.repeatCount = repeatCount
        self.phases = phases
    }

    public var singleIterationSeconds: Int { phases.reduce(0) { $0 + $1.durationSeconds } }
}

public enum ProgramItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    case phase(ProgramPhase)
    case block(RepeatBlock)

    public var id: UUID {
        switch self {
        case let .phase(p): return p.id
        case let .block(b): return b.id
        }
    }

    public var durationSeconds: Int {
        switch self {
        case let .phase(p): return p.durationSeconds
        case let .block(b): return b.singleIterationSeconds * max(b.repeatCount, 0)
        }
    }

    private enum CodingKeys: String, CodingKey { case type, phase, block }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .type) {
        case "phase": self = .phase(try c.decode(ProgramPhase.self, forKey: .phase))
        case "block": self = .block(try c.decode(RepeatBlock.self, forKey: .block))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "type d'élément inconnu : \(other)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .phase(p):
            try c.encode("phase", forKey: .type)
            try c.encode(p, forKey: .phase)
        case let .block(b):
            try c.encode("block", forKey: .type)
            try c.encode(b, forKey: .block)
        }
    }

    public func withNewIDs() -> ProgramItem {
        switch self {
        case let .phase(p): return .phase(p.withNewID())
        case let .block(b):
            var nb = b
            nb.id = UUID()
            nb.phases = b.phases.map { $0.withNewID() }
            return .block(nb)
        }
    }
}

public struct WorkoutProgram: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var notes: String
    public var items: [ProgramItem]
    public var createdAt: Date
    public var updatedAt: Date
    /// Programme prédéfini d'origine (nil pour un programme créé ou dupliqué).
    public var templateID: String?
    /// Protocole verrouillé (ex. Cardio Baseline) : les phases ne se modifient qu'après
    /// déverrouillage explicite, pour garder des séances strictement comparables.
    public var locked: Bool?
    /// Version du protocole d'un programme prédéfini (incrémentée quand ses étapes changent).
    public var protocolVersion: Int?
    /// Niveau dans une famille de programmes (ex. Football Endurance 1, 2, 3).
    public var level: Int?
    /// Programme avancé : jamais proposé automatiquement, lancement après confirmation explicite.
    public var advanced: Bool?
    /// Niveaux (nombre de répétitions) et vitesse d'effort choisis avant le départ.
    public var variants: ProgramVariants?
    /// Séance guidée sans tapis (dehors) : chronomètre et FC seulement, aucune commande au tapis.
    /// Les vitesses des phases ne servent qu'à l'affichage du profil.
    public var treadmillFree: Bool?
    /// Une baisse de vitesse faite pendant un effort devient un plafond durable : les efforts
    /// suivants ne remontent pas d'eux-mêmes au-dessus, jusqu'à ce que l'utilisateur rétablisse
    /// l'intensité prévue (ou remonte lui-même la vitesse).
    public var durableReduction: Bool?
    /// Le retour au calme final peut être prolongé pendant la séance (le tapis continue après la
    /// fin du programme, jusqu'à l'arrêt demandé par l'utilisateur).
    public var extendableCooldown: Bool?

    public init(id: UUID = UUID(), name: String, notes: String = "", items: [ProgramItem],
                createdAt: Date = Date(), updatedAt: Date = Date(), templateID: String? = nil, locked: Bool? = nil,
                protocolVersion: Int? = nil, level: Int? = nil, advanced: Bool? = nil,
                variants: ProgramVariants? = nil, treadmillFree: Bool? = nil, durableReduction: Bool? = nil,
                extendableCooldown: Bool? = nil) {
        self.id = id
        self.name = name
        self.notes = notes
        self.items = items
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.templateID = templateID
        self.locked = locked
        self.protocolVersion = protocolVersion
        self.level = level
        self.advanced = advanced
        self.variants = variants
        self.treadmillFree = treadmillFree
        self.durableReduction = durableReduction
        self.extendableCooldown = extendableCooldown
    }

    public var canExtendCooldown: Bool { extendableCooldown ?? false }

    public var keepsReducedIntensity: Bool { durableReduction ?? false }

    public var isAdvanced: Bool { advanced ?? false }

    public var isTreadmillFree: Bool { treadmillFree ?? false }

    /// Nombre de phases d'effort du déroulé (répétitions prévues).
    public var plannedRepetitions: Int { schedule.filter { $0.phase.kind == .work }.count }

    public var isLocked: Bool { locked ?? false }

    /// Programme contenant une phase pilotée par la FC.
    public var hasAutoSpeed: Bool { schedule.contains { $0.phase.isAuto } }

    /// Empreinte du déroulé (durées, vitesses, rampes, inclinaisons, pilotage), indépendante
    /// des noms et identifiants : deux séances de même empreinte ont suivi le même protocole.
    public var protocolSignature: String {
        var text = ""
        for sp in schedule {
            let p = sp.phase
            text += String(format: "%d/%.2f/%.1f", p.durationSeconds, p.speedKmh, p.inclinePercent)
            if let e = p.endSpeedKmh, p.isRamp { text += String(format: ">%.2f", e) }
            if let a = p.autoSpeed { text += "/auto:" + a.signature }
            if p.isOpenEnded { text += "/open" }
            text += ";"
        }
        // FNV-1a 64 bits : stable d'une plateforme et d'une version à l'autre.
        var h: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            h ^= UInt64(byte)
            h = h &* 0x100000001b3
        }
        return String(h, radix: 16)
    }

    public var totalDurationSeconds: Int { items.reduce(0) { $0 + $1.durationSeconds } }

    /// Version à plat (toutes les inclinaisons à 0 %), mêmes identifiants ; nil si déjà à plat.
    /// Sert au passage à un tapis sans inclinaison pilotable (Domyos RUN100).
    public func flattenedIncline(now: Date = Date()) -> WorkoutProgram? {
        guard schedule.contains(where: { abs($0.phase.inclinePercent) > 0.001 }) else { return nil }
        func flat(_ p: ProgramPhase) -> ProgramPhase { var q = p; q.inclinePercent = 0; return q }
        var out = self
        out.items = items.map {
            switch $0 {
            case let .phase(p): return .phase(flat(p))
            case var .block(b): b.phases = b.phases.map(flat); return .block(b)
            }
        }
        out.updatedAt = now
        return out
    }

    /// Copie avec de nouveaux identifiants (duplication, import).
    public func duplicated(name: String? = nil, now: Date = Date()) -> WorkoutProgram {
        WorkoutProgram(name: name ?? "\(self.name) (copie)", notes: notes,
                       items: items.map { $0.withNewIDs() }, createdAt: now, updatedAt: now, advanced: advanced,
                       variants: variants, treadmillFree: treadmillFree, durableReduction: durableReduction,
                       extendableCooldown: extendableCooldown)
    }

    /// Phases à plat, blocs déroulés, avec heure de début relative.
    public var schedule: [ScheduledPhase] {
        var out: [ScheduledPhase] = []
        var t = 0
        for item in items {
            switch item {
            case let .phase(p):
                out.append(ScheduledPhase(index: out.count, phase: p, start: t, repetition: nil))
                t += p.durationSeconds
            case let .block(b):
                guard b.repeatCount > 0 else { continue }
                for i in 1...b.repeatCount {
                    for p in b.phases {
                        out.append(ScheduledPhase(index: out.count, phase: p, start: t,
                                                  repetition: .init(blockName: b.name, iteration: i, count: b.repeatCount)))
                        t += p.durationSeconds
                    }
                }
            }
        }
        return out
    }

    public var maxSpeedKmh: Double { schedule.map(\.phase.speedBounds.max).max() ?? 0 }

    /// Exercice de course plutôt que de marche (≥ 8 km/h prévus). Une phase pilotée par la FC
    /// compte pour sa vitesse de départ, pas pour son plafond automatique.
    public var suggestsRunning: Bool {
        (schedule.map { $0.phase.isAuto ? $0.phase.speedKmh : $0.phase.speedBounds.max }.max() ?? 0) >= 8
    }
}

public struct ScheduledPhase: Equatable, Sendable, Identifiable {
    public struct Repetition: Equatable, Sendable {
        public var blockName: String
        public var iteration: Int
        public var count: Int
    }

    public var index: Int
    public var phase: ProgramPhase
    /// Début relatif en secondes depuis le début du programme.
    public var start: Int
    public var repetition: Repetition?

    public var id: Int { index }
    public var end: Int { start + phase.durationSeconds }

    public var displayName: String {
        // Bloc joué une seule fois (blocs nommés d'un programme) : pas de « · 1/1 ».
        if let r = repetition, r.count > 1 { return "\(phase.name) · \(r.iteration)/\(r.count)" }
        return phase.name
    }
}

// MARK: - Niveaux et vitesse d'effort

/// Variantes d'un programme choisies avant le départ : niveau (nombre de répétitions du bloc)
/// et vitesse des phases d'effort de ce bloc.
public struct ProgramVariants: Codable, Equatable, Hashable, Sendable {
    public struct Level: Codable, Equatable, Hashable, Sendable {
        public var level: Int
        public var repeatCount: Int
        /// Niveau avancé : lancement après confirmation explicite.
        public var advanced: Bool?
        /// Durées propres au niveau (nil = celles du programme) : efforts et récupérations du bloc,
        /// retour au calme. Fixes : jamais prolongées si le tapis tarde.
        public var workSeconds: Int?
        public var recoverySeconds: Int?
        public var cooldownSeconds: Int?

        public init(level: Int, repeatCount: Int, advanced: Bool? = nil,
                    workSeconds: Int? = nil, recoverySeconds: Int? = nil, cooldownSeconds: Int? = nil) {
            self.level = level
            self.repeatCount = repeatCount
            self.advanced = advanced
            self.workSeconds = workSeconds
            self.recoverySeconds = recoverySeconds
            self.cooldownSeconds = cooldownSeconds
        }
    }

    /// Plage de la vitesse d'effort réglable (km/h).
    public struct SpeedRange: Codable, Equatable, Hashable, Sendable {
        public var defaultKmh: Double
        public var minKmh: Double
        public var maxKmh: Double
        public var stepKmh: Double

        public init(defaultKmh: Double, minKmh: Double, maxKmh: Double, stepKmh: Double = 0.5) {
            self.defaultKmh = defaultKmh
            self.minKmh = minKmh
            self.maxKmh = maxKmh
            self.stepKmh = stepKmh
        }
    }

    public var levels: [Level]
    public var defaultLevel: Int
    /// Bloc dont le nombre de répétitions suit le niveau (le premier bloc si nil).
    public var blockName: String?
    /// Vitesse des phases « effort » du bloc, réglable avant le départ (nil = fixe).
    public var workSpeed: SpeedRange?

    public init(levels: [Level], defaultLevel: Int, blockName: String? = nil, workSpeed: SpeedRange? = nil) {
        self.levels = levels
        self.defaultLevel = defaultLevel
        self.blockName = blockName
        self.workSpeed = workSpeed
    }

    public func level(_ n: Int?) -> Level? {
        levels.first { $0.level == (n ?? defaultLevel) } ?? levels.first { $0.level == defaultLevel } ?? levels.first
    }

    /// Vitesse d'effort retenue : demandée (sinon proposée), dans la plage du programme et sous
    /// le maximum du tapis, arrondie au pas.
    public func effortSpeed(_ requested: Double?, treadmillMaxKmh: Double?) -> Double? {
        guard let r = workSpeed else { return nil }
        let upper = Swift.min(r.maxKmh, treadmillMaxKmh ?? r.maxKmh)
        let v = Swift.min(Swift.max(requested ?? r.defaultKmh, r.minKmh), Swift.max(upper, r.minKmh))
        guard r.stepKmh > 0 else { return v }
        let snapped = (v / r.stepKmh).rounded(.down) * r.stepKmh
        return (Swift.max(snapped, r.minKmh) * 100).rounded() / 100
    }
}

public extension WorkoutProgram {
    /// Programme prêt à lancer pour un niveau et une vitesse d'effort (mêmes identifiants) :
    /// nombre de répétitions du bloc, vitesse des efforts, `level` et `advanced` du niveau.
    /// Sans variantes : le programme tel quel.
    func configured(level: Int? = nil, effortSpeedKmh: Double? = nil, treadmillMaxKmh: Double? = nil) -> WorkoutProgram {
        guard let v = variants, let lvl = v.level(level) else { return self }
        let speed = v.effortSpeed(effortSpeedKmh, treadmillMaxKmh: treadmillMaxKmh)
        var out = self
        var done = false
        out.items = items.map { item in
            guard case var .block(b) = item, !done, v.blockName == nil || b.name == v.blockName else { return item }
            done = true
            b.repeatCount = lvl.repeatCount
            if lvl.workSeconds != nil || lvl.recoverySeconds != nil {
                b.phases = b.phases.map { p in
                    var q = p
                    if p.kind == .work, let w = lvl.workSeconds { q.durationSeconds = w }
                    if p.kind == .recovery, let r = lvl.recoverySeconds { q.durationSeconds = r }
                    return q
                }
            }
            if let s = speed {
                b.phases = b.phases.map { p in
                    guard p.kind == .work else { return p }
                    var q = p
                    q.speedKmh = s
                    return q
                }
            }
            return .block(b)
        }
        if let c = lvl.cooldownSeconds {
            out.items = out.items.map { item in
                guard case var .phase(p) = item, p.kind == .cooldown else { return item }
                p.durationSeconds = c
                return .phase(p)
            }
            // Retour au calme raccourci : prolongeable pendant la séance.
            out.extendableCooldown = true
        }
        out.level = lvl.level
        out.advanced = (lvl.advanced ?? false) ? true : advanced
        return out
    }

    /// Programme avec des périodes « Gardien » (simulations de match).
    var hasGoalkeeperPeriods: Bool { schedule.contains { $0.phase.isGoalkeeper } }

    /// « Niveau 2 · 5 répétitions »
    var levelLabel: String? {
        guard let v = variants, let lvl = v.level(level) else { return nil }
        return "Niveau \(lvl.level) · \(lvl.repeatCount) répétitions"
    }
}
