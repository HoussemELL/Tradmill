import XCTest
@testable import TreadCore

/// Football – Match Simulator 48 (remplace le 50 en révision 13) : séquence fournie à l'identique,
/// efforts de 75 s tenant compte des transitions du RUN100, distance et temps à la vitesse cible
/// prévus, réduction durable de l'intensité, retour au calme prolongeable, bilan par bloc et par
/// période Gardien.
final class MatchSimulatorTests: XCTestCase {
    private let p = WorkoutProgram.footballMatchSimulator48
    private let run100 = TreadmillProfile.domyosRun100.fallbackCapabilities

    /// Séquence fournie (durée s, km/h) : échauffement, trois blocs, retour au calme.
    private let spec: [[(Int, Double)]] = [
        [(120, 4), (180, 6), (180, 8)],
        [(120, 7.5), (75, 12), (60, 7), (60, 4.5), (75, 14), (120, 4), (75, 14), (60, 7), (120, 5.5)],
        [(120, 7.5), (60, 4.5), (75, 14), (60, 7), (120, 5.5), (75, 14), (60, 7), (120, 4), (75, 14), (60, 7)],
        [(60, 4.5), (120, 7.5), (120, 5.5), (75, 14), (60, 7), (120, 4), (75, 14), (60, 7)],
        [(120, 4)],
    ]
    private func key(_ l: [(Int, Double)]) -> [String] { l.map { "\($0.0)@\($0.1)" } }

    func testExactSequence() {
        XCTAssertEqual(p.schedule.map { "\($0.phase.durationSeconds)@\($0.phase.speedKmh)" }, key(spec.flatMap { $0 }))
        for (i, name) in WorkoutProgram.matchSimulatorBlocks.enumerated() {
            let phases = p.schedule.filter { $0.repetition?.blockName == name }
            XCTAssertEqual(phases.map { "\($0.phase.durationSeconds)@\($0.phase.speedKmh)" }, key(spec[i + 1]), name)
        }
        XCTAssertEqual(WorkoutProgram.matchSimulatorBlocks.map { n in p.schedule.filter { $0.repetition?.blockName == n }.reduce(0) { $0 + $1.phase.durationSeconds } },
                       [765, 825, 690], "12 min 45, 13 min 45, 11 min 30")
        XCTAssertEqual(p.schedule.prefix(3).map(\.phase.kind), [.warmup, .warmup, .warmup])
        XCTAssertEqual(p.schedule.last?.phase.kind, .cooldown)
        XCTAssertEqual(p.schedule.filter { $0.phase.kind == .work }.map(\.phase.speedKmh), [12] + Array(repeating: 14, count: 7))
        // Pas de longue marche continue : aucune phase à 4–4,5 km/h de plus de 2 min hors échauffement.
        XCTAssertTrue(p.schedule.dropFirst(3).allSatisfy { $0.phase.speedKmh > 4.5 || $0.phase.durationSeconds <= 120 })
    }

    /// Vérification finale demandée.
    func testFinalTotals() {
        let s = p.schedule
        func seconds(_ f: (ProgramPhase) -> Bool) -> Int { s.filter { f($0.phase) }.reduce(0) { $0 + $1.phase.durationSeconds } }
        XCTAssertEqual(p.totalDurationSeconds, 2880)
        XCTAssertEqual(ProgramDistance.naiveMeters(p), 6000, accuracy: 0.001, "6 000 m théoriques hors transitions")
        XCTAssertEqual(ProgramDistance.naiveMeters(p) / 2880 * 3.6, 7.5, accuracy: 0.0001, "7,5 km/h de moyenne")
        XCTAssertEqual(seconds { $0.kind == .work }, 600, "efforts rapides")
        XCTAssertEqual(seconds { $0.speedKmh == 14 }, 525)
        XCTAssertEqual(seconds { $0.isGoalkeeper }, 360)
        XCTAssertEqual(seconds { $0.kind == .cooldown }, 120)
        XCTAssertEqual(p.maxSpeedKmh, 14)
        XCTAssertTrue(ProgramValidator.validate(p, against: run100).isEmpty)
        XCTAssertTrue(p.isLocked)
        XCTAssertEqual(p.protocolVersion, 1)
        XCTAssertNil(p.variants, "une seule version")
        XCTAssertFalse(p.hasAutoSpeed, "jamais d'accélération automatique")
        XCTAssertTrue(p.keepsReducedIntensity)
        XCTAssertTrue(p.canExtendCooldown)
        XCTAssertEqual(p.protocolSignature, WorkoutProgram.footballMatchSimulator48.protocolSignature, "séquence figée")
        XCTAssertNotEqual(p.protocolSignature, WorkoutProgram.footballMatchSimulator50.protocolSignature)
    }

    /// Prévision avec transitions : distance et temps à chaque vitesse cible.
    func testForecastWithTransitions() {
        let e = ProgramDistance.estimate(p)
        XCTAssertEqual(e.meters, 5954, accuracy: 5, "distance prévue, jamais compensée")
        XCTAssertEqual(e.plannedSeconds[14], 525)
        XCTAssertEqual(e.secondsAtTarget[14] ?? 0, 422, accuracy: 3, "≈ 60 s à 14 km/h par effort de 75 s")
        XCTAssertEqual(e.secondsAtTarget[12] ?? 0, 68, accuracy: 2)
        XCTAssertEqual(e.secondsAtTarget[7] ?? 0, 353, accuracy: 3)
        XCTAssertEqual(e.secondsAtTarget[4] ?? 0, 571, accuracy: 3)
        for ph in e.phases where p.schedule[ph.index].phase.speedKmh == 14 {
            XCTAssertEqual(ph.atTargetSeconds, 60, accuracy: 2.5, "effort \(ph.index)")
            XCTAssertEqual(ph.transitionSeconds + ph.atTargetSeconds, 75, accuracy: 0.001)
        }
        XCTAssertEqual(e.secondsAtTarget.values.reduce(0, +) + e.phases.map(\.transitionSeconds).reduce(0, +), 2880, accuracy: 0.01)
    }

    func testGoalkeeperPeriods() {
        let gk = p.schedule.filter { $0.phase.isGoalkeeper }
        XCTAssertEqual(gk.map(\.phase.durationSeconds), [120, 120, 120])
        XCTAssertTrue(gk.allSatisfy { $0.phase.speedKmh == 4 })
        XCTAssertEqual(gk.map(\.start), [870, 1815, 2505], "14:30, 30:15, 41:45")
        XCTAssertEqual(gk.compactMap { $0.repetition?.blockName }, WorkoutProgram.matchSimulatorBlocks, "une période par bloc")
        XCTAssertEqual(gk.map(\.displayName), ["Gardien · 1/3", "Gardien · 2/3", "Gardien · 3/3"])
        for g in gk { XCTAssertEqual(p.schedule[g.index + 1].phase.speedKmh, 14, "effort rapide après chaque période Gardien") }
    }

    func testDistanceModelMatchesMeasuredSessions() {
        // Football – Energy Recovery niveau 1 des 22 et 24/12 : 3 730 m mesurés par le tapis, et
        // ≈ 433 s annoncées à 14 km/h le 24/12 (106 à 114 s par effort de 120 s).
        let e = ProgramDistance.estimate(.footballEnergyRecovery)
        XCTAssertEqual(e.meters, 3730, accuracy: 20)
        XCTAssertEqual(e.secondsAtTarget[14] ?? 0, 433, accuracy: 3)
        XCTAssertEqual(ProgramDistance.naiveMeters(.footballEnergyRecovery), 3733.3, accuracy: 0.5)
    }

    /// Révision 13 : Match Simulator 50 retiré, Match Simulator 48 ajouté, Energy Recovery mis à jour
    /// (niveaux 2 et 3) ; aucun autre programme réécrit.
    func testRevision13() {
        let mine = WorkoutProgram(name: "12 min rapide", items: [.phase(.init(name: "Course", durationSeconds: 720, speedKmh: 10))])
        var oldER = WorkoutProgram.footballEnergyRecovery
        oldER.variants = ProgramVariants(levels: [.init(level: 1, repeatCount: 4), .init(level: 2, repeatCount: 5),
                                                  .init(level: 3, repeatCount: 6, advanced: true)],
                                         defaultLevel: 1, blockName: "Répétitions", workSpeed: oldER.variants?.workSpeed)
        let installed = [WorkoutProgram.zone2Auto, .cardioBaseline, oldER, .footballRSA, .footballMatchSimulator50, mine]
        let fifty = installed[4]
        let plan = TemplateLibrary.plan(installed: installed, seededIDs: installed.compactMap(\.templateID), installedRevision: 12)
        XCTAssertEqual(plan.revision, 13)
        XCTAssertEqual(plan.addedNames, ["Football – Match Simulator 48"])
        XCTAssertEqual(plan.removals, [fifty.id], "seul Match Simulator 50 est retiré")
        XCTAssertEqual(Set(plan.upserts.compactMap(\.templateID)),
                       [ProgramTemplateID.footballMatchSimulator48, ProgramTemplateID.footballEnergyRecovery])
        XCTAssertFalse(plan.upserts.contains { [ProgramTemplateID.zone2Auto, ProgramTemplateID.cardioBaseline, ProgramTemplateID.footballRSA].contains($0.templateID ?? "") })
        XCTAssertFalse(plan.upserts.contains { $0.id == mine.id }, "« 12 min rapide » intact")
        let again = TemplateLibrary.plan(installed: installed.filter { $0.id != fifty.id }, seededIDs: plan.seededIDs, installedRevision: 13)
        XCTAssertTrue(again.removals.isEmpty)
        XCTAssertFalse(again.upserts.contains { $0.templateID == ProgramTemplateID.footballMatchSimulator50 })
        XCTAssertFalse(WorkoutProgram.templates.contains { $0.templateID == ProgramTemplateID.footballMatchSimulator50 })
    }

    /// Niveau 1 d'Energy Recovery strictement inchangé (même empreinte que les séances des 22 et 24/12).
    func testEnergyRecoveryLevel1Unchanged() {
        let l1 = WorkoutProgram.footballEnergyRecovery.configured(level: 1)
        XCTAssertEqual(l1.protocolSignature, "7b4ea75272700d81")
        XCTAssertEqual(l1.totalDurationSeconds, 1620)
        XCTAssertFalse(l1.canExtendCooldown)
        XCTAssertEqual(l1.schedule.last?.phase.durationSeconds, 300)
        // Niveaux 2 et 3 : ≈ 2 min à la vitesse d'effort et ≈ 1 min à 5 km/h, transitions comprises.
        for lvl in [2, 3] {
            let q = WorkoutProgram.footballEnergyRecovery.configured(level: lvl)
            let e = ProgramDistance.estimate(q)
            for ph in e.phases.dropFirst(4) where q.schedule[ph.index].phase.kind == .work {
                XCTAssertEqual(ph.atTargetSeconds, 120, accuracy: 2, "niveau \(lvl)")
            }
            for ph in e.phases where q.schedule[ph.index].phase.kind == .recovery {
                XCTAssertEqual(ph.atTargetSeconds, 60, accuracy: 2, "niveau \(lvl)")
            }
            XCTAssertNotEqual(q.protocolSignature, l1.protocolSignature)
        }
    }

    func testPastSessionsStillAnalysed() throws {
        for old in [WorkoutProgram.footballMatchSimulator60, .footballMatchSimulator50] {
            var r = SessionRecord(startDate: Date(), program: old, treadmillName: nil, profileID: nil, simulated: false)
            r.phaseSpans = old.schedule.map { PhaseSpan(index: $0.index, name: $0.phase.name, kind: $0.phase.kind,
                                                       targetSpeedKmh: $0.phase.speedKmh, targetInclinePercent: 0,
                                                       start: Double($0.start), end: Double($0.end)) }
            let back = try JSONDecoder().decode(SessionRecord.self, from: JSONEncoder().encode(r))
            XCTAssertEqual(back.program?.name, old.name)
            XCTAssertEqual(BlockAnalysis.blocks(back).map(\.name), WorkoutProgram.matchSimulatorBlocks)
            XCTAssertEqual(GoalkeeperAnalysis.summary(back)?.periods.count, 3)
        }
    }

    func testWatchShowsBlockNames() {
        let s = WatchProgramSummary(p)
        XCTAssertEqual(s.groups.filter(\.isBlock).map(\.title), WorkoutProgram.matchSimulatorBlocks)
        XCTAssertEqual(WatchProgramSummary(.footballEnergyRecovery).groups.first { $0.isBlock }?.title, "Répéter 4 ×")
    }

    // MARK: - Séance simulée

    private func harness(_ program: WorkoutProgram) -> SessionHarness {
        let t = SimulatedTreadmill(quirks: SimulatedTreadmill.Quirks(),
                                   speedRange: SpeedRange(minKmh: 1, maxKmh: 14, incrementKmh: 0.1), inclinationRange: nil)
        return SessionHarness(program: program, profile: .domyosRun100, treadmill: t)
    }

    /// Avance jusqu'à la phase `index`, puis de `seconds`.
    private func advance(_ s: SessionHarness, to index: Int, plus seconds: Double = 20) {
        var n = 0
        while (s.session.engine.currentPhase?.index ?? -1) < index && n < 40_000 {
            s.run(1, hrBPM: 140)
            n += 1
        }
        s.run(seconds, hrBPM: 140)
    }

    // Phases : 7, 9 = efforts à 14 du bloc 1 (8 = Gardien) ; 10 = récupération à 7 ; 12 = course à 7,5 ;
    // 14, 17, 20 = efforts du bloc 2 ; 30 = retour au calme.

    func testReductionDuringEffortIsKeptUntilRestored() throws {
        let s = harness(p)
        XCTAssertNoThrow(try s.session.start().get())
        advance(s, to: 7)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
        XCTAssertNoThrow(try s.session.setManualSpeed(11).get())
        XCTAssertEqual(s.session.intensityCapKmh, 11)
        advance(s, to: 8)
        XCTAssertEqual(s.session.effectiveTargets.speed, 4, "Gardien inchangé")
        advance(s, to: 9)
        XCTAssertEqual(s.session.effectiveTargets.speed, 11, "effort suivant plafonné, sans remonter seul")
        advance(s, to: 10)
        XCTAssertEqual(s.session.effectiveTargets.speed, 7)
        advance(s, to: 12)
        XCTAssertEqual(s.session.effectiveTargets.speed, 7.5)
        advance(s, to: 14)
        XCTAssertEqual(s.session.effectiveTargets.speed, 11)
        s.session.restoreIntensity()
        XCTAssertNil(s.session.intensityCapKmh)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
        advance(s, to: 17)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
        let speeds: [Double] = s.h.sentCommands.compactMap { if case let .setTargetSpeed(v) = $0 { return v }; return nil }
        for (a, b) in zip(speeds, speeds.dropFirst()) where b > a { XCTAssertLessThanOrEqual(b - a, 1.0001, "transitions progressives : \(a) → \(b)") }
        XCTAssertEqual(s.session.record.intensityCaps?.map(\.kmh), [11, nil])
        XCTAssertEqual(s.session.record.lowestIntensityCap, 11)
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let back = try d.decode(RythmeSessionExport.self, from: RythmeSessionExport.json([s.session.record]))
        XCTAssertEqual(back.intensityCaps?.map(\.kmh), [11, nil])
    }

    func testRaisingBackDuringEffortLiftsTheCap() {
        let s = harness(p)
        XCTAssertNoThrow(try s.session.start().get())
        advance(s, to: 7)
        XCTAssertNoThrow(try s.session.setManualSpeed(12).get())
        XCTAssertEqual(s.session.intensityCapKmh, 12)
        advance(s, to: 9)
        XCTAssertNoThrow(try s.session.setManualSpeed(14).get())
        XCTAssertNil(s.session.intensityCapKmh, "remonter soi-même à la vitesse prévue vaut accord")
        advance(s, to: 14)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
    }

    func testReductionOutsideEffortsOrOtherProgramsIsTemporary() {
        let s = harness(p)
        XCTAssertNoThrow(try s.session.start().get())
        advance(s, to: 10)
        XCTAssertNoThrow(try s.session.setManualSpeed(5).get())
        XCTAssertNil(s.session.intensityCapKmh)
        advance(s, to: 14)
        XCTAssertEqual(s.session.effectiveTargets.speed, 14)
        let e = harness(.footballEnergyRecovery)
        XCTAssertNoThrow(try e.session.start().get())
        advance(e, to: 3)
        XCTAssertNoThrow(try e.session.setManualSpeed(12).get())
        XCTAssertNil(e.session.intensityCapKmh, "Energy Recovery : consigne manuelle jusqu'à la phase suivante")
    }

    func testCooldownCanBeExtendedUntilStop() throws {
        let s = harness(p)
        XCTAssertNoThrow(try s.session.start().get())
        XCTAssertFalse(s.session.canExtendCooldown, "seulement pendant le retour au calme")
        advance(s, to: 30)
        XCTAssertTrue(s.session.canExtendCooldown)
        s.session.extendCooldown()
        XCTAssertFalse(s.session.canExtendCooldown)
        s.run(240, hrBPM: 110)
        XCTAssertNil(s.finished, "le programme est fini mais le retour au calme continue")
        XCTAssertNotEqual(s.session.status, .finished)
        let speeds: [Double] = s.h.sentCommands.compactMap { if case let .setTargetSpeed(v) = $0 { return v }; return nil }
        XCTAssertEqual(speeds.last, 4, "même vitesse, aucune accélération")
        s.session.stop()
        s.run(30, hrBPM: 105)
        let r = try XCTUnwrap(s.finished)
        XCTAssertEqual(r.cooldownExtended, true)
        XCTAssertTrue(r.events.contains { $0.detail.hasPrefix("Retour au calme prolongé") })
        XCTAssertGreaterThan(r.activeSeconds, 2880 + 120, "temps prolongé compté dans le temps actif")
        XCTAssertEqual(r.cooldownExtensionSeconds ?? 0, r.activeSeconds - 2880, accuracy: 1)
        // Sans prolongation : arrêt à la fin du programme, comme avant.
        let n = harness(p)
        XCTAssertNoThrow(try n.session.start().get())
        n.run(2880 + 40, hrBPM: 120)
        XCTAssertEqual(n.finished?.cooldownExtended, nil)
        XCTAssertNotNil(n.finished)
        // Energy Recovery niveau 1 : retour au calme non prolongeable (fonctionnement inchangé).
        let e = harness(.footballEnergyRecovery)
        XCTAssertNoThrow(try e.session.start().get())
        advance(e, to: 11)
        XCTAssertEqual(e.session.engine.currentPhase?.phase.kind, .cooldown)
        XCTAssertFalse(e.session.canExtendCooldown)
    }

    func testWatchStatusCarriesCapAndCooldown() throws {
        var st = WatchLiveStatus(state: .running, stateLabel: "", programName: nil, activeSeconds: 0, speedKmh: nil,
                                 inclinePercent: nil, targetSpeedKmh: 0, targetInclinePercent: 0, phaseName: nil,
                                 phaseIndex: nil, phaseCount: 0, phaseRemaining: nil, programRemaining: nil,
                                 nextPhaseName: nil, zoneBounds: [], zoneSeconds: [], targetZone: nil,
                                 phoneHeartRate: nil, phoneHeartRateSource: nil, phoneZone: nil, autopilotStatus: nil,
                                 autopilotManual: false, sentAt: Date())
        st = st.withIntensityCap(11).withCooldown(canExtend: true, extended: false)
        let back = try JSONDecoder().decode(WatchLiveStatus.self, from: JSONEncoder().encode(st))
        XCTAssertEqual(back.intensityCapKmh, 11)
        XCTAssertEqual(back.canExtendCooldown, true)
        XCTAssertNil(back.cooldownExtended)
        XCTAssertEqual(WatchControl.maxAge(for: .restoreIntensity), 8)
        XCTAssertEqual(WatchControl.maxAge(for: .extendCooldown), 15)
    }

    // MARK: - Séance complète et bilan

    private func runSession() throws -> SessionRecord {
        let s = harness(p)
        XCTAssertNoThrow(try s.session.start().get())
        s.run(2880 + 30, hrBPM: 140)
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
        let end = r.samples.last?.t ?? 2880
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

    func testFullSessionTransitionsAndSummaries() throws {
        let raw = try runSession()
        XCTAssertNil(ProgressAnalysis.entry(for: raw))
        // Transitions : durée programmée, transition, temps à la vitesse cible annoncée.
        let efforts = TransitionAnalysis.efforts(raw)
        XCTAssertEqual(efforts.count, 8)
        for e in efforts {
            XCTAssertEqual(e.effort.plannedSeconds, 75)
            let tr = try XCTUnwrap(e.effort.transitionSeconds, "vitesse cible atteinte")
            XCTAssertGreaterThan(tr, 5, "le chrono démarre avant la vitesse cible")
            XCTAssertLessThan(tr, 25, "paliers de 1 km/h (tapis simulé un peu plus lent que le RUN100)")
            XCTAssertEqual(tr + e.effort.atTargetSeconds, e.effort.elapsedSeconds, accuracy: 3)
            XCTAssertNotNil(e.recovery)
            XCTAssertNotNil(e.recovery?.transitionSeconds)
        }
        let r = withSyntheticHR(raw)
        let blocks = BlockAnalysis.blocks(r)
        XCTAssertEqual(blocks.map(\.name), WorkoutProgram.matchSimulatorBlocks)
        XCTAssertEqual(blocks.map(\.plannedMeters).map { Int($0.rounded()) }, [1708, 1867, 1458])
        for (b, planned) in zip(blocks, [765.0, 825, 690]) {
            XCTAssertEqual(b.duration, planned, accuracy: 2, b.name)
            XCTAssertEqual(b.meters ?? 0, b.plannedMeters, accuracy: b.plannedMeters * 0.05, b.name)
            XCTAssertNotNil(b.avgHR)
            XCTAssertEqual(Double(b.maxHR ?? 0), 171, accuracy: 2)
            XCTAssertEqual((b.zoneSeconds ?? []).reduce(0, +), planned, accuracy: 15)
            XCTAssertFalse(b.recoveries.isEmpty)
        }
        let gk = try XCTUnwrap(GoalkeeperAnalysis.summary(r))
        XCTAssertEqual(gk.periods.map(\.plannedSeconds), [120, 120, 120])
        func hr(_ s: Double) -> Int { 105 + Int((67 * exp(-s / 50)).rounded()) }
        // Gardien 1 juste après un effort ; Gardien 2 et 3 après une minute de récupération active.
        for (g, offset) in zip(gk.periods, [0.0, 60, 60]) {
            XCTAssertTrue(g.completed)
            XCTAssertEqual(g.hrAtStart ?? 0, hr(offset), accuracy: 3)
            XCTAssertEqual(g.drop60 ?? 0, hr(offset) - hr(offset + 60), accuracy: 3)
            XCTAssertNil(g.drop120, "périodes de 2 min")
        }
        XCTAssertNotNil(gk.evolution)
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
