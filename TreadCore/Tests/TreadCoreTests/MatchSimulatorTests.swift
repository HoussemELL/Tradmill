import XCTest
@testable import TreadCore

/// Football – Match Simulator 60 : séquence de base (sept matchs réels) adaptée aux permutations au
/// poste de gardien, distance prévue avec transitions, bilan par bloc et par période Gardien.
final class MatchSimulatorTests: XCTestCase {
    private let p = WorkoutProgram.footballMatchSimulator60
    private let run100 = TreadmillProfile.domyosRun100.fallbackCapabilities

    /// Séquence de base fournie (durée s, km/h), avant l'ajout des périodes Gardien.
    private let base: [[(Int, Double)]] = [
        [(240, 4), (180, 6), (180, 8)],
        [(180, 4), (60, 8), (60, 12), (60, 5), (180, 4), (60, 8), (60, 14), (60, 5), (180, 4)],
        [(120, 4), (60, 6), (60, 13), (60, 5), (60, 6), (60, 14), (60, 5), (60, 14), (60, 5), (60, 6), (240, 4)],
        [(180, 4), (120, 7), (60, 14), (60, 6), (120, 4), (120, 7), (60, 14), (60, 6), (120, 4)],
        [(300, 4)],
    ]

    /// Temps passé à chaque vitesse (s).
    private func timeBySpeed(_ l: [(Int, Double)]) -> [Double: Int] {
        l.reduce(into: [:]) { $0[$1.1, default: 0] += $1.0 }
    }

    func testDurationDistanceAndMaxSpeed() {
        XCTAssertEqual(p.totalDurationSeconds, 3600)
        XCTAssertEqual(ProgramDistance.naiveMeters(p), 6000, accuracy: 0.5, "6 000 m théoriques")
        let est = ProgramDistance.estimatedMeters(p)
        XCTAssertEqual(est, 6000, accuracy: 15, "transitions comprises : \(est)")
        XCTAssertEqual(p.maxSpeedKmh, 14)
        XCTAssertTrue(ProgramValidator.validate(p, against: run100).isEmpty)
        XCTAssertTrue(p.isLocked)
        XCTAssertEqual(p.protocolVersion, 1)
        XCTAssertFalse(p.hasAutoSpeed, "jamais d'accélération automatique")
        XCTAssertEqual(p.protocolSignature, WorkoutProgram.footballMatchSimulator60.protocolSignature, "séquence figée")
    }

    /// Chaque bloc garde exactement les durées et vitesses de la base (réordonnées) : même durée,
    /// même distance théorique ; échauffement et retour au calme inchangés.
    func testBlocksKeepTheBaseContent() {
        let s = p.schedule
        let names = WorkoutProgram.matchSimulatorBlocks
        XCTAssertEqual(Array(s.prefix(3)).map { ($0.phase.durationSeconds, $0.phase.speedKmh) }.map { "\($0)" },
                       base[0].map { "\($0)" })
        XCTAssertEqual(s.last?.phase.durationSeconds, 300)
        XCTAssertEqual(s.last?.phase.speedKmh, 4)
        for (i, name) in names.enumerated() {
            let phases = s.filter { $0.repetition?.blockName == name }.map { ($0.phase.durationSeconds, $0.phase.speedKmh) }
            XCTAssertEqual(phases.reduce(0) { $0 + $1.0 }, 900, name)
            XCTAssertEqual(timeBySpeed(phases), timeBySpeed(base[i + 1]), name)
        }
    }

    func testGoalkeeperPeriodsAreIrregularAndFramedByFastRuns() {
        let s = p.schedule
        let gk = s.filter { $0.phase.isGoalkeeper }
        XCTAssertEqual(gk.map(\.phase.durationSeconds), [240, 120, 360], "4, 2 puis 6 min")
        XCTAssertTrue(gk.allSatisfy { $0.phase.speedKmh == 4 })
        XCTAssertEqual(gk.map(\.start), [900, 1620, 2640], "15:00, 27:00, 44:00")
        let gaps = zip(gk, gk.dropFirst()).map { $1.start - $0.end }
        XCTAssertEqual(gaps, [480, 900], "écarts irréguliers")
        XCTAssertEqual(Set(gk.compactMap { $0.repetition?.blockName }).count, 3, "une période par bloc")
        for g in gk {
            let before = s[g.index - 1].phase, after = s[g.index + 1].phase
            XCTAssertEqual(before.kind, .work, "\(g.phase.name) précédée d'un effort rapide")
            XCTAssertGreaterThanOrEqual(before.speedKmh, 13)
            XCTAssertEqual(after.kind, .work, "\(g.phase.name) suivie d'un effort rapide")
            XCTAssertGreaterThanOrEqual(after.speedKmh, 12)
        }
        XCTAssertEqual(gk.map(\.displayName), ["Gardien · 4 min", "Gardien · 2 min", "Gardien · 6 min"], "pas de « · 1/1 »")
    }

    func testDistanceModelMatchesMeasuredSession() {
        // Football – Energy Recovery niveau 1 du 22/12 : 3 730 m mesurés par le tapis.
        let est = ProgramDistance.estimatedMeters(.footballEnergyRecovery)
        XCTAssertEqual(est, 3730, accuracy: 20)
        XCTAssertEqual(ProgramDistance.naiveMeters(.footballEnergyRecovery), 3733.3, accuracy: 0.5)
    }

    /// Révision 11 : seul le nouveau programme est ajouté ; aucun autre n'est réécrit ni retiré.
    func testRevision11OnlyAddsTheMatchSimulator() {
        let installed = [WorkoutProgram.zone2Auto, .cardioBaseline, .footballEnergyRecovery, .footballRSA,
                         WorkoutProgram(name: "12 min rapide", items: [.phase(.init(name: "Course", durationSeconds: 720, speedKmh: 10))])]
        let plan = TemplateLibrary.plan(installed: installed, seededIDs: installed.compactMap(\.templateID), installedRevision: 10)
        XCTAssertEqual(plan.addedNames, ["Football – Match Simulator 60"])
        XCTAssertTrue(plan.updatedNames.isEmpty)
        XCTAssertTrue(plan.removals.isEmpty)
        XCTAssertEqual(plan.upserts.map(\.templateID), [ProgramTemplateID.footballMatchSimulator60])
        // Supprimé par l'utilisateur ensuite : jamais réinstallé.
        let again = TemplateLibrary.plan(installed: installed, seededIDs: plan.seededIDs, installedRevision: 11)
        XCTAssertTrue(again.upserts.isEmpty)
    }

    func testWatchShowsBlockNames() {
        let s = WatchProgramSummary(p)
        XCTAssertEqual(s.groups.filter(\.isBlock).map(\.title), WorkoutProgram.matchSimulatorBlocks)
        XCTAssertEqual(WatchProgramSummary(.footballEnergyRecovery).groups.first { $0.isBlock }?.title, "Répéter 4 ×")
    }

    // MARK: - Séance complète et bilan

    private func runSession() throws -> SessionRecord {
        let t = SimulatedTreadmill(quirks: SimulatedTreadmill.Quirks(),
                                   speedRange: SpeedRange(minKmh: 1, maxKmh: 14, incrementKmh: 0.1), inclinationRange: nil)
        let s = SessionHarness(program: p, profile: .domyosRun100, treadmill: t)
        XCTAssertNoThrow(try s.session.start().get())
        s.run(3630, hrBPM: 140)
        let speeds: [Double] = s.h.sentCommands.compactMap { if case let .setTargetSpeed(v) = $0 { return v }; return nil }
        XCTAssertLessThanOrEqual(speeds.max() ?? 0, 14.0001, "jamais au-delà de 14 km/h")
        for (a, b) in zip(speeds, speeds.dropFirst()) where b > a { XCTAssertLessThanOrEqual(b - a, 1.0001, "palier \(a) → \(b)") }
        return try XCTUnwrap(s.finished)
    }

    /// FC synthétique : 172 à la fin des actions rapides, puis baisse exponentielle vers 105.
    private func withSyntheticHR(_ r: SessionRecord) -> SessionRecord {
        var r = r
        r.zoneSettings = HeartZoneSettings(maxHR: 193, restingHR: 52)
        let spans = r.phaseSpans ?? []
        var readings: [HeartRatePoint] = []
        var t = 0.0
        let end = r.samples.last?.t ?? 3600
        while t <= end {
            let span = spans.last { $0.start <= t }
            var bpm = 120
            if let sp = span {
                let into = t - sp.start
                if sp.kind == .work { bpm = 150 + Int(min(into, 60) / 60 * 22) }
                else if let prev = spans.last(where: { $0.start < sp.start && $0.kind == .work }), let pe = prev.end, sp.start - pe < 1 {
                    bpm = 105 + Int((67 * exp(-into / 50)).rounded())
                } else { bpm = 115 }
            }
            readings.append(.init(t: t, bpm: bpm, source: .appleWatch))
            t += 5
        }
        r.heartRateReadings = readings
        return r
    }

    func testFullSessionAndSummaries() throws {
        let raw = try runSession()
        XCTAssertNil(ProgressAnalysis.entry(for: raw), "comparé par bloc et par période Gardien, pas sur une phase fixe")
        let r = withSyntheticHR(raw)
        let blocks = BlockAnalysis.blocks(r)
        XCTAssertEqual(blocks.map(\.name), WorkoutProgram.matchSimulatorBlocks)
        XCTAssertEqual(blocks.map(\.plannedMeters).map { Int($0.rounded()) }, [1467, 1633, 1600])
        for b in blocks {
            XCTAssertEqual(b.duration, 900, accuracy: 2, b.name)
            XCTAssertNotNil(b.meters)
            XCTAssertEqual(b.meters ?? 0, b.plannedMeters, accuracy: b.plannedMeters * 0.05, b.name)
            XCTAssertNotNil(b.avgHR)
            XCTAssertEqual(Double(b.maxHR ?? 0), 171, accuracy: 1.01)
            XCTAssertEqual((b.zoneSeconds ?? []).reduce(0, +), 900, accuracy: 15, "temps par zone sur le bloc")
            XCTAssertFalse(b.recoveries.isEmpty)
            XCTAssertNotNil(b.meanDrop30)
        }
        let gk = try XCTUnwrap(GoalkeeperAnalysis.summary(r))
        XCTAssertEqual(gk.periods.map(\.plannedSeconds), [240, 120, 360])
        for g in gk.periods {
            XCTAssertTrue(g.completed)
            XCTAssertEqual(g.hrAtStart ?? 0, 172, accuracy: 2)
            XCTAssertEqual(g.drop30 ?? 0, 172 - (105 + 37), accuracy: 3)   // 67·e^(−30/50) ≈ 37
            XCTAssertEqual(g.drop60 ?? 0, 172 - (105 + 20), accuracy: 3)   // ≈ 20
            if g.plannedSeconds > 120 {
                XCTAssertEqual(g.drop120 ?? 0, 172 - (105 + 6), accuracy: 3)
            } else {
                XCTAssertNil(g.drop120, "période de 2 min : la mesure à 2 min tomberait sur l'effort suivant")
            }
            XCTAssertEqual(g.zone1Bound, 137)
            XCTAssertNotNil(g.secondsToZone1)
        }
        XCTAssertTrue(gk.evolution?.hasPrefix("Baisse à 60 s stable") == true, gk.evolution ?? "")
    }

    func testHistoryComparesSameSequenceOnly() throws {
        var raw = try runSession()
        raw.simulated = false   // banc de test : séance simulée, exclue des comparaisons sinon
        var older = withSyntheticHR(raw)
        older.id = UUID()
        older.beltStartDate = (raw.beltStartDate ?? raw.startDate).addingTimeInterval(-86_400)
        older.heartRateReadings = older.heartRateReadings?.map { .init(t: $0.t, bpm: $0.bpm + 4, source: $0.source) }
        let current = withSyntheticHR(raw)
        var other = withSyntheticHR(raw)
        other.id = UUID()
        other.programSignature = "autre"
        let h = GoalkeeperAnalysis.history(for: current, in: [older, other, current])
        XCTAssertEqual(h.map(\.id), [older.id, current.id])
        let text = try XCTUnwrap(GoalkeeperAnalysis.comparison(h))
        XCTAssertTrue(text.contains("FC en fin de période Gardien"), text)
        XCTAssertEqual(BlockAnalysis.history(for: current, in: [older, other, current]).count, 2)
    }

    // MARK: - Ressenti par bloc

    func testBlockFeedbackIsClampedKeptAndSaved() throws {
        var r = SessionRecord(startDate: Date(), program: p, treadmillName: nil, profileID: nil, simulated: false)
        r.setFeedback(BlockFeedback(block: "Bloc 1 – Mise en rythme", muscleFatigue: 12, breathing: 4))
        r.setFeedback(BlockFeedback(block: "Bloc 1 – Mise en rythme", muscleFatigue: 6, breathing: 4))
        XCTAssertEqual(r.blockFeedback?.count, 1)
        XCTAssertEqual(r.feedback(for: "Bloc 1 – Mise en rythme")?.muscleFatigue, 6)
        XCTAssertEqual(BlockFeedback(block: "x", muscleFatigue: 12, breathing: -1), BlockFeedback(block: "x", muscleFatigue: 10, breathing: 0))
        // Une mise à jour automatique (pas, Santé) ne perd pas la saisie.
        var auto = SessionRecord(startDate: r.startDate, program: p, treadmillName: nil, profileID: nil, simulated: false)
        auto.id = r.id
        auto.keepUserInput(from: r)
        XCTAssertEqual(auto.blockFeedback, r.blockFeedback)
        // Sauvegarde JSON : champ conservé ; une ancienne séance sans ce champ se relit.
        let data = try JSONEncoder().encode(r)
        XCTAssertEqual(try JSONDecoder().decode(SessionRecord.self, from: data).blockFeedback, r.blockFeedback)
        var old = r
        old.blockFeedback = nil
        let oldData = try JSONEncoder().encode(old)
        XCTAssertNil(try JSONDecoder().decode(SessionRecord.self, from: oldData).blockFeedback)
    }
}
