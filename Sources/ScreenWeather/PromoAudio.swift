import AVFoundation
import Foundation

/// シーンの展開と完全同期するオリジナル Lo-fi Chill / City Pop 風 BGM ジェネレーター（著作権フリー・ステレオ 44.1kHz）
enum PromoAudio {
    static let sampleRate: Double = 44_100

    static func generateStereoPCM(duration: Double) -> (left: [Float], right: [Float]) {
        let totalSamples = Int(duration * sampleRate)
        var left = Array(repeating: Float(0), count: totalSamples)
        var right = Array(repeating: Float(0), count: totalSamples)

        let bpm: Double = 80.0
        let beatSec = 60.0 / bpm         // 0.75s
        let barSec = beatSec * 4.0       // 3.00s

        func midiToHz(_ m: Int) -> Double {
            440.0 * pow(2.0, (Double(m) - 69.0) / 12.0)
        }

        // コード進行（住宅街: 温かい Lo-fi Cmaj / ネオン街: アーバンな深夜ジャズ Ebmaj）
        let residentialChords: [(bass: Int, notes: [Int])] = [
            (41, [53, 57, 60, 64, 67]), // Fmaj9
            (40, [52, 55, 59, 62, 67]), // Em7
            (38, [50, 53, 57, 60, 64]), // Dm9
            (36, [48, 52, 55, 59, 62])  // Cmaj9
        ]
        let neonChords: [(bass: Int, notes: [Int])] = [
            (41, [53, 56, 60, 63, 67]), // Fm9
            (34, [53, 56, 58, 62, 67]), // Bb13
            (39, [51, 55, 58, 62, 65]), // Ebmaj9
            (36, [51, 55, 58, 62, 67])  // Cm9
        ]

        // 1. Rhodes エレピ & 温かいサブベースを小節ごとにレンダリング
        let numBars = Int(ceil(duration / barSec))
        for bar in 0..<numBars {
            let barStart = Double(bar) * barSec
            let isNeon = barStart >= 27.6
            let isEndCard = barStart >= 45.0
            let prog = isNeon ? neonChords : residentialChords
            let chord = isEndCard ? neonChords[2] : prog[bar % prog.count]

            let chordLen = isEndCard ? (duration - barStart) : (barSec + 0.45)

            // エレピの各和音をわずかにストラム（26msずつずらして人間味を出す）
            for (nIdx, midi) in chord.notes.enumerated() {
                let noteStart = barStart + Double(nIdx) * 0.026
                let freq = midiToHz(midi)
                let pan = -0.35 + 0.70 * (Double(nIdx) / Double(max(1, chord.notes.count - 1)))
                let gainL = Float(cos((pan + 1.0) * .pi * 0.25))
                let gainR = Float(sin((pan + 1.0) * .pi * 0.25))
                let amp: Double = isEndCard ? 0.085 : 0.072

                let s0 = max(0, Int(noteStart * sampleRate))
                let s1 = min(totalSamples, Int((noteStart + chordLen) * sampleRate))
                for s in s0..<s1 {
                    let lt = Double(s - s0) / sampleRate
                    let attack = min(1.0, lt / 0.018)
                    let decay = exp(-lt * (isEndCard ? 0.42 : 0.68))
                    let env = attack * decay
                    // ほのかな Rhodes トレモロ
                    let trem = 0.92 + 0.08 * sin(2.0 * .pi * 3.4 * lt + Double(nIdx))
                    let fundamental = sin(2.0 * .pi * freq * lt)
                    let h2 = 0.14 * exp(-lt * 3.2) * sin(2.0 * .pi * freq * 2.0 * lt)
                    let tine = 0.035 * exp(-lt * 18.0) * sin(2.0 * .pi * freq * 4.0 * lt)
                    let sample = Float((fundamental + h2 + tine) * env * trem * amp)
                    left[s] += sample * gainL
                    right[s] += sample * gainR
                }
            }

            // 丸いサブベース（1拍目と3.5拍目に軽く刻む）
            let bassHits: [(offset: Double, len: Double, amp: Double)] = isEndCard
                ? [(0.0, chordLen, 0.14)]
                : [(0.0, beatSec * 2.4, 0.15), (beatSec * 2.5, beatSec * 1.4, 0.11)]
            let bassHz = midiToHz(chord.bass)
            for hit in bassHits {
                let start = barStart + hit.offset
                let s0 = max(0, Int(start * sampleRate))
                let s1 = min(totalSamples, Int((start + hit.len) * sampleRate))
                for s in s0..<s1 {
                    let lt = Double(s - s0) / sampleRate
                    let attack = min(1.0, lt / 0.025)
                    let release = min(1.0, max(0.0, (hit.len - lt) / 0.08))
                    let env = attack * release * exp(-lt * 0.45)
                    let v = Float((sin(2.0 * .pi * bassHz * lt) + 0.12 * sin(2.0 * .pi * bassHz * 2.0 * lt)) * env * hit.amp)
                    left[s] += v
                    right[s] += v
                }
            }
        }

        // 2. Act 3（雪の夜: 18s〜27.2s）の繊細なベル系アルペジオ + Act 4（ネオン街: 29s〜44s）のアーバン・メロディ
        let snowNotes: [(t: Double, midi: Int)] = [
            (18.00, 76), (18.75, 79), (19.50, 81), (20.25, 79),
            (21.00, 76), (21.75, 74), (22.50, 72), (23.25, 76),
            (24.00, 79), (24.75, 83), (25.50, 81), (26.25, 79)
        ]
        for item in snowNotes {
            let freq = midiToHz(item.midi)
            let s0 = max(0, Int(item.t * sampleRate))
            let s1 = min(totalSamples, Int((item.t + 1.8) * sampleRate))
            for s in s0..<s1 {
                let lt = Double(s - s0) / sampleRate
                let env = min(1.0, lt / 0.01) * exp(-lt * 2.4)
                let v = Float((sin(2.0 * .pi * freq * lt) + 0.18 * exp(-lt * 7.0) * sin(2.0 * .pi * freq * 3.0 * lt)) * env * 0.055)
                left[s] += v * 0.85
                right[s] += v * 1.10
            }
        }

        let neonMelody: [(t: Double, midi: Int, dur: Double)] = [
            (29.25, 75, 1.1), (30.375, 74, 0.7), (31.125, 72, 1.4),
            (32.625, 70, 0.9), (33.75, 72, 1.2), (35.25, 75, 1.3),
            (36.75, 77, 0.9), (37.875, 75, 1.0), (39.00, 74, 1.4),
            (40.50, 72, 1.1), (41.625, 70, 0.9), (42.75, 75, 1.8)
        ]
        for item in neonMelody {
            let freq = midiToHz(item.midi)
            let s0 = max(0, Int(item.t * sampleRate))
            let s1 = min(totalSamples, Int((item.t + item.dur) * sampleRate))
            for s in s0..<s1 {
                let lt = Double(s - s0) / sampleRate
                let env = min(1.0, lt / 0.02) * exp(-lt * 1.35)
                let vib = 1.0 + 0.0025 * sin(2.0 * .pi * 5.2 * lt)
                let v = Float((sin(2.0 * .pi * freq * vib * lt) + 0.12 * sin(2.0 * .pi * freq * 2.0 * lt)) * env * 0.052)
                left[s] += v * 1.08
                right[s] += v * 0.88
            }
        }

        // 3. ソフトな Lo-fi ドラムグルーヴ（2.25s 〜 44.5s）
        var rng: UInt64 = 0x9E3779B97F4A7C15
        func nextWhite() -> Double {
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return (Double(Int64(bitPattern: rng) >> 33) / Double(1 << 30))
        }

        let totalEighths = Int(duration / (beatSec * 0.5))
        for eighth in 0..<totalEighths {
            let swing = (eighth % 2 == 1) ? 0.022 : 0.0
            let t = Double(eighth) * (beatSec * 0.5) + swing
            if t < 2.25 || t > 44.5 { continue }
            // クロスフェード周辺はドラムをすっと抜く
            if t > 27.0 && t < 28.5 { continue }

            let stepInBar = eighth % 8
            // Kick on 0, 5 (and soft ghost on 3 in neon)
            if stepInBar == 0 || stepInBar == 5 {
                let s0 = max(0, Int(t * sampleRate))
                let s1 = min(totalSamples, s0 + Int(0.24 * sampleRate))
                let kickAmp: Double = (stepInBar == 0) ? 0.22 : 0.16
                var phase: Double = 0
                for s in s0..<s1 {
                    let lt = Double(s - s0) / sampleRate
                    let freq = 44.0 + 82.0 * exp(-lt * 24.0)
                    phase += 2.0 * .pi * freq / sampleRate
                    let env = min(1.0, lt / 0.004) * exp(-lt * 13.0)
                    let v = Float(sin(phase) * env * kickAmp)
                    left[s] += v
                    right[s] += v
                }
            }

            // Soft brushed snare on beats 2 & 4 (step 2, 6)
            if stepInBar == 2 || stepInBar == 6 {
                let s0 = max(0, Int(t * sampleRate))
                let s1 = min(totalSamples, s0 + Int(0.16 * sampleRate))
                var lp: Double = 0
                for s in s0..<s1 {
                    let lt = Double(s - s0) / sampleRate
                    let n = nextWhite()
                    lp = lp * 0.72 + n * 0.28
                    let body = sin(2.0 * .pi * 190.0 * lt) * exp(-lt * 28.0) * 0.35
                    let env = min(1.0, lt / 0.003) * exp(-lt * 20.0)
                    let v = Float((lp + body) * env * 0.095)
                    left[s] += v
                    right[s] += v
                }
            }

            // Subtle closed hi-hat on 8ths
            let s0 = max(0, Int(t * sampleRate))
            let s1 = min(totalSamples, s0 + Int(0.045 * sampleRate))
            var prevN: Double = 0
            let hatAmp: Double = (stepInBar % 2 == 0) ? 0.022 : 0.014
            for s in s0..<s1 {
                let lt = Double(s - s0) / sampleRate
                let n = nextWhite()
                let hp = n - prevN * 0.85
                prevN = n
                let env = exp(-lt * 65.0)
                let v = Float(hp * env * hatAmp)
                left[s] += v * 0.92
                right[s] += v * 1.08
            }
        }

        // 4. 雨のシーン（0〜17.8s, 28〜31.5s）にごく控えめな優しい雨音アンビエント
        var rainLpL: Double = 0
        var rainLpR: Double = 0
        for s in 0..<totalSamples {
            let t = Double(s) / sampleRate
            var rainGain: Double = 0
            if t < 18.0 {
                rainGain = min(1.0, t / 1.5) * min(1.0, max(0.0, (18.0 - t) / 1.8))
            } else if t >= 27.8 && t <= 32.0 {
                rainGain = min(1.0, (t - 27.8) / 0.8) * min(1.0, max(0.0, (32.0 - t) / 1.4))
            }
            if rainGain > 0.001 {
                rainLpL = rainLpL * 0.84 + nextWhite() * 0.16
                rainLpR = rainLpR * 0.84 + nextWhite() * 0.16
                left[s] += Float(rainLpL * 0.024 * rainGain)
                right[s] += Float(rainLpR * 0.024 * rainGain)
            }
        }

        // 5. 心地よい空間感のためのシンプルなステレオディレイ（リバーブ風）
        let delayL = Int(0.375 * sampleRate) // 8分音符
        let delayR = Int(0.5625 * sampleRate) // 付点8分
        var outL = left
        var outR = right
        for s in 0..<totalSamples {
            if s >= delayL {
                outL[s] += outR[s - delayL] * 0.22
            }
            if s >= delayR {
                outR[s] += outL[s - delayR] * 0.20
            }
        }

        // 6. マスターフェードイン・フェードアウト＆ソフトクリッピング（tanh）
        for s in 0..<totalSamples {
            let t = Double(s) / sampleRate
            let fadeIn = min(1.0, t / 1.0)
            let fadeOut = min(1.0, max(0.0, (duration - t) / 2.2))
            let master = Float(fadeIn * fadeOut * 0.92)
            outL[s] = tanh(outL[s] * master * 1.15)
            outR[s] = tanh(outR[s] * master * 1.15)
        }

        return (outL, outR)
    }

    /// 16-bit stereo WAV ファイルを書き出し、macOS 標準の afconvert で AAC (.m4a) に変換して返す
    static func writeM4A(left: [Float], right: [Float], to m4aURL: URL) -> Bool {
        let wavURL = m4aURL.deletingPathExtension().appendingPathExtension("wav")
        try? FileManager.default.removeItem(at: wavURL)
        try? FileManager.default.removeItem(at: m4aURL)

        let totalSamples = min(left.count, right.count)
        let dataSize = UInt32(totalSamples * 4)
        let chunkSize = UInt32(36) + dataSize
        let sr = UInt32(sampleRate)
        let byteRate = sr * 4

        var data = Data(capacity: 44 + Int(dataSize))
        func appendU32(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendU16(_ v: UInt16) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: "RIFF".utf8)
        appendU32(chunkSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendU32(16)
        appendU16(1) // PCM
        appendU16(2) // Stereo
        appendU32(sr)
        appendU32(byteRate)
        appendU16(4) // Block align
        appendU16(16) // Bits per sample
        data.append(contentsOf: "data".utf8)
        appendU32(dataSize)

        var pcm = [Int16](repeating: 0, count: totalSamples * 2)
        for i in 0..<totalSamples {
            let l = max(-1.0, min(1.0, left[i]))
            let r = max(-1.0, min(1.0, right[i]))
            pcm[i * 2] = Int16(l * 32767.0).littleEndian
            pcm[i * 2 + 1] = Int16(r * 32767.0).littleEndian
        }
        pcm.withUnsafeBytes { data.append(contentsOf: $0) }

        do {
            try data.write(to: wavURL)
        } catch {
            fputs("PromoAudio: failed to write WAV: \(error)\n", stderr)
            return false
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")
        proc.arguments = ["-f", "m4af", "-d", "aac", "-b", "192000", wavURL.path, m4aURL.path]
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            fputs("PromoAudio: afconvert failed: \(error)\n", stderr)
            try? FileManager.default.removeItem(at: wavURL)
            return false
        }
        try? FileManager.default.removeItem(at: wavURL)
        return proc.terminationStatus == 0
    }

    /// 映像のみの MP4 と AAC 音声 (.m4a) をパススルーで無劣化合成して最終 MP4 を書き出す
    static func mux(videoURL: URL, audioURL: URL, outputURL: URL) -> Bool {
        try? FileManager.default.removeItem(at: outputURL)
        let comp = AVMutableComposition()

        let vAsset = AVURLAsset(url: videoURL)
        let aAsset = AVURLAsset(url: audioURL)

        let vTracks = vAsset.tracks(withMediaType: .video)
        let aTracks = aAsset.tracks(withMediaType: .audio)
        guard let vSrc = vTracks.first, let aSrc = aTracks.first,
              let vDst = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let aDst = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            fputs("PromoAudio: missing video or audio track for muxing\n", stderr)
            return false
        }

        let dur = vAsset.duration
        do {
            try vDst.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: vSrc, at: .zero)
            let aDur = CMTimeMinimum(dur, aAsset.duration)
            try aDst.insertTimeRange(CMTimeRange(start: .zero, duration: aDur), of: aSrc, at: .zero)
        } catch {
            fputs("PromoAudio: insertTimeRange failed: \(error)\n", stderr)
            return false
        }

        guard let exporter = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else {
            return false
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .mp4

        let sem = DispatchSemaphore(value: 0)
        exporter.exportAsynchronously { sem.signal() }
        sem.wait()

        if exporter.status == .completed {
            return true
        } else {
            fputs("PromoAudio: mux export failed: \(exporter.error?.localizedDescription ?? "unknown")\n", stderr)
            return false
        }
    }
}
