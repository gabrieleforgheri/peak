import Foundation

/// Il volume dei suoni dell'allenamento (HEVY 1.17): dal valore 0..100 delle impostazioni al guadagno con cui suona.
/// Gemello di common/sound.ts, fixture common/fixtures/sound.json. I valori di base (`timerVolume` 100, `checkVolume` 80, `recordVolume` 80)
/// danno esattamente i suoni di prima della scelta.
enum SoundGain {

    enum Kind: String { case timer, check, record }

    /// Il guadagno massimo del bip del timer (0,25) e dei suoni di spunta e record (1).
    private static func full(_ kind: Kind) -> Double { kind == .timer ? 0.25 : 1 }

    /// Guadagno (0..1) per un volume 0..100; fuori scala si riporta nei limiti, 0 = muto.
    static func gain(_ kind: Kind, volume: Double) -> Double {
        let v = min(100, max(0, volume.isFinite ? volume : 0))
        return ((full(kind) * v / 100) * 1000).rounded() / 1000
    }

    static let defaults: [Kind: Int] = [.timer: 100, .check: 80, .record: 80]
}
