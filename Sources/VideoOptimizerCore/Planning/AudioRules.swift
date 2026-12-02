// AudioRules.swift - Per-track copy-or-transcode decisions (spec §3.2).

import Foundation

public enum AudioAction: Sendable, Equatable {
    case copy
    case transcode(codec: String, bitrate: Int)
}

public struct AudioRules: Sendable {
    /// Above this many bits per second per channel, an already-lossy track is
    /// carrying more data than it needs (spec §3.2).
    static let perChannelCeiling: Double = 128_000

    public init() {}

    /// libopus validates the input channel layout against the Vorbis ordering it uses
    /// for mapping family -1/1. Layouts that are perfectly valid in an E-AC-3/TrueHD
    /// source — 5.1(side), 4.0, and others — make the encoder fail with EINVAL
    /// ("Invalid channel layout ... for specified mapping family -1"). This is the
    /// matching Vorbis layout for a given channel count, used to remap before encoding.
    public static func vorbisLayoutName(forChannels channels: Int) -> String? {
        switch channels {
        case 1: return "mono"
        case 2: return "stereo"
        case 3: return "3.0"
        case 4: return "quad"
        case 5: return "5.0"
        case 6: return "5.1"
        case 7: return "6.1"
        case 8: return "7.1"
        default: return nil
        }
    }

    /// Spec §3.2:
    ///   copy  if codec in {aac, opus, ac3, eac3} and bitrate_per_channel < 128k
    ///   transcode to AAC 192k stereo / 384k 5.1 (Opus if mkv) for lossless/large codecs
    ///   else copy
    public func action(for stream: MediaInfo.Audio, outputContainerIsMKV: Bool) -> AudioAction {
        let codec = stream.codecName.lowercased()
        let bitratePerChannel: Double = stream.channels > 0 && stream.bitrate > 0
            ? Double(stream.bitrate) / Double(stream.channels)
            : 0

        switch codec {
        case "aac", "opus", "ac3", "eac3":
            // An unknown bitrate is not evidence of waste — copy rather than guess,
            // since a needless lossy-to-lossy transcode costs a generation of quality.
            if bitratePerChannel == 0 || bitratePerChannel < Self.perChannelCeiling {
                return .copy
            }
            // Well above the ceiling (e.g. 640k AC-3 on stereo) there is real waste to
            // reclaim, and the saving outweighs the second generation of loss.
            let bitrate = stream.channels >= 6 ? 384_000 : 192_000
            return .transcode(codec: outputContainerIsMKV ? "libopus" : "aac", bitrate: bitrate)
        case "pcm", "pcm_s16le", "pcm_s24le", "pcm_s32le", "flac", "alac", "truehd", "dts", "dts_hd", "dtshd":
            let bitrate = stream.channels >= 6 ? 384_000 : 192_000
            let codec = outputContainerIsMKV ? "libopus" : "aac"
            return .transcode(codec: codec, bitrate: bitrate)
        default:
            return .copy
        }
    }
}