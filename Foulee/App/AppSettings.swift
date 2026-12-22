import Foundation
import TreadCore

/// Réglages de l'app, stockés en JSON dans UserDefaults.
struct AppSettings: Codable, Equatable {
    enum Appearance: String, Codable, CaseIterable {
        case dark, system
        var label: String { self == .dark ? "Sombre" : "Système" }
    }

    var session = SessionSettings()
    var health = HealthSettings()
    var heartRatePreference: HeartRateSourcePreference = .automatic

    var lastTreadmillID: UUID?
    var lastTreadmillName: String?
    var lastHeartRateSensorID: UUID?
    var lastHeartRateSensorName: String?
    /// nil = profil choisi automatiquement d'après le nom BLE.
    var profileOverrideID: String?
    var simulatorMode = false

    var keepScreenOnDuringPrograms = true
    var keepScreenOnDuringFreeRun = true
    var appearance: Appearance = .system
    var hapticAlerts = true

    /// Lancer l'exercice Apple Watch quand une séance démarre (cardio en direct).
    var startWatchWorkoutWithSession = true
    /// Terminer l'exercice Watch à la fin de la séance.
    var endWatchWorkoutWithSession = true

    var logRawTelemetry = true
    /// Optionnel pour rester lisible par les réglages enregistrés avant son ajout.
    var didRequestHealthAuthorization: Bool?
    var didSeedTemplates = false
    /// Programmes prédéfinis déjà proposés (par `templateID`) : un programme supprimé n'est pas réinstallé.
    var seededTemplateIDs: [String]?
    /// Révision de la bibliothèque de programmes prédéfinis installée (nil = 1).
    var templatesRevision: Int?
    /// Migration des anciens réglages de zones par défaut vers la méthode Rythme déjà faite.
    var didMigrateLegacyZones: Bool?
    /// Réparation unique : programmes prédéfinis installés dans la base ouverte par erreur (23/10)
    /// puis considérés comme « supprimés », réinstallés dans la vraie base.
    var didRepairMissingTemplates: Bool?
    /// Passage au Domyos RUN100 (sans inclinaison) : programmes personnels mis à plat une fois.
    var didFlattenPersonalPrograms: Bool?
    /// Réparation unique des pas gonflés par un total montre recalculé (séance du 20/11).
    var didRepairStepJumps: Bool?
    /// Longueur de pas personnelle apprise sur les séances où les pas mesurés sont cohérents.
    var stepCalibration: StepCalibration?
    /// Niveau et vitesse d'effort choisis pour les programmes à niveaux (clé : `templateID`, sinon
    /// identifiant du programme), repris pour un lancement depuis la montre.
    var programChoices: [String: ProgramChoice]?
}

/// Niveau et vitesse d'effort choisis avant le départ.
struct ProgramChoice: Codable, Equatable {
    var level: Int?
    var effortSpeedKmh: Double?
}

final class SettingsStore {
    private let key = "foulee.settings.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let s = try? CoreJSON.decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return s
    }

    func save(_ s: AppSettings) {
        if let data = try? CoreJSON.encode(s) {
            defaults.set(data, forKey: key)
        }
    }
}
