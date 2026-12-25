import Foundation

/// Programmes prédéfinis. Vitesses en km/h ; **tous à plat (0 %)** depuis la révision 7 :
/// le tapis (Domyos Compact RUN100) ne pilote pas son inclinaison.
/// Ils restent modifiables (sauf Cardio Baseline, verrouillé pour garder des tests comparables,
/// déverrouillable explicitement).
public enum ProgramTemplateID {
    public static let cardioBaseline = "foulee.cardio-baseline"
    public static let zone2Endurance = "foulee.zone2-endurance"
    public static let intervalRun911 = "foulee.interval-run-9-11"
    public static let hiitRun11 = "foulee.hiit-run-11"
    public static let inclineWalk = "foulee.incline-walk"
    public static let postMealWalk = "foulee.post-meal-walk"
    public static let zone2Auto = "foulee.zone2-auto"
    public static let footballEndurance1 = "foulee.football-endurance-1"
    public static let footballEndurance2 = "foulee.football-endurance-2"
    public static let footballEndurance3 = "foulee.football-endurance-3"
    public static let footballEnergyRecovery = "foulee.football-energy-recovery"
    public static let footballRSA = "foulee.football-rsa"
    public static let footballMatchSimulator60 = "foulee.football-match-simulator-60"
    public static let footballMatchSimulator50 = "foulee.football-match-simulator-50"
    public static let footballMatchSimulator48 = "foulee.football-match-simulator-48"

    /// Retiré du catalogue en révision 13 (remplacé par Match Simulator 48).
    public static let retiredInRevision13: Set<String> = [footballMatchSimulator50]

    /// Retiré du catalogue en révision 12 (remplacé par Match Simulator 50) : retiré des installations
    /// existantes, jamais réinstallé ; les séances passées gardent leur copie du programme.
    public static let retiredInRevision12: Set<String> = [footballMatchSimulator60]

    /// Programmes prédéfinis retirés du catalogue en révision 10 : retirés des installations
    /// existantes (l'historique garde sa copie de chaque programme), jamais réinstallés.
    public static let retiredInRevision10: Set<String> = [
        zone2Endurance, intervalRun911, hiitRun11, inclineWalk, postMealWalk,
        footballEndurance1, footballEndurance2, footballEndurance3,
    ]
}

public extension WorkoutProgram {
    /// Révision de la bibliothèque. À chaque hausse, l'app met à jour les programmes prédéfinis
    /// déjà installés (même identifiant) et ajoute les nouveaux.
    /// 2 : inclinaison minimale 1 % partout, Football Endurance (3 niveaux), HIIT avancé.
    /// 3 : retrait des anciens programmes de la première version, s'ils n'ont pas été modifiés.
    /// 4 : tous les programmes prédéfinis verrouillés (comparables au fil des séances).
    /// 5 : Zone 2 Auto v3 — plafond 8,5 km/h, pilotage centré sur la zone (paliers selon l'écart,
    ///     tendance de la FC anticipée), départ à la vitesse apprise.
    /// 6 : Zone 2 Endurance v3 — bloc de 20 min à 7 km/h (valeur de départ, ajustée à la main).
    /// 7 : passage au Domyos Compact RUN100 (sans inclinaison pilotable) — tous les programmes à
    ///     plat, chacun dans une nouvelle version (identifiants conservés, séries de comparaison
    ///     distinctes) ; Incline Walk devient Brisk Walk (bloc principal 6 km/h à plat).
    /// 8 : Zone 2 Auto v5 — plafond de sécurité 9 km/h (au lieu de 8,5) : à plat sur le RUN100, la
    ///     zone 2 est tenue vers 8,5 km/h (séance du 20/11), il faut de la marge pour progresser.
    /// 9 : Zone 2 Endurance v5 — bloc de 20 min en 10 min à 8,5 km/h puis 10 min à 8,0 km/h : à 7 km/h,
    ///     la FC restait en zone 1 (séance du 29/11, moyenne 125) ; 8,5 pour entrer en zone 2, 8,0
    ///     ensuite pour compenser la dérive de la FC (Zone 2 Auto du 01/12 : 9 → 8,2 km/h en fin de bloc).
    /// 10 : catalogue réduit à Zone 2 Auto, Cardio Baseline, Football – Energy Recovery (niveaux 1 à 3,
    ///     vitesse d'effort réglable) et Football – RSA (dehors, sans tapis). Les autres programmes
    ///     prédéfinis et les programmes personnels nommés dans `retiredProgramNames` sont retirés ;
    ///     les programmes personnels restants (ex. « 12 min rapide ») sont conservés.
    /// 11 : ajout de Football – Match Simulator 60 (foot à 5, périodes « Gardien ») ; aucun autre
    ///     programme ne change.
    /// 12 : Football – Match Simulator 60 remplacé par Football – Match Simulator 50 (50 min, 6 000 m,
    ///     plus intense) ; aucun autre programme ne change.
    /// 13 : Match Simulator 50 remplacé par Match Simulator 48 (efforts de 75 s tenant compte des
    ///     transitions) ; Energy Recovery niveaux 2 et 3 ajustés aux transitions (niveau 1 inchangé).
    static let templatesRevision = 13

    /// Programmes personnels (sans `templateID`) retirés en révision 10, par nom exact.
    static let retiredProgramNames: Set<String> = [
        "HIIT perso", "Marche active 30 min", "Intervalles marche/course", "Collines",
        "Zone 2 Endurance", "Interval Run 9/11", "HIIT Run 11", "Brisk Walk", "Incline Walk", "Post-Meal Walk",
        "Football Endurance · Niveau 1", "Football Endurance · Niveau 2", "Football Endurance · Niveau 3",
    ]

    /// Programmes installés par la toute première version (avant les identifiants de modèle),
    /// remplacés par la bibliothèque actuelle. Retirés seulement s'ils sont restés intacts.
    static var legacyTemplates: [WorkoutProgram] {
        [
            WorkoutProgram(name: "Marche active 30 min", items: [
                .phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: 300, speedKmh: 3.5, inclinePercent: 0, targetZone: 1)),
                .phase(.init(name: "Marche", kind: .steady, durationSeconds: 600, speedKmh: 5.0, inclinePercent: 1, targetZone: 2)),
                .phase(.init(name: "Côte", kind: .work, durationSeconds: 600, speedKmh: 5.0, inclinePercent: 4, targetZone: 3)),
                .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: 300, speedKmh: 3.5, inclinePercent: 0, targetZone: 1)),
            ]),
            WorkoutProgram(name: "Intervalles marche/course", items: [
                .phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: 300, speedKmh: 4.5, targetZone: 2)),
                .block(.init(name: "Intervalles", repeatCount: 6, phases: [
                    .init(name: "Course", kind: .work, durationSeconds: 60, speedKmh: 8.5, targetZone: 4),
                    .init(name: "Marche", kind: .recovery, durationSeconds: 120, speedKmh: 5.0, targetZone: 2),
                ])),
                .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: 300, speedKmh: 4.0, targetZone: 1)),
            ]),
            WorkoutProgram(name: "Collines", items: [
                .phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: 300, speedKmh: 4.0)),
                .block(.init(name: "Montées", repeatCount: 3, phases: [
                    .init(name: "Montée", kind: .work, durationSeconds: 180, speedKmh: 5.0, inclinePercent: 6, targetZone: 3),
                    .init(name: "Plat", kind: .recovery, durationSeconds: 120, speedKmh: 5.0, inclinePercent: 1, targetZone: 2),
                ])),
                .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: 300, speedKmh: 3.5)),
            ]),
        ]
    }

    /// Inclinaison de tous les programmes prédéfinis (à plat).
    static let templateIncline = 0.0

    /// Catalogue (ordre d'affichage) : endurance, puis préparation football.
    static var templates: [WorkoutProgram] {
        [zone2Auto, cardioBaseline, footballEnergyRecovery, footballRSA, footballMatchSimulator48]
    }

    /// Anciens programmes prédéfinis, retirés du catalogue (révision 10) : définitions gardées pour
    /// relire l'historique et pour les tests, jamais installées.
    static var retiredTemplates: [WorkoutProgram] {
        [zone2Endurance, intervalRun911, footballEndurance1, footballEndurance2, footballEndurance3,
         hiitRun11, inclineWalk, postMealWalk, footballMatchSimulator60, footballMatchSimulator50]
    }

    static func template(id: String) -> WorkoutProgram? {
        templates.first { $0.templateID == id }
    }

    private static func min(_ m: Int) -> Int { m * 60 }
    private static let flat = templateIncline

    static var cardioBaseline: WorkoutProgram {
        WorkoutProgram(name: "Cardio Baseline", notes: """
            Test de référence (30 min, à plat) : FC à effort identique au fil des semaines, une fois toutes les \
            deux semaines à la place de Zone 2. Protocole strictement identique, aucun ajustement automatique ; \
            toute modification pendant la séance la rend non comparable. Les tests des anciens protocoles \
            (UREVO à 0 % puis à 1 %) forment des séries distinctes.
            """, items: [
                .phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: min(5), speedKmh: 4.0, inclinePercent: flat)),
                .phase(.init(name: "Allure de référence", kind: .steady, durationSeconds: min(20), speedKmh: 6.0, inclinePercent: flat)),
                .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 3.8, inclinePercent: flat)),
            ], templateID: ProgramTemplateID.cardioBaseline, locked: true, protocolVersion: 3)
    }

    static var zone2Endurance: WorkoutProgram {
        WorkoutProgram(name: "Zone 2 Endurance", notes: """
            Endurance aérobie (35 min, à plat). Bloc de 20 min : 10 min à 8,5 km/h pour entrer en zone 2, puis \
            10 min à 8,0 km/h pour compenser la montée de la FC au fil du temps. Vitesses fixes, à ajuster \
            vous-même (boutons +/−) selon votre FC et votre ressenti ; la FC ne pilote pas le tapis dans ce \
            programme (pour un pilotage automatique : Zone 2 Auto).
            """, items: [
                .phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: min(5), speedKmh: 4.0, inclinePercent: flat, targetZone: 1)),
                .phase(.init(name: "Montée en allure", kind: .steady, durationSeconds: min(5), speedKmh: 5.5, inclinePercent: flat, targetZone: 1)),
                .phase(.init(name: "Zone 2 — entrée", kind: .steady, durationSeconds: min(10), speedKmh: 8.5, inclinePercent: flat, targetZone: 2)),
                .phase(.init(name: "Zone 2 — maintien", kind: .steady, durationSeconds: min(10), speedKmh: 8.0, inclinePercent: flat, targetZone: 2)),
                .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 3.8, inclinePercent: flat, targetZone: 1)),
            ], templateID: ProgramTemplateID.zone2Endurance, locked: true, protocolVersion: 5)
    }

    static var intervalRun911: WorkoutProgram {
        WorkoutProgram(name: "Interval Run 9/11", notes: "Fractionné principal, fondé sur vos essais réels (30 min, à plat).", items: [
            .phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: min(3), speedKmh: 4.0, inclinePercent: flat)),
            .phase(.init(name: "Marche rapide", kind: .warmup, durationSeconds: min(3), speedKmh: 5.0, inclinePercent: flat)),
            .phase(.init(name: "Footing", kind: .steady, durationSeconds: min(2), speedKmh: 6.0, inclinePercent: flat)),
            .block(.init(name: "Intervalles 9 km/h", repeatCount: 6, phases: [
                .init(name: "Course 9", kind: .work, durationSeconds: min(1), speedKmh: 9.0, inclinePercent: flat, targetZone: 4),
                .init(name: "Récupération", kind: .recovery, durationSeconds: min(1), speedKmh: 5.0, inclinePercent: flat),
            ])),
            .phase(.init(name: "Course 11", kind: .work, durationSeconds: min(2), speedKmh: 11.0, inclinePercent: flat, targetZone: 5)),
            .phase(.init(name: "Marche", kind: .recovery, durationSeconds: min(3), speedKmh: 4.0, inclinePercent: flat)),
            .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 3.8, inclinePercent: flat)),
        ], templateID: ProgramTemplateID.intervalRun911, locked: true, protocolVersion: 3)
    }

    static var hiitRun11: WorkoutProgram {
        WorkoutProgram(name: "HIIT Run 11", notes: """
            Avancé — à débloquer après validation (35 min, à plat). Jamais proposé automatiquement comme progression ; \
            le lancement demande une confirmation.
            """, items: [
                .phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: min(4), speedKmh: 4.0, inclinePercent: flat)),
                .phase(.init(name: "Marche rapide", kind: .warmup, durationSeconds: min(4), speedKmh: 5.5, inclinePercent: flat)),
                .phase(.init(name: "Footing", kind: .steady, durationSeconds: min(2), speedKmh: 7.0, inclinePercent: flat)),
                .block(.init(name: "Intervalles 11 km/h", repeatCount: 4, phases: [
                    .init(name: "Course 11", kind: .work, durationSeconds: min(2), speedKmh: 11.0, inclinePercent: flat, targetZone: 5),
                    .init(name: "Récupération", kind: .recovery, durationSeconds: min(3), speedKmh: 4.5, inclinePercent: flat),
                ])),
                .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 3.8, inclinePercent: flat)),
            ], templateID: ProgramTemplateID.hiitRun11, locked: true, protocolVersion: 3, advanced: true)
    }

    static var inclineWalk: WorkoutProgram {
        WorkoutProgram(name: "Brisk Walk", notes: """
            Marche cardiovasculaire soutenue à plat (30 min), ancienne Incline Walk : la pente est remplacée \
            par une marche plus rapide sur le bloc principal (6 km/h au lieu de 5,5 km/h à 2 %).
            """, items: [
            .phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: min(5), speedKmh: 4.0, inclinePercent: flat)),
            .phase(.init(name: "Marche", kind: .steady, durationSeconds: min(5), speedKmh: 5.5, inclinePercent: flat)),
            .phase(.init(name: "Marche rapide", kind: .work, durationSeconds: min(15), speedKmh: 6.0, inclinePercent: flat)),
            .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 3.8, inclinePercent: flat)),
        ], templateID: ProgramTemplateID.inclineWalk, locked: true, protocolVersion: 3)
    }

    static var postMealWalk: WorkoutProgram {
        WorkoutProgram(name: "Post-Meal Walk", notes: "Marche douce après les repas (15 min, à plat), activité légère complémentaire.", items: [
            .phase(.init(name: "Mise en route", kind: .warmup, durationSeconds: min(2), speedKmh: 3.5, inclinePercent: flat)),
            .phase(.init(name: "Marche", kind: .steady, durationSeconds: min(10), speedKmh: 4.5, inclinePercent: flat)),
            .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(3), speedKmh: 3.5, inclinePercent: flat)),
        ], templateID: ProgramTemplateID.postMealWalk, locked: true, protocolVersion: 3)
    }

    static var zone2Auto: WorkoutProgram {
        WorkoutProgram(name: "Zone 2 Auto", notes: """
            Programme d'endurance principal (35 min, à plat). Pendant 25 min, la vitesse suit votre FC filtrée \
            (≈ 18 s) pour vous amener puis vous garder dans votre zone 2 (Réglages › FC max et zones). Départ à la \
            vitesse qui vous a maintenu en zone 2 la dernière fois. Sous la zone : accélération d'autant plus nette \
            que la FC est loin (0,2 à 0,5 km/h, au plus une par minute), sauf si la FC monte déjà vers la zone. \
            Dans la zone : vitesse maintenue, léger ralentissement anticipé si la FC monte vite vers la limite haute. \
            Au-dessus : ralentissement. Limites automatiques 4–9 km/h. Sans FC : accélérations coupées, puis retour \
            progressif à 4,5 km/h. Vos réglages manuels sont prioritaires.
            """, items: [
                .phase(.init(name: "Échauffement progressif", kind: .warmup, durationSeconds: min(5), speedKmh: 4.0,
                             inclinePercent: flat, targetZone: 1, endSpeedKmh: 5.5)),
                .phase(.init(name: "Zone 2 pilotée", kind: .steady, durationSeconds: min(25), speedKmh: 5.8,
                             inclinePercent: flat, targetZone: 2,
                             autoSpeed: AutoSpeedSettings(maxKmh: 9.0, adaptive: true))),
                .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 4.0,
                             inclinePercent: flat, targetZone: 1, endSpeedKmh: 3.5)),
            ], templateID: ProgramTemplateID.zone2Auto, locked: true, protocolVersion: 5)
    }

    // MARK: - Football – Energy Recovery (niveaux 1 à 3)

    static var footballEnergyRecovery: WorkoutProgram {
        WorkoutProgram(name: "Football – Energy Recovery", notes: """
            Préparation football sur tapis : efforts intenses de 2 min suivis d'1 min de récupération active, \
            pour travailler la capacité aérobie des muscles, la récupération entre les efforts et la résistance à \
            la fatigue. Niveau 1 : 4 répétitions (27 min). Niveaux 2 et 3 : 5 et 6 répétitions avec efforts de \
            2 min 15 et récupérations d'1 min 15 (≈ 2 min à la vitesse d'effort et ≈ 1 min à 5 km/h, transitions \
            du tapis comprises), retour au calme de 2 min prolongeable (29 min 30 et 33 min ; niveau 3 : \
            confirmation demandée). Vitesse d'effort réglable avant le départ (14 km/h proposés, jamais au-delà \
            du maximum du tapis) ; les changements de vitesse se font par paliers.
            """, items: [
                .phase(.init(name: "Échauffement 1", kind: .warmup, durationSeconds: min(3), speedKmh: 5.0, inclinePercent: flat)),
                .phase(.init(name: "Échauffement 2", kind: .warmup, durationSeconds: min(3), speedKmh: 7.0, inclinePercent: flat)),
                .phase(.init(name: "Échauffement 3", kind: .warmup, durationSeconds: min(4), speedKmh: 9.0, inclinePercent: flat)),
                .block(.init(name: "Répétitions", repeatCount: 4, phases: [
                    .init(name: "Effort intense", kind: .work, durationSeconds: min(2), speedKmh: 14.0, inclinePercent: flat),
                    .init(name: "Récupération active", kind: .recovery, durationSeconds: min(1), speedKmh: 5.0, inclinePercent: flat),
                ])),
                .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 4.0, inclinePercent: flat)),
            ], templateID: ProgramTemplateID.footballEnergyRecovery, locked: true, protocolVersion: 1, level: 1,
            // Niveau 1 inchangé. Niveaux 2 et 3 : durées fixes compensant les transitions du RUN100
            // (≈ 14 s de 5 à 14 km/h et autant au retour), jamais prolongées si le tapis tarde.
            variants: ProgramVariants(levels: [.init(level: 1, repeatCount: 4),
                                               .init(level: 2, repeatCount: 5, workSeconds: 135, recoverySeconds: 75,
                                                     cooldownSeconds: 120),
                                               .init(level: 3, repeatCount: 6, advanced: true, workSeconds: 135,
                                                     recoverySeconds: 75, cooldownSeconds: 120)],
                                      defaultLevel: 1, blockName: "Répétitions",
                                      workSpeed: .init(defaultKmh: 14.0, minKmh: 8.0, maxKmh: 20.0, stepKmh: 0.5)))
    }

    // MARK: - Football – RSA (dehors, sans tapis)

    /// Durée maximale d'une accélération non validée (s) : au-delà, la récupération démarre seule.
    public static let rsaSprintMaxSeconds = 15

    static var footballRSA: WorkoutProgram {
        var items: [ProgramItem] = [
            .phase(.init(name: "Échauffement progressif", kind: .warmup, durationSeconds: min(10), speedKmh: 7.0, inclinePercent: flat)),
        ]
        for set in 1...2 {
            for rep in 1...5 {
                items.append(.phase(.init(name: "Accélération \(rep)/5 · série \(set)/2", kind: .work,
                                          durationSeconds: rsaSprintMaxSeconds, speedKmh: 20.0, inclinePercent: flat,
                                          openEnded: true)))
                if rep < 5 {
                    items.append(.phase(.init(name: "Récupération", kind: .recovery, durationSeconds: 40, speedKmh: 4.0,
                                              inclinePercent: flat)))
                }
            }
            if set < 2 {
                items.append(.phase(.init(name: "Récupération entre séries", kind: .recovery, durationSeconds: min(3),
                                          speedKmh: 4.0, inclinePercent: flat)))
            }
        }
        items.append(.phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 5.0, inclinePercent: flat)))
        return WorkoutProgram(name: "Football – RSA", notes: """
            Repeated Sprint Ability, dehors et sans tapis : répéter des accélérations explosives avec des \
            récupérations courtes. Après 10 min d'échauffement progressif, 2 séries de 5 accélérations de 15 à \
            20 m, rapides mais pas au maximum ; appuyez sur « Accélération terminée » à la fin de chacune \
            (iPhone ou montre) : la récupération de 40 s démarre alors (3 min entre les séries). Signaux sonores \
            et vibrations à chaque changement. Aucune commande n'est envoyée au tapis ; FC de l'Apple Watch.
            """, items: items, templateID: ProgramTemplateID.footballRSA, locked: true, protocolVersion: 1,
            treadmillFree: true)
    }

    // MARK: - Football – Match Simulator 48 (remplace le 50 en révision 13)

    /// Séquence fournie, à l'identique : 48 min, 6 000 m théoriques (7,5 km/h de moyenne), 14 km/h au
    /// plus. Efforts rapides de 75 s (600 s, dont 525 s à 14 km/h) pour garder environ une minute à la
    /// vitesse cible malgré les transitions du RUN100 ; trois périodes « Gardien » de 2 min (360 s) ;
    /// pas de longue marche continue ; retour au calme de 2 min, prolongeable. Réduction durable de
    /// l'intensité comme le 50.
    static var footballMatchSimulator48: WorkoutProgram {
        func ph(_ name: String, _ kind: PhaseKind, _ s: Int, _ v: Double) -> ProgramPhase {
            .init(name: name, kind: kind, durationSeconds: s, speedKmh: v, inclinePercent: flat)
        }
        func sprint() -> ProgramPhase { ph("Effort rapide", .work, 75, 14) }
        func active() -> ProgramPhase { ph("Récupération active", .recovery, 60, 7) }
        func walk() -> ProgramPhase { ph("Marche", .recovery, 60, 4.5) }
        func run() -> ProgramPhase { ph("Course", .steady, 120, 7.5) }
        func jog() -> ProgramPhase { ph("Récupération trottinée", .recovery, 120, 5.5) }
        func goalkeeper(_ n: Int) -> ProgramPhase { ph("Gardien · \(n)/3", .recovery, 120, 4) }
        let b = matchSimulatorBlocks
        return WorkoutProgram(name: "Football – Match Simulator 48", notes: """
            Simulation d'un match de foot à 5 sur tapis : 48 min, 6 000 m théoriques (7,5 km/h de moyenne), \
            14 km/h au plus. Efforts rapides de 75 s (environ une minute à la vitesse cible, transitions du tapis \
            comprises), trois périodes « Gardien » de 2 min à 4 km/h, sans longue marche continue. Objectif : \
            récupération énergétique entre les accélérations et résistance à la fatigue musculaire. La vitesse \
            n'est jamais augmentée pour rattraper la distance ; une réduction pendant un effort est gardée pour \
            les efforts suivants jusqu'à « Rétablir ». Retour au calme de 2 min, prolongeable. Séquence \
            identique à chaque séance.
            """, items: [
                .phase(ph("Échauffement", .warmup, 120, 4)),
                .phase(ph("Échauffement", .warmup, 180, 6)),
                .phase(ph("Échauffement", .warmup, 180, 8)),
                .block(.init(name: b[0], repeatCount: 1, phases: [
                    run(), ph("Effort rapide", .work, 75, 12), active(), walk(),
                    sprint(), goalkeeper(1), sprint(), active(), jog(),
                ])),
                .block(.init(name: b[1], repeatCount: 1, phases: [
                    run(), walk(), sprint(), active(), jog(), sprint(), active(),
                    goalkeeper(2), sprint(), active(),
                ])),
                .block(.init(name: b[2], repeatCount: 1, phases: [
                    walk(), run(), jog(), sprint(), active(), goalkeeper(3), sprint(), active(),
                ])),
                .phase(ph("Retour au calme", .cooldown, 120, 4)),
            ], templateID: ProgramTemplateID.footballMatchSimulator48, locked: true, protocolVersion: 1,
            durableReduction: true, extendableCooldown: true)
    }

    // MARK: - Football – Match Simulator 50 (retiré en révision 13)

    /// Séquence fournie, à l'identique : 50 min, 6 000 m théoriques (7,2 km/h de moyenne), 14 km/h au
    /// plus, 600 s à 12–14 km/h dont 540 s à 14, trois périodes « Gardien » à 4 km/h de 2, 4 et 6 min
    /// (720 s). Blocs de 12, 12 et 14 min. Une baisse de vitesse pendant un effort est maintenue sur les
    /// efforts suivants jusqu'à ce que l'utilisateur rétablisse l'intensité prévue.
    static var footballMatchSimulator50: WorkoutProgram {
        func ph(_ name: String, _ kind: PhaseKind, _ s: Int, _ v: Double) -> ProgramPhase {
            .init(name: name, kind: kind, durationSeconds: s, speedKmh: v, inclinePercent: flat)
        }
        func intense() -> ProgramPhase { ph("Effort intense", .work, 60, 14) }
        func active() -> ProgramPhase { ph("Récupération active", .recovery, 60, 7) }
        let b = matchSimulatorBlocks
        return WorkoutProgram(name: "Football – Match Simulator 50", notes: """
            Simulation intense d'un match de foot à 5 sur tapis : 50 min, 6 000 m théoriques (7,2 km/h de \
            moyenne), 14 km/h au plus, 10 min à 12–14 km/h. Trois blocs (mise en rythme, haute intensité, \
            résistance à la fatigue) et trois périodes « Gardien » de 2, 4 et 6 min à 4 km/h. Objectif : \
            récupération énergétique entre les accélérations et résistance à la fatigue musculaire. \
            Transitions progressives conservées ; la vitesse n'est jamais augmentée pour rattraper la \
            distance. Si vous réduisez la vitesse pendant un effort, la réduction est gardée pour les efforts \
            suivants jusqu'à « Rétablir l'intensité ». Séquence identique à chaque séance.
            """, items: [
                .phase(ph("Échauffement", .warmup, 120, 4)),
                .phase(ph("Échauffement", .warmup, 180, 6)),
                .phase(ph("Échauffement", .warmup, 180, 8)),
                .block(.init(name: b[0], repeatCount: 1, phases: [
                    ph("Course", .steady, 120, 8),
                    ph("Effort", .work, 60, 12),
                    ph("Récupération", .recovery, 60, 6),
                    intense(),
                    ph("Récupération", .recovery, 60, 6),
                    ph("Gardien · 2 min", .recovery, 120, 4),
                    intense(),
                    ph("Récupération", .recovery, 60, 6),
                    ph("Course", .steady, 120, 8),
                ])),
                .block(.init(name: b[1], repeatCount: 1, phases: [
                    intense(), active(), intense(), active(),
                    ph("Gardien · 4 min", .recovery, 240, 4),
                    intense(), active(), intense(), active(),
                ])),
                .block(.init(name: b[2], repeatCount: 1, phases: [
                    ph("Marche", .recovery, 60, 4.5),
                    intense(), active(), intense(), active(),
                    ph("Gardien · 6 min", .recovery, 360, 4),
                    intense(), active(),
                    ph("Marche", .recovery, 60, 4.5),
                ])),
                .phase(ph("Retour au calme", .cooldown, 240, 4)),
            ], templateID: ProgramTemplateID.footballMatchSimulator50, locked: true, protocolVersion: 1,
            durableReduction: true)
    }

    // MARK: - Football – Match Simulator 60 (retiré en révision 12)

    /// Noms des trois blocs comparés dans le bilan.
    public static let matchSimulatorBlocks = ["Bloc 1 – Mise en rythme", "Bloc 2 – Haute intensité",
                                              "Bloc 3 – Résistance à la fatigue"]

    /// Séquence de base (analyse de sept matchs de foot à 5, RUN100 : 60 min, 6 000 m, 14 km/h au plus),
    /// adaptée aux permutations au poste de gardien : trois périodes « Gardien » à 4 km/h de 4, 2 et
    /// 6 min (débuts à 15:00, 27:00 et 44:00, écarts irréguliers) remplacent des marches à 4 km/h, et
    /// chacune est précédée et suivie d'efforts rapides. Chaque bloc garde exactement les durées et
    /// vitesses de la base, réordonnées : même durée (15 min) et même distance théorique par bloc
    /// (1 467, 1 633 et 1 600 m), 6 000 m au total. Séquence figée : identique à chaque séance.
    static var footballMatchSimulator60: WorkoutProgram {
        func ph(_ name: String, _ kind: PhaseKind, _ s: Int, _ v: Double) -> ProgramPhase {
            .init(name: name, kind: kind, durationSeconds: s, speedKmh: v, inclinePercent: flat)
        }
        let b = matchSimulatorBlocks
        return WorkoutProgram(name: "Football – Match Simulator 60", notes: """
            Simulation d'un match de foot à 5 sur tapis, construite à partir de sept matchs réels : 60 min, \
            6 000 m théoriques, 14 km/h au plus. Trois blocs (mise en rythme, haute intensité, résistance à la \
            fatigue) et trois périodes « Gardien » de 4, 2 et 6 min à 4 km/h, comme les permutations après un \
            but encaissé, chacune encadrée d'efforts rapides. Transitions progressives conservées ; la vitesse \
            n'est jamais augmentée pour rattraper la distance ; vous pouvez réduire l'intensité à la main. \
            Séquence identique à chaque séance : le bilan compare les blocs et la récupération pendant les \
            périodes Gardien.
            """, items: [
                .phase(ph("Échauffement · marche", .warmup, 240, 4)),
                .phase(ph("Échauffement · trot", .warmup, 180, 6)),
                .phase(ph("Échauffement · course", .warmup, 180, 8)),
                .block(.init(name: b[0], repeatCount: 1, phases: [
                    ph("Marche", .recovery, 180, 4),
                    ph("Course", .steady, 60, 8),
                    ph("Action rapide · sprint", .work, 60, 14),
                    ph("Gardien · 4 min", .recovery, 240, 4),
                    ph("Relance · accélération", .work, 60, 12),
                    ph("Relance · course", .steady, 60, 8),
                    ph("Récupération", .recovery, 120, 5),
                    ph("Marche", .recovery, 120, 4),
                ])),
                .block(.init(name: b[1], repeatCount: 1, phases: [
                    ph("Trot", .steady, 60, 6),
                    ph("Action rapide · sprint", .work, 60, 13),
                    ph("Gardien · 2 min", .recovery, 120, 4),
                    ph("Relance · sprint", .work, 60, 14),
                    ph("Récupération", .recovery, 60, 5),
                    ph("Trot", .steady, 60, 6),
                    ph("Sprint", .work, 60, 14),
                    ph("Récupération", .recovery, 120, 5),
                    ph("Trot", .steady, 60, 6),
                    ph("Marche", .recovery, 240, 4),
                ])),
                .block(.init(name: b[2], repeatCount: 1, phases: [
                    ph("Marche", .recovery, 60, 4),
                    ph("Course", .steady, 120, 7),
                    ph("Action rapide · sprint", .work, 60, 14),
                    ph("Gardien · 6 min", .recovery, 360, 4),
                    ph("Relance · sprint", .work, 60, 14),
                    ph("Course", .steady, 120, 7),
                    ph("Récupération", .recovery, 120, 6),
                ])),
                .phase(ph("Retour au calme", .cooldown, 300, 4)),
            ], templateID: ProgramTemplateID.footballMatchSimulator60, locked: true, protocolVersion: 1)
    }

    // MARK: - Football Endurance (3 niveaux, retiré en révision 10)

    /// Échauffement commun (10 min).
    private static var footballWarmup: [ProgramItem] {
        [.phase(.init(name: "Échauffement", kind: .warmup, durationSeconds: min(4), speedKmh: 4.5, inclinePercent: flat)),
         .phase(.init(name: "Marche rapide", kind: .warmup, durationSeconds: min(4), speedKmh: 5.5, inclinePercent: flat)),
         .phase(.init(name: "Footing", kind: .steady, durationSeconds: min(2), speedKmh: 6.5, inclinePercent: flat))]
    }

    /// Efforts répétés avec récupération **uniquement entre** les répétitions (pas après la dernière).
    private static func footballEfforts(_ count: Int, minutes: Int, speed: Double) -> [ProgramItem] {
        var out: [ProgramItem] = []
        for i in 1...count {
            out.append(.phase(.init(name: "Effort \(i)/\(count)", kind: .work, durationSeconds: min(minutes),
                                    speedKmh: speed, inclinePercent: flat, targetZone: 4)))
            if i < count {
                out.append(.phase(.init(name: "Récupération \(i)/\(count - 1)", kind: .recovery, durationSeconds: min(3),
                                        speedKmh: 5.0, inclinePercent: flat)))
            }
        }
        return out
    }

    private static var footballCooldown: [ProgramItem] {
        [.phase(.init(name: "Allure modérée", kind: .steady, durationSeconds: min(5), speedKmh: 6.0, inclinePercent: flat)),
         .phase(.init(name: "Retour au calme", kind: .cooldown, durationSeconds: min(5), speedKmh: 4.0, inclinePercent: flat))]
    }

    static var footballEndurance1: WorkoutProgram {
        WorkoutProgram(name: "Football Endurance · Niveau 1", notes: """
            Niveau par défaut (35 min, à plat) : répéter des efforts soutenus pour tenir des matchs de 60 à 90 min. \
            Alternative au fractionné ; à éviter la même semaine qu'un match intense. 3 × 3 min à 8,5 km/h, \
            récupération 3 min à 5 km/h entre les efforts.
            """, items: footballWarmup + footballEfforts(3, minutes: 3, speed: 8.5) + footballCooldown,
            templateID: ProgramTemplateID.footballEndurance1, locked: true, protocolVersion: 2, level: 1)
    }

    static var footballEndurance2: WorkoutProgram {
        WorkoutProgram(name: "Football Endurance · Niveau 2", notes: """
            Progression (41 min, à plat), après plusieurs séances de niveau 1 bien tolérées (cheville comprise). \
            4 × 3 min à 8,5 km/h, récupération 3 min à 5 km/h entre les efforts.
            """, items: footballWarmup + footballEfforts(4, minutes: 3, speed: 8.5) + footballCooldown,
            templateID: ProgramTemplateID.footballEndurance2, locked: true, protocolVersion: 2, level: 2)
    }

    static var footballEndurance3: WorkoutProgram {
        WorkoutProgram(name: "Football Endurance · Niveau 3", notes: """
            Progression avancée (45 min, à plat), jamais imposée : lancement après confirmation. \
            4 × 4 min à 9 km/h, récupération 3 min à 5 km/h entre les efforts.
            """, items: footballWarmup + footballEfforts(4, minutes: 4, speed: 9.0) + footballCooldown,
            templateID: ProgramTemplateID.footballEndurance3, locked: true, protocolVersion: 2, level: 3, advanced: true)
    }
}

/// Mise à jour de la bibliothèque installée, sans doublon :
/// - un programme prédéfini déjà présent (même `templateID`) est remplacé **en gardant son
///   identifiant** et sa date de création ;
/// - un programme prédéfini jamais proposé est ajouté ;
/// - un programme prédéfini supprimé par l'utilisateur n'est pas réinstallé ;
/// - les programmes personnels et les copies ne sont jamais touchés.
public enum TemplateLibrary {
    public struct Plan: Equatable {
        public var upserts: [WorkoutProgram]
        /// Anciens programmes de la première version, intacts, à retirer.
        public var removals: [UUID] = []
        public var seededIDs: [String]
        public var revision: Int
        public var updatedNames: [String]
        public var addedNames: [String]
    }

    /// Même définition (déroulé, nom, notes, verrou, version, niveau) — identifiants et dates ignorés.
    static func sameDefinition(_ a: WorkoutProgram, _ b: WorkoutProgram) -> Bool {
        a.protocolSignature == b.protocolSignature && a.name == b.name && a.notes == b.notes
            && a.isLocked == b.isLocked && a.protocolVersion == b.protocolVersion && a.level == b.level
            && a.isAdvanced == b.isAdvanced && a.variants == b.variants && a.isTreadmillFree == b.isTreadmillFree
            && a.keepsReducedIntensity == b.keepsReducedIntensity && a.canExtendCooldown == b.canExtendCooldown
    }

    public static func plan(installed: [WorkoutProgram], seededIDs: [String], installedRevision: Int,
                            templates: [WorkoutProgram] = WorkoutProgram.templates,
                            revision: Int = WorkoutProgram.templatesRevision, now: Date = Date()) -> Plan {
        var seeded = Set(seededIDs)
        var upserts: [WorkoutProgram] = []
        var updated: [String] = []
        var added: [String] = []
        for t in templates {
            guard let id = t.templateID else { continue }
            if let current = installed.first(where: { $0.templateID == id }) {
                // Seuls les programmes dont la définition a changé sont réécrits (les autres restent
                // intacts, même date de modification).
                if installedRevision < revision && !Self.sameDefinition(current, t) {
                    var fresh = t
                    fresh.id = current.id
                    fresh.createdAt = current.createdAt
                    fresh.updatedAt = now
                    upserts.append(fresh)
                    updated.append(t.name)
                }
            } else if !seeded.contains(id) {
                upserts.append(t)
                added.append(t.name)
            }
            seeded.insert(id)
        }
        // Anciens programmes de la première version : retirés seulement si nom et déroulé sont
        // exactement ceux d'origine (une version modifiée par l'utilisateur est conservée).
        var removals: [UUID] = []
        // Révision 10 : catalogue réduit. Les programmes prédéfinis retirés et les programmes
        // personnels nommés dans `retiredProgramNames` sont supprimés (l'historique garde sa copie de
        // chaque programme) ; les autres programmes personnels ne sont jamais touchés.
        if installedRevision < 10 {
            for p in installed {
                if let t = p.templateID, ProgramTemplateID.retiredInRevision10.contains(t) {
                    removals.append(p.id)
                } else if p.templateID == nil,
                          WorkoutProgram.retiredProgramNames.contains(p.name.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    removals.append(p.id)
                }
            }
        }
        // Révision 13 : Match Simulator 50 retiré (remplacé par Match Simulator 48).
        if installedRevision < 13 {
            for p in installed where p.templateID.map(ProgramTemplateID.retiredInRevision13.contains) == true
                && !removals.contains(p.id) {
                removals.append(p.id)
            }
        }
        // Révision 12 : Match Simulator 60 retiré (remplacé par Match Simulator 50).
        if installedRevision < 12 {
            for p in installed where p.templateID.map(ProgramTemplateID.retiredInRevision12.contains) == true
                && !removals.contains(p.id) {
                removals.append(p.id)
            }
        }
        if installedRevision < 3 {
            let legacy = Dictionary(uniqueKeysWithValues: WorkoutProgram.legacyTemplates.map { ($0.name, $0.protocolSignature) })
            for p in installed where p.templateID == nil && legacy[p.name] == p.protocolSignature && !removals.contains(p.id) {
                removals.append(p.id)
            }
        }
        return Plan(upserts: upserts, removals: removals, seededIDs: Array(seeded).sorted(),
                    revision: max(installedRevision, revision), updatedNames: updated, addedNames: added)
    }
}
