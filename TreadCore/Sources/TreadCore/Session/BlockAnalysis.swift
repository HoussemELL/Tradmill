import Foundation

/// Récupération après un effort d'un bloc.
public struct BlockRecovery: Equatable, Sendable, Identifiable {
    public var id: Int { spanIndex }
    public let spanIndex: Int
    public let name: String
    public let hrAtEnd: Int?
    public let drop30: Int?
    public let drop60: Int?
    /// Temps sans effort après celui-ci (s) : la baisse à 60 s n'est calculée que s'il atteint 60 s.
    public let recoverySeconds: Double
}

/// Indicateurs d'un bloc nommé (Football – Match Simulator 60).
public struct BlockStat: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public let number: Int
    public let name: String
    public let start: Double
    public let end: Double
    public let plannedSeconds: Int
    /// Distance théorique du bloc (durée × vitesse, m).
    public let plannedMeters: Double
    /// Distance réelle mesurée pendant le bloc (m).
    public let meters: Double?
    public let avgHR: Int?
    public let maxHR: Int?
    /// Temps par zone (index 0 = sous Z1, 1…5), même règle que la séance.
    public let zoneSeconds: [Double]?
    public let recoveries: [BlockRecovery]
    public let feedback: BlockFeedback?

    public var duration: Double { end - start }
    public var meanDrop30: Double? { RepetitionSummary.mean(recoveries.compactMap(\.drop30)) }
    public var meanDrop60: Double? { RepetitionSummary.mean(recoveries.compactMap(\.drop60)) }
}

public struct BlockHistoryEntry: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let date: Date
    public let blocks: [BlockStat]
    public let isCurrent: Bool
}

/// Comparaison des blocs d'une séance : distance réelle, FC moyenne et maximale, temps par zone,
/// baisse de FC 30 et 60 s après les efforts quand la récupération le permet, ressenti saisi.
public enum BlockAnalysis {
    public static func blocks(_ r: SessionRecord) -> [BlockStat] {
        guard let program = r.program, let spans = r.phaseSpans, !spans.isEmpty else { return [] }
        let schedule = program.schedule
        func block(of span: PhaseSpan) -> String? {
            schedule.indices.contains(span.index) ? schedule[span.index].repetition?.blockName : nil
        }
        var names: [String] = []
        for s in spans { if let b = block(of: s), !names.contains(b) { names.append(b) } }
        guard names.count >= 2 else { return [] }
        let sessionEnd = r.samples.last?.t ?? 0
        let workStarts = spans.filter { $0.kind == .work }.map(\.start)
        return names.enumerated().compactMap { i, name -> BlockStat? in
            let inBlock = spans.enumerated().filter { block(of: $0.element) == name }
            guard let first = inBlock.first, let last = inBlock.last else { return nil }
            let a = first.element.start
            let b = last.element.end ?? (last.offset + 1 < spans.count ? spans[last.offset + 1].start : sessionEnd)
            let plannedPhases = schedule.filter { $0.repetition?.blockName == name }
            let planned = plannedPhases.reduce(0.0) { $0 + Double($1.phase.durationSeconds) * $1.phase.speedKmh / 3.6 }
            let hr = (r.heartRateReadings ?? []).filter { $0.t >= a && $0.t < b }.map(\.bpm)
            let recoveries: [BlockRecovery] = inBlock.compactMap { idx, s in
                guard s.kind == .work, let end = s.end else { return nil }
                let next = workStarts.first { $0 > s.start + 0.5 } ?? sessionEnd
                let rest = max(0, next - end)
                let h0 = SessionAnalysis.heartRate(at: end, in: r)
                func drop(_ d: Double) -> Int? {
                    guard rest >= d, let h0, let h = SessionAnalysis.heartRate(at: end + d, in: r) else { return nil }
                    return h0 - h
                }
                return BlockRecovery(spanIndex: idx, name: s.name, hrAtEnd: h0, drop30: drop(30), drop60: drop(60),
                                     recoverySeconds: rest)
            }
            return BlockStat(
                number: i + 1, name: name, start: a, end: b,
                plannedSeconds: plannedPhases.reduce(0) { $0 + $1.phase.durationSeconds },
                plannedMeters: planned, meters: distance(r, from: a, to: b),
                avgHR: hr.isEmpty ? nil : Int((Double(hr.reduce(0, +)) / Double(hr.count)).rounded()),
                maxHR: hr.max(),
                zoneSeconds: r.zoneSettings.map { SessionAnalysis.zoneSeconds(r, zones: $0, window: (a, b)) },
                recoveries: recoveries, feedback: r.feedback(for: name))
        }
    }

    /// Distance parcourue entre deux instants (compteur cumulé des échantillons).
    static func distance(_ r: SessionRecord, from a: Double, to b: Double) -> Double? {
        let inside = r.samples.filter { $0.t >= a - 1.5 && $0.t <= b + 1.5 }
        guard let s0 = inside.min(by: { abs($0.t - a) < abs($1.t - a) }),
              let s1 = inside.min(by: { abs($0.t - b) < abs($1.t - b) }), s1.t > s0.t else { return nil }
        return max(0, s1.distance - s0.distance)
    }

    /// Lecture courte : quel bloc a le plus coûté, et la récupération baisse-t-elle au fil des blocs ?
    public static func reading(_ blocks: [BlockStat]) -> String? {
        guard blocks.count >= 2 else { return nil }
        var parts: [String] = []
        if let hardest = blocks.filter({ $0.avgHR != nil }).max(by: { $0.avgHR! < $1.avgHR! }) {
            parts.append("FC moyenne la plus haute : bloc \(hardest.number) (\(hardest.avgHR!) bpm).")
        }
        let d60 = blocks.compactMap { b in b.meanDrop60.map { (b.number, $0) } }
        if let f = d60.first, let l = d60.last, d60.count >= 2, abs(l.1 - f.1) >= 4 {
            parts.append(String(format: "Baisse à 60 s : %.0f bpm au bloc %d, %.0f au bloc %d", f.1, f.0, l.1, l.0)
                         + (l.1 < f.1 ? " : récupération plus lente avec la fatigue." : "."))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// Séances au déroulé identique (même empreinte), séance courante comprise, de la plus
    /// ancienne à la plus récente, au plus `limit`.
    public static func history(for r: SessionRecord, in records: [SessionRecord], limit: Int = 6) -> [BlockHistoryEntry] {
        guard let sig = r.programSignature else { return [] }
        var all = records.filter { !$0.simulated && $0.id != r.id && $0.programSignature == sig }
        all.append(r)
        return all.sorted { ($0.beltStartDate ?? $0.startDate) < ($1.beltStartDate ?? $1.startDate) }
            .suffix(limit)
            .compactMap { rec in
                let b = blocks(rec)
                return b.isEmpty ? nil : BlockHistoryEntry(id: rec.id, date: rec.beltStartDate ?? rec.startDate,
                                                           blocks: b, isCurrent: rec.id == r.id)
            }
    }
}
