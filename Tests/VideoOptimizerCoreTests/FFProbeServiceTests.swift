// FFProbeServiceTests.swift - JSON decoding, especially the stream-shape quirks
// that decide which video the whole planner optimises.

import Foundation
import Testing
@testable import VideoOptimizerCore

@Suite("FFProbeService")
struct FFProbeServiceTests {
    private let service = FFProbeService()

    /// Real MKVs can carry cover art as additional "video" streams after the movie.
    /// Decoding used to let the last one win, so MediaInfo described a 600px JPEG
    /// and the planner chose a CRF/resolution for cover art while ffmpeg encoded
    /// the actual 1080p movie.
    @Test("attached cover art does not replace the real video stream")
    func attachedPictureIsIgnored() throws {
        let json = """
        {
          "streams": [
            {"index": 0, "codec_type": "video", "codec_name": "h264", "width": 1920, "height": 1080,
             "pix_fmt": "yuv420p", "avg_frame_rate": "24/1", "r_frame_rate": "24/1", "bit_rate": "8000000",
             "duration": "120", "disposition": {"default": 1}},
            {"index": 1, "codec_type": "audio", "codec_name": "ac3", "channels": 6,
             "channel_layout": "5.1(side)", "bit_rate": "640000"},
            {"index": 8, "codec_type": "video", "codec_name": "mjpeg", "width": 600, "height": 882,
             "pix_fmt": "yuvj444p", "disposition": {"default": 0, "attached_pic": 1}},
            {"index": 9, "codec_type": "video", "codec_name": "mjpeg", "width": 120, "height": 176,
             "pix_fmt": "yuvj444p", "disposition": {"default": 0, "attached_pic": 1}}
          ],
          "format": {"filename": "/tmp/cover.mkv", "duration": "120", "size": "120000000", "bit_rate": "8000000"}
        }
        """

        let raw = try JSONDecoder().decode(FFProbeService.FFProbeJSON.self, from: Data(json.utf8))
        let media = try service.parse(raw)
        #expect(media.video.codecName == "h264")
        #expect(media.video.width == 1920)
        #expect(media.video.height == 1080)
        #expect(media.audios.count == 1)
    }
}
