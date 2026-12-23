import XCTest
@testable import TreadCore

/// Football – Match Simulator 50 (remplace le 60 en révision 12) : séquence fournie à l'identique,
/// distance prévue avec transitions, réduction durable de l'intensité, bilan par bloc et par
/// période Gardien.
final class MatchSimulatorTests: XCTestCase {
    private let p = WorkoutProgram.footballMatchSimulator50
    private let run100 = TreadmillProfile.domyosRun100.fallbackCapabilities

    /// Séquence fournie (durée s, km/h) : échauffement, trois blocs, retour au calme.
    private let spec: [[(Int, Double)]] = [
        [(120, 4), (180, 6), (180, 8)],
        [(120, 8), (60, 12), (60, 6), (60, 14), (60, 6), (120, 4), (60, 14), (60, 6), (120, 8)],
        [(60, 14), (60, 7), (60, 14), (60, 7), (240, 4), (60, 14), (60, 7), (60, 14), (60, 7)],
        [(60, 4.5), (60, 14), (60, 7), (60, 14), (60, 7), (360, 4), (60, 14), (60, 7), (60, 4.5)],
        [(240, 4)],
    ]

    func testExactSequence() {
        let got = p.schedule.map { "\($0.phase.durationSeconds)@\($0.phase.speedKmh)" }
        XCTAssertEqual(got, spec.flatMap { $0 }.map { "\($0.0)@\($0.1)" })
        let names = WorkoutProgram.matchSimulatorBlocks
        for (i, name) in names.enumerated() {
            let phases = p.schedule.filter { $0.repetition?.blockName == name }
            XCTAssertEqual(phases.map { "\($0.phase.durationSeconds)@\($0.phase.speedKmh)" }, spec[i + 1].map { "\($0.0)@\($0.1)" }, name)
        }
        XCTAssertEqual(p.schedule.prefix(3).map(\.phase.kind), [.warmup, .warmup, .warmup])
        XCTAssertEqual(p.schedule.last?.phase.kind, .cooldown)
        XCTAssertEqual(p.schedule.filter { $0.phase.kind == .work }.map(\.phase.speedKmh), [12] + Array(repeating: 14, count: 9),
                       "efforts : 1 × 12 km/h et 9 × 14 km/h")
    }

    /// Vérification finale demandée : 3 000 s, 6 000 m, 600 s à 12–14 km/h dont 540 s à 14, 720 s Gardien.
    func testFinalTotals() {
        let s = p.schedule
        XCTAssertEqual(p.totalDurationSeconds, 3000)
        XCTAssertEqual(ProgramDistance.naiveMeters(p), 6000, accuracy: 0.001, "6 000 m théoriques hors transitions")
        XCTAssertEqual(ProgramDistance.naiveMeters(p) / Double(p.totalDurationSeconds) * 3.6, 7.2, accuracy: 0.0001, "7,2 km/h de moyenne")
        XCTAssertEqual(s.filter { $0.phase.speedKmh >= 12 && $0.phase.speedKmh <= 14 }.reduce(0) { $0 + $1.phase.durationSeconds }, 600)
        XCTAssertEqual(s.filter { $0.phase.speedKmh == 14 }.reduce(0) { $0 + $1.phase.durationSeconds }, 540)
        XCTAssertEqual(s.filter { $0.phase.isGoalkeeper }.reduce(0) { $0 + $1.phase.durationSeconds }, 720)
        XCTAssertEqual(p.maxSpeedKmh, 14)
        let est = ProgramDistance.estimatedMeters(p)
        // Transitions comprises : un peu moins (montées vers 14 km/h par paliers), jamais compensé.
        XCTAssertEqual(est, 5970, accuracy: 10, "transitions comprises : \(est)")
        XCTAssertTrue(ProgramValidator.validate(p, against: run100).isEmpty)
        XCTAssertTrue(p.isLocked)
        XCTAssertEqual(p.protocolVersion, 1)
        XCTAssertNil(p.variants, "un seul niveau")
        XCTAssertFalse(p.hasAutoSpeed, "jamais d'accélération automatique")
        XCTAssertTrue(p.keepsReducedIntensity)
        XCTAssertEqual(p.protocolSignature, WorkoutProgram.footballMatchSimulator50.protocolSignature, "séquence figée")
        XCTAssertNotEqual(p.protocolSignature, WorkoutProgram.footballMatchSimulator60.protocolSignature)
    }

    func testGoalkeeperPeriods() {
        let gk = p.schedule.filter { $0.phase.isGoalkeeper }
        XCTAssertEqual(gk.map(\.phase.durationSeconds), [120, 240, 360], "2, 4 puis 6 min")
        XCTAssertTrue(gk.allSatisfy { $0.phase.speedKmh == 4 })
        XCTAssertEqual(gk.map(\.start), [840, 1440, 2220], "14:00, 24:00, 37:00")
        XCTAssertEqual(gk.compactMap { $0.repetition?.blockName }, WorkoutProgram.matchSimulatorBlocks, "une période par bloc")
        XCTAssertEqual(gk.map(\.displayName), ["Gardien · 2 min", "Gardien · 4 min", "Gardien · 6 min"], "pas de « · 1/1 »")
        XCTAssertTrue(p.hasGoalkeeperPeriods)
    }

    func testDistanceModelMatchesMeasuredSession() {
        // Football – Energy Recovery niveau 1 du 22/12 : 3 730 m mesurés par le tapis.
        let est = ProgramDistance.estimatedMeters(.footballEnergyRecovery)
        XCTAssertEqual(est, 3730, accuracy: 20)
        XCTAssertEqual(ProgramDistance.naiveMeters(.footballEnergyRecovery), 3733.3, accuracy: 0.5)
    }

    /// Révision 12 : Match Simulator 60 retiré du catalogue, Match Simulator 50 ajouté ; rien d'autre ne change.
    func testRevision12ReplacesTheMatchSimulator() {
        let mine = WorkoutProgram(name: "12 min rapide", items: [.phase(.init(name: "Course", durationSeconds: 720, speedKmh: 10))])
        let installed = [WorkoutProgram.zone2Auto, .cardioBaseline, .footballEnergyRecovery, .footballRSA, .footballMatchSimulator60, mine]
        let sixty = installed[4]
        let plan = TemplateLibrary.plan(installed: installed, seededIDs: installed.compactMap(\.templateID), installedRevision: 11)
        XCTAssertEqual(plan.revision, 12)
        XCTAssertEqual(plan.addedNames, ["Football – Match Simulator 50"])
        XCTAssertTrue(plan.updatedNames.isEmpty, "aucun autre programme réécrit")
        XCTAssertEqual(plan.removals, [sixty.id], "seul Match Simulator 60 est retiré")
        XCTAssertEqual(plan.upserts.map(\.templateID), [ProgramTemplateID.footballMatchSimulator50])
        // Plus jamais réinstallé ; le 50 supprimé par l'utilisateur ne revient pas non plus.
        let again = TemplateLibrary.plan(installed: installed.filter { $0.id != sixty.id }, seededIDs: plan.seededIDs, installedRevision: 12)
        XCTAssertTrue(again.upserts.isEmpty)
        XCTAssertTrue(again.removals.isEmpty)
        XCTAssertFalse(WorkoutProgram.templates.contains { $0.templateID == ProgramTemplateID.footballMatchSimulator60 })
    }

    /// Les séances faites avec le 60 gardent leur copie du programme : bilan par bloc et Gardien intacts.
    func testPastSixtySessionsStillAnalysed() throws {
        let old = WorkoutProgram.footballMatchSimulator60
        XCTAssertTrue(old.hasGoalkeeperPeriods)
        var r = SessionRecord(startDate: Date(), program: old, treadmillName: nil, profileID: nil, simulated: false)
        r.phaseSpans = old.schedule.map { PhaseSpan(index: $0.index, name: $0.phase.name, kind: $0.phase.kind,
                                                   targetSpeedKmh: $0.phase.speedKmh, targetInclinePercent: 0,
                                                   start: Double($0.start), end: Double($0.end)) }
        let data = try JSONEncoder().encode(r)
        let back = try JSONDecoder().decode(SessionRecord.self, from: data)
        XCTAssertEqual(back.program?.name, "Football – Match Simulator 60")
        XCTAssertEqual(BlockAnalysis.blocks(back).map(\.name), WorkoutProgram.matchSimulatorBlocks)
        XCTAssertEqual(GoalkeeperAnalysis.summary(back)?.periods.map(\.plannedSeconds), [240, 120, 360])
    }

    func testWatchShowsBlockNames() {
        let s = WatchProgramSummary(p)
        XCTAssertEqual(s.groups.filter(\.isBlock).map(\.title), WorkoutProgram.matchSimulatorBlocks)
        XCTAssertEqual(WatchProgramSummary(.footballEnergyRecovery).groups.first { $0.isBlock }?.title, "Répéter 4 ×")
    }

    // MARK: - Réduction durable de l'intensité

    private func harness(_ program: WorkoutProgram) -> SessionHarness {
        let t = SimulatedTreadmill(quirks: SimulatedTreadmill.Quirks(),
                                   speedRange: SpeedRange(minKmh: 1, maxKmh: 14, incrementKmh: 0.1), inclinationRange: nil)
        return SessionHarness(program: program, profile: .domyosRun100, treadmill: t)
    }

    /// Avance jusqu'à `seconds` dans la phase `index`.
    private func advance(_ s: SessionHarness, to index: Int, plus seconds: Double = 20) {
        var guardCount = 0
        while (s.session.engine.currentPhase?.index ?? -1) < index && guardCount < 40_000 {
            s.run(1, hrBPM: 140)
            guardCount += 1
        }
        s.run(seconds, hrBPM: 140)
    }

    func testReductionDuringEffortIsKeptUntilRestored() throws {
        let s = harness(p)
        XCTAssertNoThrow(try s.session.start().get())
        // Phase 6 : premier effort intense à 14 km/h ; baisse à 11.
        advance(s, to: 6)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
        XCTAssertNoThrow(try s.session.setManualSpeed(11).get())
        XCTAssertEqual(s.session.intensityCapKmh, 11)
        // Récupération à 6 et Gardien à 4 : inchangées (sous le plafond).
        advance(s, to: 7)
        XCTAssertEqual(s.session.effectiveTargets.speed, 6)
        advance(s, to: 8)
        XCTAssertEqual(s.session.effectiveTargets.speed, 4)
        // Effort suivant : reste à 11, sans remonter seul à 14.
        advance(s, to: 9)
        XCTAssertEqual(s.session.effectiveTargets.speed, 11)
        s.run(30, hrBPM: 140)
        XCTAssertEqual(s.session.effectiveTargets.speed, 11)
        // Course à 8 (sous le plafond) : vitesse prévue.
        advance(s, to: 11)
        XCTAssertEqual(s.session.effectiveTargets.speed, 8)
        // Bloc 2 : toujours plafonné, jusqu'à « Rétablir l'intensité ».
        advance(s, to: 12)
        XCTAssertEqual(s.session.effectiveTargets.speed, 11)
        s.session.restoreIntensity()
        XCTAssertNil(s.session.intensityCapKmh)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14, "l'effort en cours reprend la vitesse prévue")
        advance(s, to: 14)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
        let speeds: [Double] = s.h.sentCommands.compactMap { if case let .setTargetSpeed(v) = $0 { return v }; return nil }
        for (a, b) in zip(speeds, speeds.dropFirst()) where b > a { XCTAssertLessThanOrEqual(b - a, 1.0001, "transitions progressives : \(a) → \(b)") }
        let caps = try XCTUnwrap(s.session.record.intensityCaps)
        XCTAssertEqual(caps.map(\.kmh), [11, nil])
        XCTAssertEqual(s.session.record.lowestIntensityCap, 11)
        XCTAssertTrue(s.session.record.events.contains { $0.detail.contains("plafonnés à 11.0 km/h") })
        // Export JSON de la séance : plafonds conservés.
        let export = RythmeSessionExport(record: s.session.record)
        XCTAssertEqual(export.intensityCaps?.map(\.kmh), [11, nil])
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let back = try d.decode(RythmeSessionExport.self, from: RythmeSessionExport.json([s.session.record]))
        XCTAssertEqual(back.intensityCaps, export.intensityCaps)
    }

    func testRaisingBackDuringEffortLiftsTheCap() {
        let s = harness(p)
        XCTAssertNoThrow(try s.session.start().get())
        advance(s, to: 6)
        XCTAssertNoThrow(try s.session.setManualSpeed(12).get())
        XCTAssertEqual(s.session.intensityCapKmh, 12)
        advance(s, to: 9)
        XCTAssertNoThrow(try s.session.setManualSpeed(14).get())
        XCTAssertNil(s.session.intensityCapKmh, "remonter soi-même à la vitesse prévue vaut accord")
        advance(s, to: 12)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
    }

    func testReductionOutsideEffortsOrOtherProgramsIsTemporary() {
        // Baisse pendant une récupération : jusqu'à la phase suivante seulement.
        let s = harness(p)
        XCTAssertNoThrow(try s.session.start().get())
        advance(s, to: 7)
        XCTAssertNoThrow(try s.session.setManualSpeed(5).get())
        XCTAssertNil(s.session.intensityCapKmh)
        advance(s, to: 9)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
        // Autres programmes : comportement inchangé (consigne manuelle jusqu'à la phase suivante).
        let e = harness(.footballEnergyRecovery)
        XCTAssertFalse(WorkoutProgram.footballEnergyRecovery.keepsReducedIntensity)
        XCTAssertNoThrow(try e.session.start().get())
        let firstWork = WorkoutProgram.footballEnergyRecovery.schedule.first { $0.phase.kind == .work }!.index
        advance(e, to: firstWork)
        let planned = e.session.effectiveTargets.speed
        XCTAssertNoThrow(try e.session.setManualSpeed(planned - 2).get())
        XCTAssertNil(e.session.intensityCapKmh)
    }

    func testWatchStatusCarriesTheCap() throws {
        var st = WatchLiveStatus(state: .running, stateLabel: "", programName: nil, activeSeconds: 0, speedKmh: nil,
                                 inclinePercent: nil, targetSpeedKmh: 0, targetInclinePercent: 0, phaseName: nil,
                                 phaseIndex: nil, phaseCount: 0, phaseRemaining: nil, programRemaining: nil,
                                 nextPhaseName: nil, zoneBounds: [], zoneSeconds: [], targetZone: nil,
                                 phoneHeartRate: nil, phoneHeartRateSource: nil, phoneZone: nil, autopilotStatus: nil,
                                 autopilotManual: false, sentAt: Date())
        st = st.withIntensityCap(11)
        let back = try JSONDecoder().decode(WatchLiveStatus.self, from: JSONEncoder().encode(st))
        XCTAssertEqual(back.intensityCapKmh, 11)
        XCTAssertEqual(WatchControl.maxAge(for: .restoreIntensity), 8)
    }

    // MARK: - Séance complète et bilan

    private func runSession() throws -> SessionRecord {
        let t = SimulatedTreadmill(quirks: SimulatedTreadmill.Quirks(),
                                   speedRange: SpeedRange(minKmh: 1, maxKmh: 14, incrementKmh: 0.1), inclinationRange: nil)
        let s = SessionHarness(program: p, profile: .domyosRun100, treadmill: t)
        XCTAssertNoThrow(try s.session.start().get())
        s.run(3030, hrBPM: 140)
        let speeds: [Double] = s.h.sentCommands.compactMap { if case let .setTargetSpeed(v) = $0 { return v }; return nil }
        XCTAssertLessThanOrEqual(speeds.max() ?? 0, 14.0001, "jamais au-delà de 14 km/h")
        for (a, b) in zip(speeds, speeds.dropFirst()) where b > a { XCTAssertLessThanOrEqual(b - a, 1.0001, "palier \(a) → \(b)") }
        return try XCTUnwrap(s.finished)
    }

    /// FC synthétique : de 150 à 172 pendant un effort, puis baisse exponentielle vers 105 depuis la
    /// fin du dernier effort ; 115 avant le premier.
    private func withSyntheticHR(_ r: SessionRecord) -> SessionRecord {
        var r = r
        r.zoneSettings = HeartZoneSettings(maxHR: 193, restingHR: 52)
        let spans = r.phaseSpans ?? []
        var readings: [HeartRatePoint] = []
        var t = 0.0
        let end = r.samples.last?.t ?? 3000
        while t <= end {
            var bpm = 115
            if let sp = spans.last(where: { $0.start <= t }) {
                if sp.kind == .work {
                    bpm = 150 + Int(min(t - sp.start, 60) / 60 * 22)
                } else if let pe = spans.last(where: { $0.start < sp.start && $0.kind == .work })?.end {
                    bpm = 105 + Int((67 * exp(-(t - pe) / 50)).rounded())
                }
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
        XCTAssertNil(raw.intensityCaps, "aucune réduction : aucun plafond")
        let r = withSyntheticHR(raw)
        let blocks = BlockAnalysis.blocks(r)
        XCTAssertEqual(blocks.map(\.name), WorkoutProgram.matchSimulatorBlocks)
        XCTAssertEqual(blocks.map(\.plannedMeters).map { Int($0.rounded()) }, [1633, 1667, 1600])
        for (b, planned) in zip(blocks, [720.0, 720, 840]) {
            XCTAssertEqual(b.duration, planned, accuracy: 2, b.name)
            XCTAssertNotNil(b.meters)
            XCTAssertEqual(b.meters ?? 0, b.plannedMeters, accuracy: b.plannedMeters * 0.05, b.name)
            XCTAssertNotNil(b.avgHR)
            XCTAssertEqual(Double(b.maxHR ?? 0), 171, accuracy: 2)
            XCTAssertEqual((b.zoneSeconds ?? []).reduce(0, +), planned, accuracy: 15, "temps par zone sur le bloc")
            XCTAssertFalse(b.recoveries.isEmpty)
            XCTAssertNotNil(b.meanDrop30)
        }
        // Périodes Gardien : chacune commence 60 s après la fin d'un effort (récupération entre les deux).
        let gk = try XCTUnwrap(GoalkeeperAnalysis.summary(r))
        XCTAssertEqual(gk.periods.map(\.plannedSeconds), [120, 240, 360])
        func hr(_ s: Double) -> Int { 105 + Int((67 * exp(-s / 50)).rounded()) }
        for g in gk.periods {
            XCTAssertTrue(g.completed)
            XCTAssertEqual(g.hrAtStart ?? 0, hr(60), accuracy: 2)
            XCTAssertEqual(g.drop30 ?? 0, hr(60) - hr(90), accuracy: 2)
            XCTAssertEqual(g.drop60 ?? 0, hr(60) - hr(120), accuracy: 2)
            if g.plannedSeconds > 120 {
                XCTAssertEqual(g.drop120 ?? 0, hr(60) - hr(180), accuracy: 2)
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
