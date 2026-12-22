import Foundation

/// Une répétition (phase d'effort) exécutée : FC pendant l'effort et récupération qui suit.
public struct RepetitionStat: Equatable, Sendable, Identifiable {
    /// Numéro de la répétition (1, 2…) dans l'ordre d'exécution.
    public var number: Int
    public var name: String
    /// Secondes depuis le début de la séance.
    public var start: Double
    public var end: Double
    /// Accélération à valider : vrai si validée, faux si la durée maximale a été atteinte.
    public var validated: Bool?
    /// Effort mené à son terme (validé, ou au moins 80 % de sa durée prévue).
    public var completed: Bool
    public var avgHR: Int?
    public var maxHR: Int?
    /// FC à la fin de l'effort.
    public var hrAtEnd: Int?
    /// Baisse de FC 30 et 60 s après la fin de l'effort, quand la récupération dure assez
    /// longtemps (pas de nouvel effort avant) et que la FC est mesurée à ces instants.
    public var drop30: Int?
    public var drop60: Int?
    /// Récupération disponible avant l'effort suivant (ou la fin des mesures), en secondes.
    public var recoverySeconds: Double

    public var id: Int { number }
    public var duration: Double { max(0, end - start) }
}

/// Bilan des répétitions d'une séance (programmes à efforts répétés).
public struct RepetitionSummary: Equatable, Sendable {
    public var reps: [RepetitionStat]
    /// Répétitions prévues par le programme lancé.
    public var planned: Int
    /// Répétitions menées à leur terme.
    public var completed: Int
    public var level: Int?
    /// Vitesse des efforts (programmes sur tapis à vitesse d'effort réglable).
    public var effortSpeedKmh: Double?
    /// Accélérations à valider (séance sans tapis).
    public var openEnded: Bool

    public var meanDrop30: Double? { Self.mean(reps.compactMap(\.drop30)) }
    public var meanDrop60: Double? { Self.mean(reps.compactMap(\.drop60)) }
    public var meanPeakHR: Double? { Self.mean(reps.compactMap(\.maxHR)) }

    static func mean(_ v: [Int]) -> Double? { v.isEmpty ? nil : Double(v.reduce(0, +)) / Double(v.count) }

    /// Évolution de la récupération entre la première et la dernière répétition mesurées
    /// (baisse à 60 s, sinon à 30 s).
    public var evolution: String? {
        for (key, label) in [(\RepetitionStat.drop60, "60 s"), (\RepetitionStat.drop30, "30 s")] {
            let measured = reps.filter { $0[keyPath: key] != nil }
            guard measured.count >= 2, let a = measured.first, let b = measured.last,
                  let da = a[keyPath: key], let db = b[keyPath: key] else { continue }
            let d = db - da
            let verdict = d <= -5 ? "récupération plus lente en fin de séance (fatigue)"
                : d >= 5 ? "récupération plus rapide en fin de séance" : "récupération stable d'une répétition à l'autre"
            return "Baisse de FC à \(label) : \(da) bpm après la répétition \(a.number), \(db) après la \(b.number) (\(d >= 0 ? "+" : "")\(d)) — \(verdict)"
        }
        return nil
    }
}

/// Une séance du même programme et du même niveau, pour comparer.
public struct RepetitionHistoryEntry: Equatable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    public var completed: Int
    public var planned: Int
    public var meanDrop30: Double?
    public var meanDrop60: Double?
    public var meanPeakHR: Double?
    public var effortSpeedKmh: Double?
    public var isCurrent: Bool
}

public enum RepetitionAnalysis {
    /// Précision acceptée sur l'instant d'une mesure de FC (s).
    static let tolerance: Double = 5

    /// Bilan des répétitions ; nil si la séance n'a aucune phase d'effort enregistrée.
    public static func summary(_ r: SessionRecord) -> RepetitionSummary? {
        guard let spans = r.phaseSpans, spans.contains(where: { $0.kind == .work }) else { return nil }
        let schedule = r.program?.schedule ?? []
        let lastMeasure = max(r.samples.last?.t ?? 0, r.heartRateReadings?.last?.t ?? 0)
        let sessionEnd = r.samples.last?.t ?? lastMeasure
        var reps: [RepetitionStat] = []
        for (i, span) in spans.enumerated() where span.kind == .work {
            let end = span.end ?? (i + 1 < spans.count ? spans[i + 1].start : sessionEnd)
            guard end > span.start else { continue }
            let nextEffort = spans[(i + 1)...].first { $0.kind == .work }?.start
            let recovery = max(0, (nextEffort ?? lastMeasure) - end)
            let planned = schedule.first { $0.index == span.index }?.phase
            let open = planned?.isOpenEnded == true || span.validated != nil
            let completed = open ? span.validated == true
                : Double(planned?.durationSeconds ?? 0) * 0.8 <= end - span.start
            var stat = RepetitionStat(number: reps.count + 1, name: span.name, start: span.start, end: end,
                                      validated: span.validated, completed: completed,
                                      recoverySeconds: recovery)
            let (avg, mx) = heartStats(r, from: span.start, to: end)
            stat.avgHR = avg
            stat.maxHR = mx
            stat.hrAtEnd = SessionAnalysis.heartRate(at: end, in: r, tolerance: tolerance)
            if let h0 = stat.hrAtEnd {
                if recovery >= 30, let h = SessionAnalysis.heartRate(at: end + 30, in: r, tolerance: tolerance) { stat.drop30 = h0 - h }
                if recovery >= 60, let h = SessionAnalysis.heartRate(at: end + 60, in: r, tolerance: tolerance) { stat.drop60 = h0 - h }
            }
            reps.append(stat)
        }
        guard !reps.isEmpty else { return nil }
        let program = r.program
        let effortSpeed: Double? = program?.variants?.workSpeed != nil
            ? schedule.first { $0.phase.kind == .work }?.phase.speedKmh : nil
        return RepetitionSummary(reps: reps, planned: program?.plannedRepetitions ?? reps.count,
                                 completed: reps.filter(\.completed).count, level: program?.level,
                                 effortSpeedKmh: effortSpeed, openEnded: schedule.contains { $0.phase.isOpenEnded })
    }

    /// FC moyenne (pondérée par le temps) et maximale sur un intervalle : mesures horodatées si
    /// présentes, sinon échantillons 1 Hz.
    static func heartStats(_ r: SessionRecord, from a: Double, to b: Double) -> (Int?, Int?) {
        // Fin incluse : la FC mesurée à la fin de l'effort en est souvent le pic.
        if let readings = r.heartRateReadings?.filter({ $0.t >= a && $0.t <= b }), !readings.isEmpty {
            let values = readings.map(\.bpm)
            return (Int((Double(values.reduce(0, +)) / Double(values.count)).rounded()), values.max())
        }
        var sum = 0.0, time = 0.0
        var mx: Int?
        for (k, s) in r.samples.enumerated() where s.t >= a && s.t < b && !s.paused {
            guard let h = s.hr else { continue }
            let dt = k + 1 < r.samples.count ? max(0, min(r.samples[k + 1].t - s.t, 5)) : 1
            sum += Double(h) * max(dt, 0.001)
            time += max(dt, 0.001)
            mx = max(mx ?? h, h)
        }
        return (time > 0 ? Int((sum / time).rounded()) : nil, mx)
    }

    /// Même programme (même `templateID`, ou même programme personnel) et même niveau.
    public static func sameProgramAndLevel(_ a: SessionRecord, _ b: SessionRecord) -> Bool {
        guard let pa = a.program, let pb = b.program else { return false }
        let ta = a.templateID ?? pa.templateID, tb = b.templateID ?? pb.templateID
        let sameProgram = ta != nil ? ta == tb : pa.id == pb.id
        return sameProgram && pa.level == pb.level
    }

    /// Séances du même programme et du même niveau (la séance courante comprise), de la plus
    /// ancienne à la plus récente, au plus `limit` (les plus récentes).
    public static func history(for r: SessionRecord, in records: [SessionRecord], limit: Int = 6) -> [RepetitionHistoryEntry] {
        var all = records.filter { !$0.simulated && $0.id != r.id && sameProgramAndLevel($0, r) }
        all.append(r)
        return all.sorted { ($0.beltStartDate ?? $0.startDate) < ($1.beltStartDate ?? $1.startDate) }
            .suffix(limit)
            .compactMap { rec in
                guard let s = summary(rec) else { return nil }
                return RepetitionHistoryEntry(id: rec.id, date: rec.beltStartDate ?? rec.startDate, completed: s.completed,
                                              planned: s.planned, meanDrop30: s.meanDrop30, meanDrop60: s.meanDrop60,
                                              meanPeakHR: s.meanPeakHR, effortSpeedKmh: s.effortSpeedKmh,
                                              isCurrent: rec.id == r.id)
            }
    }

    /// Séance courante contre la moyenne des (au plus) 3 précédentes : baisse de FC à 60 s
    /// (sinon 30 s), répétitions menées à terme.
    public static func comparison(_ entries: [RepetitionHistoryEntry]) -> String? {
        guard let current = entries.last, current.isCurrent else { return nil }
        let previous = entries.dropLast().suffix(3)
        guard !previous.isEmpty else { return nil }
        for (key, label) in [(\RepetitionHistoryEntry.meanDrop60, "60 s"), (\RepetitionHistoryEntry.meanDrop30, "30 s")] {
            let prev = previous.compactMap { $0[keyPath: key] }
            guard let v = current[keyPath: key], !prev.isEmpty else { continue }
            let d = v - prev.reduce(0, +) / Double(prev.count)
            let verdict = d >= 2 ? "la FC redescend plus vite qu'avant" : d <= -2 ? "la FC redescend moins vite qu'avant (fatigue, chaleur, sommeil ?)" : "stable"
            return String(format: "Baisse moyenne de FC à %@ : %.0f bpm (%+.0f vs les %d précédentes) — %@",
                          label, v, d, prev.count, verdict)
        }
        let prevDone = previous.map(\.completed)
        return "Répétitions menées à terme : \(current.completed)/\(current.planned) (précédentes : \(prevDone.map(String.init).joined(separator: ", ")))"
    }
}
