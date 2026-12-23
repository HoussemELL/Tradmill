import Foundation

/// Récupération cardiaque pendant une période « Gardien » (marche lente entre deux phases de jeu).
public struct GoalkeeperPeriodStat: Equatable, Sendable, Identifiable {
    public var id: Int { number }
    /// 1, 2, 3 dans l'ordre de la séance.
    public let number: Int
    public let name: String
    public let plannedSeconds: Int
    public let start: Double
    public let end: Double
    /// FC maximale des 60 s précédant la période (action rapide).
    public let peakBefore: Int?
    /// FC au début de la période (fin de l'effort ou de la récupération qui la précède).
    public let hrAtStart: Int?
    public let drop30: Int?
    public let drop60: Int?
    public let drop120: Int?
    public let hrAtEnd: Int?
    public let minHR: Int?
    public let avgHR: Int?
    /// Délai (s) avant que la FC passe sous la borne basse de la zone 2 (nil : jamais, ou zones inconnues).
    public let secondsToZone1: Double?
    public let zone1Bound: Int?

    public var duration: Double { end - start }
    /// Baisse totale entre le début et la fin de la période.
    public var totalDrop: Int? { hrAtStart.flatMap { s in hrAtEnd.map { s - $0 } } }
    public var completed: Bool { duration >= Double(plannedSeconds) * 0.9 }
}

public struct GoalkeeperSummary: Equatable, Sendable {
    public let periods: [GoalkeeperPeriodStat]
    /// Lecture de la séance : la récupération ralentit-elle au fil du match ?
    public let evolution: String?
}

public struct GoalkeeperHistoryEntry: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let date: Date
    /// Baisse à 60 s par période (même ordre que la séquence).
    public let drop60: [Int?]
    public let hrAtEnd: [Int?]
    public let isCurrent: Bool

    public var meanDrop60: Double? { RepetitionSummary.mean(drop60.compactMap { $0 }) }
    public var meanHRAtEnd: Double? { RepetitionSummary.mean(hrAtEnd.compactMap { $0 }) }
}

/// Bilan des périodes « Gardien » (simulations de match) : FC au début, baisse à 30, 60
/// et 120 s, FC en fin de période, retour sous la zone 2, et comparaison avec les séances du même
/// déroulé (même empreinte de protocole, donc même séquence).
public enum GoalkeeperAnalysis {
    public static func summary(_ r: SessionRecord) -> GoalkeeperSummary? {
        guard let spans = r.phaseSpans?.filter({ ProgramPhase.isGoalkeeperName($0.name) }), !spans.isEmpty else { return nil }
        let planned = r.program.map { p in p.schedule.filter { $0.phase.isGoalkeeper } }
        let zone1Bound = r.zoneSettings?.zones.first { $0.zone == 2 }?.lower
        var periods: [GoalkeeperPeriodStat] = []
        for (i, s) in spans.enumerated() {
            let a = s.start, b = s.end ?? r.samples.last?.t ?? s.start
            let readings = (r.heartRateReadings ?? []).filter { $0.t >= a && $0.t <= b }.sorted { $0.t < $1.t }
            let h0 = SessionAnalysis.heartRate(at: a, in: r)
            func drop(_ d: Double) -> Int? {
                // Mesure prise pendant la période (pas à sa toute fin, où l'effort suivant commence).
                guard b - a >= d + 5, let s0 = h0, let h = SessionAnalysis.heartRate(at: a + d, in: r) else { return nil }
                return s0 - h
            }
            let before = (r.heartRateReadings ?? []).filter { $0.t >= a - 60 && $0.t <= a }.map(\.bpm).max()
            let bpm = readings.map(\.bpm)
            let toZ1 = zone1Bound.flatMap { z in readings.first { $0.bpm < z }.map { $0.t - a } }
            let plannedSeconds = i < (planned?.count ?? 0) ? planned![i].phase.durationSeconds : Int(b - a)
            periods.append(GoalkeeperPeriodStat(
                number: i + 1, name: s.name, plannedSeconds: plannedSeconds, start: a, end: b,
                peakBefore: before, hrAtStart: h0, drop30: drop(30), drop60: drop(60), drop120: drop(120),
                hrAtEnd: SessionAnalysis.heartRate(at: b, in: r), minHR: bpm.min(),
                avgHR: bpm.isEmpty ? nil : Int((Double(bpm.reduce(0, +)) / Double(bpm.count)).rounded()),
                secondsToZone1: toZ1, zone1Bound: zone1Bound))
        }
        return GoalkeeperSummary(periods: periods, evolution: evolution(periods))
    }

    static func evolution(_ p: [GoalkeeperPeriodStat]) -> String? {
        let d = p.compactMap { s in s.drop60.map { (s.number, $0) } }
        guard let first = d.first, let last = d.last, d.count >= 2 else { return nil }
        let diff = last.1 - first.1
        if abs(diff) < 5 { return "Baisse à 60 s stable d'une période Gardien à l'autre (\(first.1) puis \(last.1) bpm)." }
        return diff < 0
            ? "Récupération plus lente en fin de match : −\(first.1) bpm à 60 s à la période \(first.0), −\(last.1) à la période \(last.0) (fatigue)."
            : "Récupération plus rapide en fin de match : −\(first.1) bpm à 60 s à la période \(first.0), −\(last.1) à la période \(last.0)."
    }

    /// Séances au déroulé identique (même empreinte), la séance courante comprise, de la plus
    /// ancienne à la plus récente, au plus `limit`.
    public static func history(for r: SessionRecord, in records: [SessionRecord], limit: Int = 6) -> [GoalkeeperHistoryEntry] {
        guard let sig = r.programSignature else { return [] }
        var all = records.filter { !$0.simulated && $0.id != r.id && $0.programSignature == sig }
        all.append(r)
        return all.sorted { ($0.beltStartDate ?? $0.startDate) < ($1.beltStartDate ?? $1.startDate) }
            .suffix(limit)
            .compactMap { rec in
                guard let s = summary(rec) else { return nil }
                return GoalkeeperHistoryEntry(id: rec.id, date: rec.beltStartDate ?? rec.startDate,
                                              drop60: s.periods.map(\.drop60), hrAtEnd: s.periods.map(\.hrAtEnd),
                                              isCurrent: rec.id == r.id)
            }
    }

    /// Séance courante contre la moyenne des (au plus) 3 précédentes.
    public static func comparison(_ entries: [GoalkeeperHistoryEntry]) -> String? {
        guard let cur = entries.last, cur.isCurrent, entries.count >= 2 else { return nil }
        let prev = entries.dropLast().suffix(3)
        var parts: [String] = []
        if let c = cur.meanDrop60, case let p = prev.compactMap(\.meanDrop60), !p.isEmpty {
            let ref = p.reduce(0, +) / Double(p.count)
            let d = c - ref
            parts.append(abs(d) < 3
                ? String(format: "Baisse moyenne à 60 s : %.0f bpm, comme les séances précédentes (%.0f).", c, ref)
                : String(format: "Baisse moyenne à 60 s : %.0f bpm contre %.0f avant : la FC redescend %@.", c, ref,
                         d > 0 ? "plus vite" : "moins vite"))
        }
        if let c = cur.meanHRAtEnd, case let p = prev.compactMap(\.meanHRAtEnd), !p.isEmpty {
            let ref = p.reduce(0, +) / Double(p.count)
            if abs(c - ref) >= 3 {
                parts.append(String(format: "FC en fin de période Gardien : %.0f bpm contre %.0f.", c, ref))
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}
