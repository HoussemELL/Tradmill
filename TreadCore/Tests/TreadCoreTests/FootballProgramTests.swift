import XCTest
@testable import TreadCore

/// Football – Energy Recovery (niveaux, vitesse d'effort) et Football – RSA (sans tapis).
final class FootballProgramTests: XCTestCase {
    private let run100 = TreadmillProfile.domyosRun100.fallbackCapabilities

    // MARK: - Energy Recovery

    func testEnergyRecoveryLevelsAndDurations() throws {
        let p = WorkoutProgram.footballEnergyRecovery
        XCTAssertEqual(p.templateID, ProgramTemplateID.footballEnergyRecovery)
        // Niveau 1 inchangé (27 min) ; niveaux 2 et 3 ajustés aux transitions : 29 min 30 et 33 min.
        XCTAssertEqual([1, 2, 3].map { p.configured(level: $0).totalDurationSeconds }, [1620, 1770, 1980])
        XCTAssertEqual([1, 2, 3].map { p.configured(level: $0).plannedRepetitions }, [4, 5, 6])
        let l2 = p.configured(level: 2)
        XCTAssertEqual(l2.schedule.map(\.phase.speedKmh), [5, 7, 9] + (0..<5).flatMap { _ in [14.0, 5.0] } + [4])
        XCTAssertEqual(l2.schedule.map(\.phase.durationSeconds), [180, 180, 240] + (0..<5).flatMap { _ in [135, 75] } + [120])
        XCTAssertEqual(p.configured(level: 3).schedule.map(\.phase.durationSeconds), [180, 180, 240] + (0..<6).flatMap { _ in [135, 75] } + [120])
        XCTAssertTrue(l2.canExtendCooldown && p.configured(level: 3).canExtendCooldown, "retour au calme de 2 min prolongeable")
        XCTAssertEqual(l2.id, p.id, "même programme, mêmes identifiants")
        XCTAssertEqual(l2.level, 2)
        XCTAssertFalse(l2.isAdvanced)
        XCTAssertTrue(p.configured(level: 3).isAdvanced, "niveau 3 : confirmation demandée")
        XCTAssertNotEqual(p.configured(level: 1).protocolSignature, p.configured(level: 2).protocolSignature)
        XCTAssertEqual(p.configured(level: 2).levelLabel, "Niveau 2 · 5 répétitions")
        XCTAssertEqual(p, p.configured(level: 1), "le programme enregistré est le niveau 1 à 14 km/h")
    }

    func testEffortSpeedIsAdjustableAndBoundedByTreadmill() {
        let p = WorkoutProgram.footballEnergyRecovery
        func effort(_ q: WorkoutProgram) -> [Double] { q.schedule.filter { $0.phase.kind == .work }.map(\.phase.speedKmh) }
        XCTAssertEqual(Set(effort(p.configured(effortSpeedKmh: 13.0))), [13.0])
        XCTAssertEqual(Set(effort(p.configured(effortSpeedKmh: 13.3))), [13.0], "arrondi au pas de 0,5")
        XCTAssertEqual(Set(effort(p.configured(effortSpeedKmh: 16, treadmillMaxKmh: 14))), [14.0], "jamais au-delà du tapis")
        XCTAssertEqual(Set(effort(p.configured(treadmillMaxKmh: 12))), [12.0], "proposée 14, tapis à 12")
        XCTAssertEqual(Set(effort(p.configured(effortSpeedKmh: 3))), [8.0], "minimum du programme")
        // Seules les phases d'effort changent.
        XCTAssertEqual(p.configured(effortSpeedKmh: 12).schedule.filter { $0.phase.kind == .recovery }.map(\.phase.speedKmh),
                       Array(repeating: 5.0, count: 4))
        XCTAssertTrue(ProgramValidator.validate(p.configured(level: 3, treadmillMaxKmh: 14), against: run100).isEmpty)
    }

    func testWatchSummaryShowsChosenLevel() {
        let s = WatchProgramSummary(WorkoutProgram.footballEnergyRecovery.configured(level: 2, effortSpeedKmh: 13))
        XCTAssertEqual(s.variantLabel, "Niveau 2 · 5 répétitions · effort 13.0 km/h")
        XCTAssertEqual(s.totalSeconds, 1770)
        XCTAssertNil(s.treadmillFree)
    }

    /// Sur un tapis type RUN100 : la vitesse d'effort est atteinte par paliers (≤ 1 km/h), jamais
    /// dépassée, et les 5 efforts du niveau 2 sont exécutés.
    func testEnergyRecoveryRunsWithSmoothTransitions() throws {
        let program = WorkoutProgram.footballEnergyRecovery.configured(level: 2, effortSpeedKmh: 14, treadmillMaxKmh: 14)
        let t = SimulatedTreadmill(quirks: SimulatedTreadmill.Quirks(),
                                   speedRange: SpeedRange(minKmh: 1, maxKmh: 14, incrementKmh: 0.1), inclinationRange: nil)
        let s = SessionHarness(program: program, profile: .domyosRun100, treadmill: t)
        XCTAssertNoThrow(try s.session.start().get())
        s.run(Double(program.totalDurationSeconds) + 30, hrBPM: 150)
        let speeds: [Double] = s.h.sentCommands.compactMap { if case let .setTargetSpeed(v) = $0 { return v }; return nil }
        XCTAssertEqual(speeds.max() ?? 0, 14, accuracy: 0.001)
        for (a, b) in zip(speeds, speeds.dropFirst()) where b > a {
            XCTAssertLessThanOrEqual(b - a, 1.0 + 0.001, "palier \(a) → \(b)")
        }
        let r = try XCTUnwrap(s.finished)
        XCTAssertEqual(r.program?.level, 2)
        let reps = try XCTUnwrap(RepetitionAnalysis.summary(r))
        XCTAssertEqual(reps.planned, 5)
        XCTAssertEqual(reps.reps.count, 5)
        XCTAssertEqual(reps.effortSpeedKmh, 14)
    }

    // MARK: - RSA (sans tapis)

    func testRSAStructure() {
        let p = WorkoutProgram.footballRSA
        XCTAssertTrue(p.isTreadmillFree)
        let sch = p.schedule
        XCTAssertEqual(sch.first?.phase.durationSeconds, 600, "échauffement 10 min")
        XCTAssertEqual(sch.filter { $0.phase.isOpenEnded }.count, 10, "2 séries × 5 accélérations")
        XCTAssertEqual(p.plannedRepetitions, 10)
        XCTAssertEqual(sch.filter { $0.phase.kind == .recovery && $0.phase.durationSeconds == 40 }.count, 8, "40 s entre les accélérations")
        XCTAssertEqual(sch.filter { $0.phase.durationSeconds == 180 }.count, 1, "3 min entre les séries")
        XCTAssertEqual(sch.last?.phase.kind, .cooldown)
        XCTAssertEqual(sch.last?.phase.durationSeconds, 300)
        // Après la 5e accélération d'une série : pas de récupération de 40 s.
        let idx5 = sch.firstIndex { $0.phase.name == "Accélération 5/5 · série 1/2" }!
        XCTAssertEqual(sch[idx5 + 1].phase.name, "Récupération entre séries")
        // Vitesses d'affichage seulement : valide sur n'importe quel tapis (aucune consigne envoyée).
        XCTAssertTrue(ProgramValidator.validate(p, against: TreadmillProfile.urtm047.fallbackCapabilities).isEmpty)
        XCTAssertEqual(WatchProgramSummary(p).treadmillFree, true)
        XCTAssertEqual(WatchProgramSummary(p).groups[1].steps[0].speedText, "à valider · au plus 15 s")
        XCTAssertEqual(WatchProgramSummary(p).groups[0].steps[0].speedText, "")
    }

    func testRSACanStartFromWatchWithoutTreadmill() {
        let p = WorkoutProgram.footballRSA
        let req = WatchStartRequest(programID: p.id, issuedAt: Date())
        let d = WatchStartPolicy.evaluate(req, now: Date(), programs: [p], treadmillReady: false, sessionActive: false,
                                          diagnosticRunning: false, capabilities: run100)
        XCTAssertEqual(d, .start(p))
        let tread = WorkoutProgram.footballEnergyRecovery
        let d2 = WatchStartPolicy.evaluate(WatchStartRequest(programID: tread.id, issuedAt: Date()), now: Date(), programs: [tread],
                                           treadmillReady: false, sessionActive: false, diagnosticRunning: false, capabilities: run100)
        XCTAssertEqual(d2, .refuse("Tapis non connecté à l'iPhone"))
    }

    /// Séance RSA : aucune commande au tapis, accélérations validées ou non, fin automatique.
    func testRSASessionSendsNoTreadmillCommand() throws {
        let s = SessionHarness(program: .footballRSA, profile: .domyosRun100)
        let before = s.h.sentCommands.count
        XCTAssertNoThrow(try s.session.start().get())
        XCTAssertEqual(s.session.status, .running, "départ immédiat, sans attendre le tapis")
        s.run(600.5, hrBPM: 130)                       // échauffement
        XCTAssertTrue(s.session.isOpenPhase)
        XCTAssertEqual(s.session.currentPhase?.phase.name, "Accélération 1/5 · série 1/2")
        let live = WatchLiveStatus.make(session: s.session, now: s.h.now, date: Date())
        XCTAssertEqual(live.treadmillFree, true)
        XCTAssertEqual(live.openPhase, true)
        XCTAssertNil(live.speedKmh)
        s.run(4, hrBPM: 165)
        XCTAssertTrue(s.session.completeOpenPhase())   // validée après 4 s
        XCTAssertEqual(s.session.currentPhase?.phase.name, "Récupération")
        XCTAssertFalse(s.session.completeOpenPhase(), "rien à valider pendant la récupération")
        XCTAssertEqual(WatchLiveStatus.make(session: s.session, now: s.h.now, date: Date()).nextOpenPhase, true)
        s.run(40, hrBPM: 140)
        XCTAssertTrue(s.session.isOpenPhase)
        s.run(16, hrBPM: 165)                          // 2e accélération non validée : 15 s puis récupération
        XCTAssertEqual(s.session.currentPhase?.phase.name, "Récupération")
        XCTAssertEqual(s.session.repetitionsDone, 1)
        // Les autres accélérations validées au bout de 4 s.
        for _ in 0..<2000 {
            if s.session.status == .finished { break }
            if s.session.isOpenPhase { s.run(4, hrBPM: 165); s.session.completeOpenPhase() } else { s.run(1, hrBPM: 130) }
        }
        XCTAssertEqual(s.session.status, .finished, "sans tapis, la séance se termine à la fin du programme")
        XCTAssertEqual(s.h.sentCommands.count, before, "aucune commande envoyée au tapis")
        let r = try XCTUnwrap(s.finished)
        XCTAssertNil(r.treadmillName)
        XCTAssertNil(r.skippedPhases, "valider une accélération n'est pas passer une phase")
        XCTAssertTrue(r.samples.allSatisfy { $0.speed == nil && $0.targetSpeed == nil })
        XCTAssertEqual(r.phaseSpans?.filter { $0.validated == true }.count, 9)
        XCTAssertEqual(r.phaseSpans?.filter { $0.validated == false }.count, 1)
        XCTAssertTrue(r.events.contains { $0.kind == .repetition && $0.detail.contains("non validée") })
        let plan = HealthWritePlan.make(record: r, inputs: .init(healthEnabled: true, watchWorkoutUsed: false, bodyMassKg: nil))
        XCTAssertEqual(plan.activityType, .hiit)
        XCTAssertFalse(plan.standard.indoor, "dehors")
        let reps = try XCTUnwrap(RepetitionAnalysis.summary(r))
        XCTAssertEqual(reps.planned, 10)
        XCTAssertEqual(reps.completed, 9)
        XCTAssertTrue(reps.openEnded)
        XCTAssertNil(ProgressAnalysis.entry(for: r), "comparée répétition par répétition, pas sur une phase fixe")
    }

    func testTreadmillEventsDoNotPauseTreadmillFreeSession() {
        let s = SessionHarness(program: .footballRSA, profile: .domyosRun100)
        _ = s.session.start()
        s.run(5, hrBPM: 120)
        s.session.handle(controllerEvent: .linkLost(wasActive: true))
        XCTAssertEqual(s.session.status, .running, "une coupure du tapis ne concerne pas une séance dehors")
        s.session.pause()
        XCTAssertNoThrow(try s.session.resume().get())
        XCTAssertEqual(s.session.status, .running)
    }

    func testProgramsRoundTripThroughJSON() throws {
        let data = try ProgramExchange.export([WorkoutProgram.footballEnergyRecovery, WorkoutProgram.footballRSA])
        let back = try ProgramExchange.importPrograms(from: data)
        XCTAssertEqual(back[0].variants, WorkoutProgram.footballEnergyRecovery.variants)
        XCTAssertEqual(back[0].configured(level: 3).totalDurationSeconds, 33 * 60)
        XCTAssertTrue(back[1].isTreadmillFree)
        XCTAssertEqual(back[1].schedule.filter { $0.phase.isOpenEnded }.count, 10)
        XCTAssertEqual(back[1].protocolSignature, WorkoutProgram.footballRSA.protocolSignature)
        XCTAssertTrue(WorkoutProgram.footballRSA.duplicated().isTreadmillFree, "une copie reste sans tapis")
    }
}

/// Bilan des répétitions : FC par effort, baisse à 30 et 60 s, comparaison.
final class RepetitionAnalysisTests: XCTestCase {
    /// Séance synthétique : efforts de `effort` s, récupérations de `recovery` s, FC qui monte
    /// pendant l'effort jusqu'à `peak` et redescend de `drop30`/`drop60` bpm.
    private func record(efforts: Int, effort: Double, recovery: Double, peak: Int, drop30: Int, drop60: Int,
                        level: Int = 1, start: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> SessionRecord {
        let program = WorkoutProgram.footballEnergyRecovery.configured(level: level)
        var r = SessionRecord(startDate: start, program: program, treadmillName: nil, profileID: nil, simulated: false)
        r.templateID = program.templateID
        var spans: [PhaseSpan] = []
        var readings: [HeartRatePoint] = []
        var t = 600.0
        let sched = program.schedule
        let workIdx = sched.filter { $0.phase.kind == .work }.map(\.index)
        for i in 0..<efforts {
            spans.append(PhaseSpan(index: workIdx[i], name: "Effort intense", kind: .work, targetSpeedKmh: 14,
                                   targetInclinePercent: 0, start: t, end: t + effort))
            for k in stride(from: 0.0, to: effort, by: 5) {
                readings.append(.init(t: t + k, bpm: peak - 20 + Int(20 * k / effort), source: .appleWatch))
            }
            let end = t + effort
            readings.append(.init(t: end, bpm: peak, source: .appleWatch))
            spans.append(PhaseSpan(index: workIdx[i] + 1, name: "Récupération", kind: .recovery, targetSpeedKmh: 5,
                                   targetInclinePercent: 0, start: end, end: end + recovery))
            readings.append(.init(t: end + 30, bpm: peak - drop30 - i, source: .appleWatch))
            if recovery >= 60 { readings.append(.init(t: end + 60, bpm: peak - drop60 - i, source: .appleWatch)) }
            t = end + recovery
        }
        r.phaseSpans = spans
        r.heartRateReadings = readings
        r.samples = [SessionSample(t: 0, active: 0, speed: nil, incline: nil, targetSpeed: nil, targetIncline: nil, hr: nil,
                                   hrSource: nil, zone: nil, distance: 0, steps: nil, phase: nil, paused: false),
                     SessionSample(t: t + 300, active: t + 300, speed: nil, incline: nil, targetSpeed: nil, targetIncline: nil,
                                   hr: nil, hrSource: nil, zone: nil, distance: 0, steps: nil, phase: nil, paused: false)]
        return r
    }

    func testDropsAt30And60Seconds() throws {
        let r = record(efforts: 4, effort: 120, recovery: 60, peak: 170, drop30: 15, drop60: 30)
        let s = try XCTUnwrap(RepetitionAnalysis.summary(r))
        XCTAssertEqual(s.reps.count, 4)
        XCTAssertEqual(s.completed, 4)
        XCTAssertEqual(s.reps[0].hrAtEnd, 170)
        XCTAssertEqual(s.reps[0].maxHR, 170)
        XCTAssertEqual(s.reps[0].drop30, 15)
        XCTAssertEqual(s.reps[0].drop60, 30)
        XCTAssertEqual(s.reps[3].drop60, 33, "la FC redescend un peu plus bas à chaque répétition dans ce jeu de test")
        XCTAssertNotNil(s.reps[0].avgHR)
        XCTAssertTrue(s.evolution?.contains("60 s") == true)
    }

    /// Récupération de 40 s (RSA) : baisse à 30 s seulement ; à 60 s, l'effort suivant a commencé.
    func testNoSixtySecondDropWhenRecoveryIsShort() throws {
        let r = record(efforts: 3, effort: 5, recovery: 40, peak: 160, drop30: 12, drop60: 25)
        let s = try XCTUnwrap(RepetitionAnalysis.summary(r))
        XCTAssertEqual(s.reps[0].drop30, 12)
        XCTAssertNil(s.reps[0].drop60)
        XCTAssertNil(s.reps[1].drop60)
        XCTAssertNotNil(s.reps[2].drop30)
        XCTAssertEqual(s.reps[1].recoverySeconds, 40, accuracy: 0.01)
    }

    func testIncompleteEffortIsNotCounted() throws {
        var r = record(efforts: 4, effort: 120, recovery: 60, peak: 170, drop30: 15, drop60: 30)
        var spans = r.phaseSpans ?? []
        spans[6].end = spans[6].start + 40   // 4e effort arrêté à 40 s sur 120
        r.phaseSpans = spans
        let s = try XCTUnwrap(RepetitionAnalysis.summary(r))
        XCTAssertEqual(s.completed, 3)
        XCTAssertFalse(s.reps[3].completed)
    }

    func testHistoryComparesSameProgramAndLevelOnly() throws {
        let d0 = Date(timeIntervalSince1970: 1_800_000_000)
        let old1 = record(efforts: 4, effort: 120, recovery: 60, peak: 172, drop30: 12, drop60: 24, level: 1, start: d0)
        let old2 = record(efforts: 4, effort: 120, recovery: 60, peak: 172, drop30: 12, drop60: 26, level: 1, start: d0 + 86_400)
        let otherLevel = record(efforts: 5, effort: 120, recovery: 60, peak: 175, drop30: 10, drop60: 20, level: 2, start: d0 + 2 * 86_400)
        let current = record(efforts: 4, effort: 120, recovery: 60, peak: 170, drop30: 15, drop60: 30, level: 1, start: d0 + 3 * 86_400)
        let h = RepetitionAnalysis.history(for: current, in: [old1, old2, otherLevel, current])
        XCTAssertEqual(h.map(\.id), [old1.id, old2.id, current.id], "niveau 2 exclu ; séance courante en dernier")
        XCTAssertTrue(h.last?.isCurrent == true)
        let text = try XCTUnwrap(RepetitionAnalysis.comparison(h))
        XCTAssertTrue(text.contains("60 s"), text)
        XCTAssertTrue(text.contains("plus vite"), text)
        XCTAssertNil(RepetitionAnalysis.comparison(RepetitionAnalysis.history(for: old1, in: [old1])), "première séance")
    }

    func testNoSummaryWithoutEffortPhases() {
        let r = SessionRecord(startDate: Date(), program: .cardioBaseline, treadmillName: nil, profileID: nil, simulated: false)
        XCTAssertNil(RepetitionAnalysis.summary(r))
    }
}
