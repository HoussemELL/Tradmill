import Foundation

/// Distance prévue d'un programme, transitions de vitesse comprises.
///
/// Modèle mesuré sur le Domyos RUN100 avec « Transitions progressives » (palier de 1 km/h) :
/// la vitesse change d'un palier toutes les ~1,65 s (5 → 14 km/h en 13,6 s, 9 → 14 en 7,4 s,
/// 14 → 5 en 13,6 s, séance du 22/12), la première consigne part ~0,3 s après la frontière de
/// phase, et le chrono de la phase tourne pendant la rampe. Validé sur Football – Energy Recovery
/// niveau 1 : 3 741 m prévus, 3 730 m mesurés par le tapis.
public struct ProgramDistanceModel: Equatable, Sendable {
    public var stepKmh: Double
    public var stepSeconds: Double
    public var firstStepDelay: Double
    public var startKmh: Double

    public init(stepKmh: Double = 1.0, stepSeconds: Double = 1.65, firstStepDelay: Double = 0.3, startKmh: Double = 1.0) {
        self.stepKmh = stepKmh
        self.stepSeconds = stepSeconds
        self.firstStepDelay = firstStepDelay
        self.startKmh = startKmh
    }

    /// RUN100, transitions progressives par paliers de 1 km/h (réglage par défaut).
    public static let run100Smooth = ProgramDistanceModel()
}

public enum ProgramDistance {
    /// Somme durée × vitesse, sans transitions (m). Phases pilotées par la FC : vitesse de départ.
    public static func naiveMeters(_ p: WorkoutProgram) -> Double {
        p.schedule.reduce(0) { acc, sp in
            let ph = sp.phase
            let v = ph.isRamp ? (ph.speedKmh + (ph.endSpeedKmh ?? ph.speedKmh)) / 2 : ph.speedKmh
            return acc + Double(ph.durationSeconds) * v / 3.6
        }
    }

    /// Prévision d'une phase : temps à la vitesse cible et temps de transition (chrono de la phase
    /// démarré avant que la cible soit atteinte).
    public struct PhaseEstimate: Equatable, Sendable {
        public let index: Int
        public let targetKmh: Double
        public let plannedSeconds: Int
        public let atTargetSeconds: Double
        public var transitionSeconds: Double { Double(plannedSeconds) - atTargetSeconds }
    }

    public struct Estimate: Equatable, Sendable {
        public let meters: Double
        public let phases: [PhaseEstimate]

        /// Temps prévu à chaque vitesse cible (s), transitions déduites.
        public var secondsAtTarget: [Double: Double] {
            phases.reduce(into: [:]) { $0[$1.targetKmh, default: 0] += $1.atTargetSeconds }
        }
        /// Temps programmé à chaque vitesse cible (s).
        public var plannedSeconds: [Double: Int] {
            phases.reduce(into: [:]) { $0[$1.targetKmh, default: 0] += $1.plannedSeconds }
        }
    }

    /// Distance prévue (m) en simulant les paliers de vitesse au pas de 0,05 s.
    public static func estimatedMeters(_ p: WorkoutProgram, model m: ProgramDistanceModel = .run100Smooth) -> Double {
        estimate(p, model: m).meters
    }

    /// Distance prévue et temps à la vitesse cible de chaque phase (paliers simulés au pas de 0,05 s).
    public static func estimate(_ p: WorkoutProgram, model m: ProgramDistanceModel = .run100Smooth) -> Estimate {
        let dt = 0.05
        var v = m.startKmh, t = 0.0, next = m.firstStepDelay, d = 0.0
        var phases: [PhaseEstimate] = []
        for sp in p.schedule {
            let ph = sp.phase
            let start = t, end = t + Double(ph.durationSeconds)
            var atTarget = 0.0
            while t < end - 1e-9 {
                let target = ph.plannedSpeed(at: t - start)
                if abs(target - v) > 1e-6, t >= next {
                    let delta = target - v
                    v = abs(delta) <= m.stepKmh ? target : v + (delta > 0 ? m.stepKmh : -m.stepKmh)
                    next = t + m.stepSeconds
                }
                if abs(target - v) < 1e-6 { atTarget += dt }
                d += v / 3.6 * dt
                t += dt
            }
            phases.append(PhaseEstimate(index: sp.index, targetKmh: ph.speedKmh, plannedSeconds: ph.durationSeconds,
                                        atTargetSeconds: min(atTarget, Double(ph.durationSeconds))))
        }
        return Estimate(meters: d, phases: phases)
    }
}
