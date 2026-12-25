import Foundation

/// Temps d'une phase exécutée : durée programmée, transition jusqu'à la vitesse cible et temps passé
/// à cette vitesse.
///
/// La vitesse utilisée est celle **annoncée par le tapis** (télémétrie FTMS), pas une mesure
/// indépendante de la vitesse mécanique de la bande. Le chrono d'une phase démarre à sa frontière,
/// avant que la vitesse cible soit atteinte : programmé = transition + temps à la cible (+ écarts).
public struct PhaseTiming: Equatable, Sendable {
    /// Rang dans `phaseSpans` et dans le déroulé du programme.
    public let spanIndex: Int
    public let scheduleIndex: Int
    public let name: String
    public let kind: PhaseKind
    public let targetKmh: Double
    /// Durée prévue par le programme (nil si le programme n'est pas connu).
    public let plannedSeconds: Int?
    /// Durée réelle de la phase (de sa frontière à la suivante).
    public let elapsedSeconds: Double
    /// Délai entre le début de la phase et la première vitesse annoncée à la cible (nil : jamais atteinte).
    public let transitionSeconds: Double?
    /// Temps cumulé pendant lequel le tapis annonce la vitesse cible.
    public let atTargetSeconds: Double
}

/// Un effort et la récupération qui le suit immédiatement.
public struct EffortTiming: Equatable, Sendable {
    public let number: Int
    public let effort: PhaseTiming
    public let recovery: PhaseTiming?
}

public enum TransitionAnalysis {
    /// Écart toléré entre vitesse annoncée et vitesse cible (km/h).
    public static let toleranceKmh = 0.15

    public static func phases(_ r: SessionRecord) -> [PhaseTiming] {
        guard let spans = r.phaseSpans, !spans.isEmpty else { return [] }
        let schedule = r.program?.schedule ?? []
        let samples = r.samples.filter { !$0.paused && $0.speed != nil }
        let lastT = r.samples.last?.t ?? 0
        var out: [PhaseTiming] = []
        for (i, sp) in spans.enumerated() {
            let a = sp.start
            let b = sp.end ?? (i + 1 < spans.count ? spans[i + 1].start : lastT)
            guard b > a else { continue }
            let target = sp.targetSpeedKmh
            func onTarget(_ s: SessionSample) -> Bool { abs((s.speed ?? -1) - target) <= toleranceKmh }
            let inside = samples.filter { $0.t >= a && $0.t <= b }
            var atTarget = 0.0
            for (s, n) in zip(inside, inside.dropFirst()) where onTarget(s) {
                atTarget += max(0, min(n.t, b) - max(s.t, a))
            }
            // Dernier échantillon de la phase : compté jusqu'à sa fin s'il est à la cible.
            if let last = inside.last, onTarget(last) { atTarget += max(0, b - last.t) }
            let reached = inside.first(where: onTarget).map { max(0, $0.t - a) }
            let planned = sp.index < schedule.count ? schedule[sp.index].phase.durationSeconds : nil
            out.append(PhaseTiming(spanIndex: i, scheduleIndex: sp.index, name: sp.name, kind: sp.kind,
                                   targetKmh: target, plannedSeconds: planned, elapsedSeconds: b - a,
                                   transitionSeconds: reached, atTargetSeconds: min(atTarget, b - a)))
        }
        return out
    }

    /// Efforts (phases « effort ») et récupération immédiatement suivante.
    public static func efforts(_ r: SessionRecord) -> [EffortTiming] {
        let ph = phases(r)
        var out: [EffortTiming] = []
        for (i, p) in ph.enumerated() where p.kind == .work {
            let next = i + 1 < ph.count && ph[i + 1].kind == .recovery ? ph[i + 1] : nil
            out.append(EffortTiming(number: out.count + 1, effort: p, recovery: next))
        }
        return out
    }
}
