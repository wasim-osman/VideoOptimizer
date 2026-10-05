# Third-party licenses

VideoOptimizer's own source (everything under `Sources/` and `Tests/`) is MIT-licensed —
see [LICENSE](LICENSE).

**The DMG release additionally bundles ffmpeg and ffprobe, with their codec libraries linked in statically**, so
that the app works without requiring Homebrew. Those binaries are separate programs,
unmodified builds of public upstream projects, and are not covered by VideoOptimizer's MIT
licence. This file lists what is bundled, at what version, under what licence, with the
licence's own text alongside it in [`licenses/`](licenses/).

If you build with `./package.sh --no-ffmpeg`, none of this is bundled and the app requires
a system ffmpeg instead (`brew install ffmpeg`) — see the README.

## Why this triggers GPL/LGPL obligations

FFmpeg itself, as bundled here, is built with `--enable-gpl` and links x264 and x265, which
are GPL-2.0-or-later. Distributing that binary means distributing GPL-licensed object code,
which carries obligations independent of how it is linked (statically or, as here,
statically, as here): the licence text must accompany the binary, and the corresponding source must
be made available. This project satisfies that by:

- including each project's exact licence text in [`licenses/`](licenses/);
- building every component from pristine, unmodified upstream sources at pinned versions with
  [`scripts/build-ffmpeg.sh`](scripts/build-ffmpeg.sh) — no VideoOptimizer-specific patches to any of them;
- pointing at the exact upstream source for every version listed, so the corresponding
  source is a version-controlled tag away, not a request that has to be fulfilled by hand.

If you need the source made available a different way (e.g. shipped alongside a specific
release artifact), open an issue and it will be provided.

## Bundled components

| Component | Version | Licence | Source |
|---|---|---|---|
| [FFmpeg](https://ffmpeg.org/) | 8.1.2 | GPL-2.0-or-later (this build: `--enable-gpl --enable-version3`) | <https://github.com/FFmpeg/FFmpeg/releases/tag/n8.1.2> |
| [x264](https://www.videolan.org/developers/x264.html) | commit b35605ac (r3222) | GPL-2.0-or-later | <https://code.videolan.org/videolan/x264> |
| [x265](https://github.com/Multicorewareinc/x265) | 4.2 | GPL-2.0-or-later | <https://bitbucket.org/multicoreware/x265_git> |
| [SVT-AV1](https://gitlab.com/AOMediaCodec/SVT-AV1) | 4.1.0 | BSD-3-Clause | <https://gitlab.com/AOMediaCodec/SVT-AV1/-/tags> |
| [dav1d](https://code.videolan.org/videolan/dav1d) | 1.5.3 | BSD-2-Clause | <https://code.videolan.org/videolan/dav1d> |
| [Opus](https://www.opus-codec.org/) | 1.6.1 | BSD-3-Clause | <https://gitlab.xiph.org/xiph/opus> |
| [libvmaf](https://github.com/Netflix/vmaf) | 3.2.0 | BSD-2-Clause-Patent | <https://github.com/Netflix/vmaf> |

Versions are pinned in [`scripts/build-ffmpeg.sh`](scripts/build-ffmpeg.sh), which downloads each
source, verifies its checksum (or git commit), and builds it for macOS 14. Check
`Contents/Resources/bin/ffmpeg -buildconf` inside a release's `.app` for the exact flags. The
build also links the system's zlib, bzip2 and iconv, which ship with macOS.

## Not bundled

The app does not link, statically or dynamically, against any of the above from Swift code
— `VideoOptimizerCore` shells out to the `ffmpeg`/`ffprobe` executables as separate
processes (see README "Bundling ffmpeg" for why). None of these licences apply to
`Sources/` or `Tests/`.
