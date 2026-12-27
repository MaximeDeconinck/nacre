import Foundation

// ---------------------------------------------------------------------------
// MicLevel — the `inputLevel` event carries the microphone's raw RMS. Speech
// sits around 0.01–0.1 and room noise far below, so a linear meter barely
// moves. `display(rms:)` maps the level through a decibel window onto 0...1
// for the animated mark: room noise reads as silence, normal speech lands
// mid-scale, loud speech near the top.
// ---------------------------------------------------------------------------

public enum MicLevel {
    /// Levels at or below this read as silence (room noise is ~-65 dB).
    public static let floorDb = -55.0
    /// Levels at or above this read as full scale.
    public static let ceilingDb = -12.0

    /// The display level (0...1) for a raw RMS value.
    public static func display(rms: Double) -> Double {
        guard rms.isFinite, rms > 0 else { return 0 }
        let db = 20 * log10(rms)
        let t = (db - floorDb) / (ceilingDb - floorDb)
        return min(1, max(0, t))
    }

    /// The same without the noise of a room, which stays at zero: what stands
    /// still in silence stands still.
    public static func voice(rms: Double) -> Double { max(0, (display(rms: rms) - 0.05) / 0.95) }

    /// Whether a level is worth telling, `since` milliseconds after the last
    /// one, `last`. Each redraws the interface: thirty a second for a voice,
    /// one a second for silence, which a dead microphone is noticed by.
    static func isNews(_ rms: Double, last: Double, since: Double) -> Bool {
        since >= (display(rms: rms) == 0 && display(rms: last) == 0 ? 1000 : 33)
    }
}
