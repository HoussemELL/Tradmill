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

    /// Distance prévue (m) en simulant les paliers de vitesse au pas de 0,05 s.
    public static func estimatedMeters(_ p: WorkoutProgram, model m: ProgramDistanceModel = .run100Smooth) -> Double {
        let dt = 0.05
        var v = m.startKmh, t = 0.0, next = m.firstStepDelay, d = 0.0
        for sp in p.schedule {
            let ph = sp.phase
            let start = t, end = t + Double(ph.durationSeconds)
            while t < end - 1e-9 {
                let target = ph.plannedSpeed(at: t - start)
                if abs(target - v) > 1e-6, t >= next {
                    let delta = target - v
                    v = abs(delta) <= m.stepKmh ? target : v + (delta > 0 ? m.stepKmh : -m.stepKmh)
                    next = t + m.stepSeconds
                }
                d += v / 3.6 * dt
                t += dt
            }
        }
        return d
    }
}
