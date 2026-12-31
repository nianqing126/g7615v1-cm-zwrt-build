#!/usr/bin/env bash
# Reproducible ZWRT build script for ZTE ZXHN G7615 V1 CMCC (zte_g7615)
# Upstream stock profile only: Syzygy prod-single-104 dual-UBI layout.
# No DTS / mk / PCIe / WOE / caldata / network overrides are applied.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/build/zwrt}"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/out}"

ZWRT_REPO="${ZWRT_REPO:-https://github.com/fxfall/ZWRT.git}"
ZWRT_PINNED_COMMIT="6f5733ed361"
ZWRT_REF="${ZWRT_REF:-latest}"
JOBS="${JOBS:-$(nproc)}"

mkdir -p "$(dirname "$WORK_DIR")" "$OUT_DIR"

if [ ! -d "$WORK_DIR/.git" ]; then
    echo "==> Initializing ZWRT repo..."
    mkdir -p "$WORK_DIR"
    git -C "$WORK_DIR" init
    git -C "$WORK_DIR" remote add origin "$ZWRT_REPO"
fi

echo "==> Fetching ZWRT refs from $ZWRT_REPO ..."
git -C "$WORK_DIR" fetch origin --tags '+refs/heads/*:refs/remotes/origin/*'

case "$ZWRT_REF" in
  pinned|lock|locked)
    ZWRT_COMMIT="$ZWRT_PINNED_COMMIT"
    echo "==> Baseline: PINNED commit $ZWRT_COMMIT"
    ;;
  latest|next|master)
    ZWRT_COMMIT="$(git -C "$WORK_DIR" rev-parse refs/remotes/origin/master)"
    echo "==> Baseline: LATEST master HEAD $ZWRT_COMMIT"
    ;;
  *)
    ZWRT_COMMIT="${ZWRT_COMMIT:-$ZWRT_REF}"
    echo "==> Baseline: CUSTOM ref $ZWRT_COMMIT"
    ;;
esac

echo "==> Checking out ZWRT commit $ZWRT_COMMIT ..."
git -C "$WORK_DIR" checkout -f "$ZWRT_COMMIT"
git -C "$WORK_DIR" clean -fd -e dl -e .ccache

# Apply local patches (zwrt/patches/*.patch) on top of the upstream baseline.
# Re-applied on every run because checkout -f / clean -fd resets the tree.
if compgen -G "$ROOT_DIR/zwrt/patches/*.patch" > /dev/null; then
    echo "==> Applying local patches from zwrt/patches/ ..."
    for p in "$ROOT_DIR"/zwrt/patches/*.patch; do
        echo "    git apply $(basename "$p")"
        git -C "$WORK_DIR" apply --whitespace=nowarn "$p"
    done
fi

mkdir -p "$OUT_DIR"
echo "ZWRT_REF=$ZWRT_REF" > "$OUT_DIR/BASELINE.txt"
echo "ZWRT_COMMIT=$ZWRT_COMMIT" >> "$OUT_DIR/BASELINE.txt"
git -C "$WORK_DIR" log -1 --format='ZWRT_DATE=%cI%nZWRT_SUBJECT=%s' >> "$OUT_DIR/BASELINE.txt"

# Inject build date/time into /etc/openwrt_release and /usr/lib/os-release
# so LuCI "Firmware Version" page displays the exact build timestamp.
BUILD_STAMP="$(TZ=Asia/Shanghai date '+%Y-%m-%d %H:%M') CST"
if [[ "${FW_VERSION:-}" =~ ^v([0-9]{4})([0-9]{2})([0-9]{2})-([0-9]{2})([0-9]{2})$ ]]; then
    BUILD_STAMP="${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]} ${BASH_REMATCH[4]}:${BASH_REMATCH[5]} CST"
fi
BUILD_LABEL="Build ${BUILD_STAMP}"
RELEASE_T="$WORK_DIR/package/base-files/files/etc/openwrt_release"
if [ -f "$RELEASE_T" ] && ! grep -q '(Build ' "$RELEASE_T"; then
    sed -i "s|^\(DISTRIB_DESCRIPTION='.*\)'\$|\1 (${BUILD_LABEL})'|" "$RELEASE_T"
    echo "    release description: $RELEASE_T (${BUILD_LABEL})"
fi
OSREL_T="$WORK_DIR/package/base-files/files/usr/lib/os-release"
if [ -f "$OSREL_T" ] && ! grep -q '(Build ' "$OSREL_T"; then
    sed -i "s|^\(OPENWRT_RELEASE=.*\)\"\$|\1 (${BUILD_LABEL})\"|" "$OSREL_T"
    echo "    release metadata: $OSREL_T (${BUILD_LABEL})"
fi

cd "$WORK_DIR"

echo "==> Updating and installing feeds..."
./scripts/feeds update -a
./scripts/feeds install -a

echo "==> Configuring zte_g7615 (upstream stock Syzygy prod-single-104 profile)..."
cp "$ROOT_DIR/zwrt/defconfig" .config
rm -rf tmp
make defconfig

echo "==> Downloading sources..."
make download -j8

echo "==> Building ZWRT firmware with $JOBS jobs..."
make -j"$JOBS" || make -j1 V=s

BIN_DIR="$WORK_DIR/bin/targets/zte/zx279132"
echo "==> Firmware files in $BIN_DIR:"
ls -lh "$BIN_DIR"/* 2>/dev/null || true

find_img() {
    local f
    f=$(find "$BIN_DIR" -maxdepth 1 -type f -name "$1" | head -n1)
    if [ -z "$f" ]; then
        echo "ERROR: no file matching '$1' in $BIN_DIR" >&2
        echo "Available files:" >&2
        ls -1 "$BIN_DIR" >&2
        return 1
    fi
    echo "$f"
}

cp "$(find_img '*-initramfs.itb')" \
   "$OUT_DIR/g7615v1-cm-zwrt-initramfs.itb"
cp "$(find_img '*-squashfs-sysupgrade.bin')" \
   "$OUT_DIR/g7615v1-cm-zwrt-sysupgrade.bin"
cp "$(find_img '*.manifest')" \
   "$OUT_DIR/g7615v1-cm-zwrt.manifest"

(
    cd "$OUT_DIR"
    sha256sum \
        g7615v1-cm-zwrt-initramfs.itb \
        g7615v1-cm-zwrt-sysupgrade.bin \
        g7615v1-cm-zwrt.manifest > SHA256SUMS
)

echo "==> Build complete! Outputs in $OUT_DIR:"
ls -lh "$OUT_DIR"
