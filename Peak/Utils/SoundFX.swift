import AVFoundation

/// Effetti sonori (file di `Peak/Sounds`, sintetizzati da `scripts/make-sounds.mjs`), tenuti in un punto solo come `Haptics`.
/// Sessione `.ambient`: si mischia alla musica che stai ascoltando senza fermarla e tace con il tasto silenzioso.
/// Si può chiamare da qualsiasi thread; se manca un file o l'audio non parte, non succede nulla.
/// L'interruttore (Impostazioni → Generale → Suoni) è di questo iPhone e acceso di base: lo legge da `UserDefaults`.
enum SoundFX {

    enum Effect: String {
        case set, record, finish, streak, goal, medal, remove
    }

    /// Stessa chiave di `AppSettings.soundsEnabled`.
    static let enabledKey = "settings.soundsEnabled"

    static func play(_ effect: Effect) {
        start(effect.rawValue, volume: volume(of: effect))
    }

    /// Il bip di fine recupero (HEVY 1.17): due note come sul web (880 e 1175 Hz), sintetizzate qui; l'ampiezza è il guadagno del
    /// volume «timer» (`SoundGain`, 0,25 al massimo). Volume 0 o suoni spenti: niente.
    static func playRestEnd() {
        let gain = SoundGain.gain(.timer, volume: Double(stored("settings.timerVolume", SoundGain.defaults[.timer] ?? 100)))
        guard gain > 0 else { return }
        start(nil, volume: 1, bytes: beep(gain: gain))
    }

    /// Il volume 0...100 scelto nelle impostazioni (di base quello di prima), con la stessa chiave di `AppSettings`.
    private static func stored(_ key: String, _ fallback: Int) -> Int { UserDefaults.standard.object(forKey: key) as? Int ?? fallback }

    /// Il suono di spunta e quello del record seguono il loro volume; gli altri restano a pieno. Il volume di base (80) è il suono di prima,
    /// cioè il massimo del file: `AVAudioPlayer` non va oltre 1, quindi sopra il valore di base non cambia nulla.
    private static func volume(of effect: Effect) -> Float {
        let kind: SoundGain.Kind
        switch effect {
        case .set: kind = .check
        case .record: kind = .record
        default: return 1
        }
        let base = SoundGain.defaults[kind] ?? 80
        let key = kind == .check ? "settings.checkVolume" : "settings.recordVolume"
        let reference = SoundGain.gain(kind, volume: Double(base))
        return Float(min(1, SoundGain.gain(kind, volume: Double(stored(key, base))) / reference))
    }

    /// Due note da 0,2 s (a 0 e a 0,22 s) in PCM 16 bit mono: attacco in 0,02 s e discesa esponenziale come il bip del web.
    private static func beep(gain: Double) -> Data {
        let rate = 22_050
        let total = Int(Double(rate) * 0.44)
        var samples = [Int16](repeating: 0, count: total)
        for (i, freq) in [880.0, 1175.0].enumerated() {
            let start = Int(Double(rate) * 0.22 * Double(i))
            for n in 0..<Int(Double(rate) * 0.2) where start + n < total {
                let t = Double(n) / Double(rate)
                let amp = t < 0.02 ? gain * t / 0.02 : gain * pow(0.0001 / gain, (t - 0.02) / 0.18)
                samples[start + n] = Int16(max(-1, min(1, sin(2 * .pi * freq * t) * amp)) * Double(Int16.max))
            }
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + total * 2)); data.append(contentsOf: Array("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(UInt32(total * 2))
        for sample in samples { put(sample) }
        return data
    }

    /// Il giorno `index` (0-6) che si riempie sulla settimana: sette note di una pentatonica, in fila fanno una melodia che sale.
    static func playDay(_ index: Int) {
        start("day\(min(6, max(0, index)) + 1)")
    }

    // Tutto da qui in giù sta sul main thread.
    private static var data: [String: Data] = [:]
    private static var playing: [AVAudioPlayer] = []
    private static var sessionReady = false
    private static let reaper = Reaper()

    private static func start(_ name: String?, volume: Float = 1, bytes given: Data? = nil) {
        guard Thread.isMainThread else { DispatchQueue.main.async { start(name, volume: volume, bytes: given) }; return }
        guard UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true, volume > 0 else { return }
        guard let bytes = given ?? name.flatMap(load) else { return }
        let session = AVAudioSession.sharedInstance()
        if !sessionReady { sessionReady = (try? session.setCategory(.ambient, mode: .default, options: [])) != nil }
        try? session.setActive(true) // dopo una telefonata o Siri la sessione va riaccesa
        guard let player = try? AVAudioPlayer(data: bytes, fileTypeHint: given == nil ? AVFileType.m4a.rawValue : AVFileType.wav.rawValue) else { return }
        player.volume = volume
        player.delegate = reaper
        player.prepareToPlay()
        guard player.play() else { return }
        playing.append(player) // forte finché suona, così più suoni si sovrappongono
        if playing.count > 16 { playing.removeFirst(playing.count - 16) } // rete di sicurezza se un delegato non arriva
    }

    private static func load(_ name: String) -> Data? {
        if let cached = data[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"), let bytes = try? Data(contentsOf: url) else { return nil }
        data[name] = bytes
        return bytes
    }

    private final class Reaper: NSObject, AVAudioPlayerDelegate {
        func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { reap(player) }
        func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) { reap(player) }
        private func reap(_ player: AVAudioPlayer) {
            DispatchQueue.main.async { SoundFX.playing.removeAll { $0 === player } }
        }
    }
}
