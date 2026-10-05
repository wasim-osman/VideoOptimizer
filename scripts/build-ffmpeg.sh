#!/usr/bin/env bash
# build-ffmpeg.sh - builds a self-contained ffmpeg + ffprobe for macOS 14+, from pinned sources.
#
# Why not Homebrew's ffmpeg: Homebrew compiles against the newest macOS, so every binary and
# dylib it ships has minos 26 and refuses to start on macOS 14/15, contradicting the app's
# documented minimum. Here every codec library is built STATIC with MACOSX_DEPLOYMENT_TARGET
# set, ffmpeg links them in, and the result depends on system libraries only (nothing to
# relocate). The script verifies that, and fails the build otherwise.
#
# usage: scripts/build-ffmpeg.sh [prefix]     default prefix: .tools  (outputs <prefix>/bin/{ffmpeg,ffprobe})
set -euo pipefail

MIN_MACOS="${MIN_MACOS:-14.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PREFIX="${1:-$ROOT/.tools}"
case "$PREFIX" in /*) ;; *) PREFIX="$PWD/$PREFIX" ;; esac
CACHE="$ROOT/.tools-src"            # downloaded tarballs (gitignored)
WORK="$ROOT/.tools-build"           # build trees (gitignored)
DEPS="$WORK/deps"                   # static libs + headers, never shipped
JOBS="$(sysctl -n hw.ncpu)"

export MACOSX_DEPLOYMENT_TARGET="$MIN_MACOS"
export CFLAGS="-O2 -mmacosx-version-min=$MIN_MACOS"
export CXXFLAGS="$CFLAGS"
export LDFLAGS="-mmacosx-version-min=$MIN_MACOS"
export PKG_CONFIG_PATH="$DEPS/lib/pkgconfig"
export PKG_CONFIG_LIBDIR="$DEPS/lib/pkgconfig"   # ignore Homebrew's .pc files entirely
# Keep Homebrew's libraries off the include/link paths: they are built for macOS 26.
export PATH="$DEPS/bin:$PATH"

# Tarballs: file|url|sha256.  Git (GitLab archives are not byte-stable, so a tarball hash cannot be pinned): name|url|commit.
FFMPEG="ffmpeg-8.1.2.tar.xz|https://ffmpeg.org/releases/ffmpeg-8.1.2.tar.xz|464beb5e7bf0c311e68b45ae2f04e9cc2af88851abb4082231742a74d97b524c"
X265="x265_4.2.tar.gz|https://github.com/Multicorewareinc/x265/releases/download/4.2/x265_4.2.tar.gz|40b1ea0453e0309f0eba934e0ddf533f8f6295966679e8894e8f1c1c8d5e1210"
SVTAV1="svt-av1|https://gitlab.com/AOMediaCodec/SVT-AV1.git|c04f951541ad600e0d9c10836f2ab7b9bc69816d"
OPUS="opus-1.6.1.tar.gz|https://ftp.osuosl.org/pub/xiph/releases/opus/opus-1.6.1.tar.gz|6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1"
DAV1D="dav1d-1.5.3.tar.xz|https://downloads.videolan.org/pub/videolan/dav1d/1.5.3/dav1d-1.5.3.tar.xz|732010aa5ef461fa93355ed2c6c5fedb48ddc4b74e697eaabe8907eaeb943011"
VMAF="vmaf-3.2.0.tar.gz|https://github.com/Netflix/vmaf/archive/refs/tags/v3.2.0.tar.gz|a28f93f3b4fa65601be324587072e32a6a704a304ba7b1aec9b70b3f709bc1dc"
X264="x264|https://code.videolan.org/videolan/x264.git|b35605ace3ddf7c1a5d67a2eb553f034aef41d55"

mkdir -p "$CACHE" "$WORK" "$DEPS" "$PREFIX/bin"

for tool in cmake ninja meson pkg-config make; do
  command -v "$tool" >/dev/null || { echo "error: '$tool' is required (brew install cmake ninja meson pkg-config)"; exit 1; }
done
[ "$(uname -m)" = "arm64" ] || { echo "error: Apple Silicon only (x86 would also need nasm)"; exit 1; }

# fetch <spec> -> extracts into $WORK/<dir>, prints the dir
fetch() {
  local file url sha
  IFS='|' read -r file url sha <<<"$1"
  [ -f "$CACHE/$file" ] || curl -fsSL -o "$CACHE/$file" "$url"
  [ "$(shasum -a 256 "$CACHE/$file" | cut -d' ' -f1)" = "$sha" ] || { echo "error: checksum mismatch for $file" >&2; rm -f "$CACHE/$file"; exit 1; }
  local dir="$WORK/src-${file%%.tar*}"
  rm -rf "$dir"; mkdir -p "$dir"
  tar -xf "$CACHE/$file" -C "$dir" --strip-components=1
  echo "$dir"
}

# gitfetch <spec> -> shallow-fetches the exact pinned commit into $WORK/src-<name>, prints the dir
gitfetch() {
  local name url commit
  IFS='|' read -r name url commit <<<"$1"
  local dir="$WORK/src-$name"
  rm -rf "$dir"; mkdir -p "$dir"
  git -C "$dir" init -q
  git -C "$dir" fetch -q --depth 1 "$url" "$commit"
  git -C "$dir" checkout -q FETCH_HEAD
  [ "$(git -C "$dir" rev-parse HEAD)" = "$commit" ] || { echo "error: $name commit mismatch" >&2; exit 1; }
  echo "$dir"
}

# Static archives containing C++ need the C++ runtime on the link line; make the .pc say so.
add_cxx_runtime() {
  local pc="$DEPS/lib/pkgconfig/$1.pc"
  grep -q -- '-lc++' "$pc" || sed -i '' 's/^Libs:.*/& -lc++/' "$pc"
  grep -q -- '-lc++' "$pc" || { echo "error: could not add -lc++ to $pc" >&2; exit 1; }
}

log() { echo "==> $*"; }

log "opus"
d="$(fetch "$OPUS")"; ( cd "$d" && ./configure --prefix="$DEPS" --disable-shared --enable-static --disable-doc --disable-extra-programs >/dev/null && make -j"$JOBS" install >/dev/null )

log "dav1d"
d="$(fetch "$DAV1D")"; ( cd "$d" && meson setup build --prefix="$DEPS" --libdir=lib --default-library=static --buildtype=release -Denable_tools=false -Denable_tests=false >/dev/null && ninja -C build install >/dev/null )

log "libvmaf"
d="$(fetch "$VMAF")"; ( cd "$d/libvmaf" && meson setup build --prefix="$DEPS" --libdir=lib --default-library=static --buildtype=release -Denable_tests=false -Denable_docs=false >/dev/null && ninja -C build install >/dev/null )

log "x264"
d="$(gitfetch "$X264")"; ( cd "$d" && ./configure --prefix="$DEPS" --enable-static --disable-cli --disable-opencl --extra-cflags="$CFLAGS" --extra-ldflags="$LDFLAGS" >/dev/null && make -j"$JOBS" install >/dev/null )

log "SVT-AV1"
d="$(gitfetch "$SVTAV1")"; ( cd "$d" && cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$DEPS" -DCMAKE_OSX_DEPLOYMENT_TARGET="$MIN_MACOS" -DBUILD_SHARED_LIBS=OFF -DBUILD_APPS=OFF -DBUILD_TESTING=OFF >/dev/null && ninja -C build install >/dev/null )

log "x265 (8/10/12-bit combined, static)"
d="$(fetch "$X265")"
(
  cd "$d/source"
  # x265's own recipe: build 10/12-bit as extra libs, link them into the 8-bit one.
  for bd in 12 10; do
    cmake -S . -B "build$bd" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET="$MIN_MACOS" \
      -DHIGH_BIT_DEPTH=ON -DMAIN12=$([ $bd = 12 ] && echo ON || echo OFF) -DEXPORT_C_API=OFF -DENABLE_SHARED=OFF -DENABLE_CLI=OFF \
      -DCMAKE_POLICY_VERSION_MINIMUM=3.5 >/dev/null
    ninja -C "build$bd" >/dev/null
  done
  ln -sf "build12/libx265.a" libx265_main12.a; ln -sf "build10/libx265.a" libx265_main10.a
  cmake -S . -B build8 -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$DEPS" -DCMAKE_OSX_DEPLOYMENT_TARGET="$MIN_MACOS" \
    -DENABLE_SHARED=OFF -DENABLE_CLI=OFF -DEXTRA_LIB="x265_main10.a;x265_main12.a" -DEXTRA_LINK_FLAGS=-L. \
    -DLINKED_10BIT=ON -DLINKED_12BIT=ON -DCMAKE_POLICY_VERSION_MINIMUM=3.5 >/dev/null
  ninja -C build8 >/dev/null
  # Fold the extra-depth archives into one libx265.a so ffmpeg's link line stays simple.
  libtool -static -o libx265_all.a build8/libx265.a build10/libx265.a build12/libx265.a
  ninja -C build8 install >/dev/null
  cp libx265_all.a "$DEPS/lib/libx265.a"
)
# x265's .pc lists -lc++ implicitly; make sure the static link pulls in the C++ runtime.
add_cxx_runtime x265

# libvmaf's static archive contains C++ (svm.cpp) but its .pc omits the C++ runtime.
add_cxx_runtime libvmaf

log "ffmpeg"
d="$(fetch "$FFMPEG")"
(
  cd "$d"
  ./configure --prefix="$WORK/ffmpeg-out" --cc=clang \
    --enable-gpl --enable-version3 --disable-shared --enable-static \
    --enable-libx264 --enable-libx265 --enable-libsvtav1 --enable-libopus --enable-libdav1d --enable-libvmaf \
    --enable-videotoolbox --enable-audiotoolbox --enable-neon --enable-pthreads \
    --disable-ffplay --disable-doc --disable-debug --disable-autodetect --enable-zlib --enable-bzlib --enable-iconv \
    --pkg-config-flags="--static" \
    --extra-cflags="$CFLAGS" --extra-ldflags="$LDFLAGS" --extra-libs="-liconv -lz -lbz2 -lc++" >"$WORK/ffmpeg-configure.log" 2>&1 || { tail -30 "$WORK/ffmpeg-configure.log"; tail -20 ffbuild/config.log; exit 1; }
  make -j"$JOBS" >/dev/null
  cp ffmpeg ffprobe "$PREFIX/bin/"
)
strip -x "$PREFIX/bin/ffmpeg" "$PREFIX/bin/ffprobe"

log "verifying"
fail=0
for b in ffmpeg ffprobe; do
  f="$PREFIX/bin/$b"
  bad="$(otool -L "$f" | tail -n +2 | awk '{print $1}' | grep -vE '^(/usr/lib/|/System/)' || true)"
  [ -z "$bad" ] || { echo "error: $b links non-system libraries:"; echo "$bad"; fail=1; }
  minos="$(otool -l "$f" | awk '/minos/{print $2; exit}')"
  [ "$(printf '%s\n%s\n' "$minos" "$MIN_MACOS" | sort -V | tail -1)" = "$MIN_MACOS" ] || { echo "error: $b minos $minos > $MIN_MACOS"; fail=1; }
  echo "  $b: minos $minos, system libraries only"
done
[ "$fail" = 0 ] || exit 1
# Capture first: `grep -q` closing the pipe early would trip pipefail.
encoders="$("$PREFIX/bin/ffmpeg" -hide_banner -encoders 2>/dev/null)"
filters="$("$PREFIX/bin/ffmpeg" -hide_banner -filters 2>/dev/null)"
for enc in libx264 libx265 libsvtav1 libopus aac hevc_videotoolbox h264_videotoolbox; do
  grep -q " $enc " <<<"$encoders" || { echo "error: encoder $enc missing from build"; exit 1; }
done
grep -q " libvmaf " <<<"$filters" || { echo "error: libvmaf filter missing"; exit 1; }
echo "ok: $PREFIX/bin/ffmpeg"
