import AVFoundation
import UIKit
import TreadCore

/// Signaux d'une séance sans tapis (Football – RSA) sur l'iPhone : annonce vocale et vibration à
/// chaque changement de phase, décompte « 3, 2, 1 » avant chaque accélération. La voix passe
/// par la session audio de lecture (entendue même en mode silencieux) et baisse la musique.
/// La montre émet ses propres vibrations et sons (WorkoutManager).
@MainActor
final class GuidedCues {
    private let speech = AVSpeechSynthesizer()
    private var lastPhaseIndex: Int?
    private var lastCountdown: Int?
    private var sessionID: UUID?
    private var audioActive = false

    /// À appeler à chaque tick de l'app.
    func update(_ session: WorkoutSession?) {
        guard let s = session, s.isTreadmillFree, s.status != .ready else {
            reset()
            return
        }
        if sessionID != s.record.id {
            sessionID = s.record.id
            lastPhaseIndex = nil
            lastCountdown = nil
        }
        guard s.status == .running, let current = s.engine.currentPhase else {
            if s.status == .finished { reset() }
            return
        }
        activateAudio()
        if current.index != lastPhaseIndex {
            let first = lastPhaseIndex == nil
            lastPhaseIndex = current.index
            lastCountdown = nil
            announce(current, next: s.nextPhase, first: first)
        }
        // Décompte avant une accélération : 3, 2, 1 secondes avant la fin de la phase en cours.
        if let next = s.nextPhase, next.phase.isOpenEnded, !current.phase.isOpenEnded {
            let remaining = Int(ceil(s.position.phaseRemaining))
            if (1...3).contains(remaining), remaining != lastCountdown {
                lastCountdown = remaining
                say("\(remaining)", rate: 0.55)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }

    private func announce(_ sp: ScheduledPhase, next: ScheduledPhase?, first: Bool) {
        let p = sp.phase
        if p.isOpenEnded {
            say("Accélération !", rate: 0.55)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        switch p.kind {
        case .recovery:
            say("Récupération, \(Self.spokenDuration(p.durationSeconds))")
        case .warmup:
            say(first ? "\(sp.phase.name), \(Self.spokenDuration(p.durationSeconds))" : sp.phase.name)
        case .cooldown:
            say("Retour au calme, \(Self.spokenDuration(p.durationSeconds))")
        default:
            say(sp.phase.name)
        }
    }

    static func spokenDuration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) secondes" }
        let m = seconds / 60, s = seconds % 60
        let minutes = m == 1 ? "1 minute" : "\(m) minutes"
        return s == 0 ? minutes : "\(minutes) \(s)"
    }

    private func say(_ text: String, rate: Float = 0.5) {
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "fr-FR")
        u.rate = rate
        if speech.isSpeaking { speech.stopSpeaking(at: .immediate) }
        speech.speak(u)
    }

    private func activateAudio() {
        guard !audioActive else { return }
        audioActive = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func reset() {
        lastPhaseIndex = nil
        lastCountdown = nil
        sessionID = nil
        guard audioActive else { return }
        audioActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}
