#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT_DIR}"

USE_PGO=0
for arg in "$@"; do
    case "${arg}" in
        --pgo) USE_PGO=1 ;;
        *) echo "usage: $0 [--pgo]" >&2; exit 2 ;;
    esac
done

BLOOD_CPU="${BLOOD_CPU:-apple-m1}"
VERSION="${VERSION:-0.2.0}"
BUILD="${BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
if [ -z "${SIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY="${DEVELOPER_ID_APPLICATION:-$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)}"
    SIGN_IDENTITY="${SIGN_IDENTITY:--}"
fi
BUILD_DIR="${ROOT_DIR}/build"
APP_OUT="${BUILD_DIR}/Sigil.app"
APP_STAGE="${BUILD_DIR}/Sigil.app.staging"
BIN_OUT="${BUILD_DIR}/sigil-release"
ENTITLEMENTS="${ROOT_DIR}/Resources/Sigil.entitlements"

mkdir -p "${BUILD_DIR}"

if [ ! -f "${ROOT_DIR}/Resources/Sigil.icns" ]; then
    "${ROOT_DIR}/scripts/make_icon.sh"
fi

if [ "${USE_PGO}" -eq 1 ]; then
    PGO_RAW="${BUILD_DIR}/pgo-raw"
    PGO_DATA="${BUILD_DIR}/sigil.profdata"
    rm -rf "${PGO_RAW}" "${PGO_DATA}"
    mkdir -p "${PGO_RAW}"

    echo "pgo: building instrumented binary (BLOOD_CPU=${BLOOD_CPU})"
    BLOOD_CPU="${BLOOD_CPU}" blood build sigil.main --release --lto=thin --pgo="generate=${PGO_RAW}" -o "${BUILD_DIR}/sigil-pgo-gen"

    echo "pgo: collecting representative workload profile"
    "${BUILD_DIR}/sigil-pgo-gen" --seed-demo --screenshot "${BUILD_DIR}/pgo-root.png"
    "${BUILD_DIR}/sigil-pgo-gen" --seed-demo --query "s" --screenshot "${BUILD_DIR}/pgo-results.png"
    "${BUILD_DIR}/sigil-pgo-gen" --seed-demo --query "100 km in mi" --screenshot "${BUILD_DIR}/pgo-calc.png"
    "${BUILD_DIR}/sigil-pgo-gen" --seed-demo --query "s" --actions --screenshot "${BUILD_DIR}/pgo-actions.png"
    "${BUILD_DIR}/sigil-pgo-gen" --seed-demo --emoji-picker --screenshot "${BUILD_DIR}/pgo-emoji.png"
    "${BUILD_DIR}/sigil-pgo-gen" --seed-demo --calc-history --screenshot "${BUILD_DIR}/pgo-calc-history.png"
    "${BUILD_DIR}/sigil-pgo-gen" --bench-open

    shopt -s nullglob
    prof_files=("${PGO_RAW}"/*.profraw)
    shopt -u nullglob
    if [ "${#prof_files[@]}" -eq 0 ]; then
        echo "pgo: no .profraw files produced in ${PGO_RAW}" >&2
        exit 1
    fi
    xcrun llvm-profdata merge -output="${PGO_DATA}" "${prof_files[@]}"

    echo "pgo: building final optimized binary"
    BLOOD_CPU="${BLOOD_CPU}" blood build sigil.main --release --lto=thin --pgo="use=${PGO_DATA}" -o "${BIN_OUT}"
    rm -f "${BUILD_DIR}"/pgo-*.png
else
    echo "release: building with --release --lto=thin (BLOOD_CPU=${BLOOD_CPU})"
    BLOOD_CPU="${BLOOD_CPU}" blood build sigil.main --release --lto=thin -o "${BIN_OUT}"
fi

bad_libs="$(otool -L "${BIN_OUT}" | tail -n +2 | awk '{ print $1 }' | grep -Ev '^(/System/Library/|/usr/lib/)' || true)"
if [ -n "${bad_libs}" ]; then
    echo "disallowed dylib in ${BIN_OUT}: ${bad_libs}" >&2
    exit 1
fi

rm -rf "${APP_STAGE}"
mkdir -p "${APP_STAGE}/Contents/MacOS" "${APP_STAGE}/Contents/Resources/Fonts"

cp "${BIN_OUT}" "${APP_STAGE}/Contents/MacOS/Sigil"
chmod 755 "${APP_STAGE}/Contents/MacOS/Sigil"
cp -R "${ROOT_DIR}/Resources/Fonts/"* "${APP_STAGE}/Contents/Resources/Fonts/"
cp "${ROOT_DIR}/Resources/Sigil.icns" "${APP_STAGE}/Contents/Resources/Sigil.icns"

cat > "${APP_STAGE}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Sigil</string>
    <key>CFBundleIconFile</key>
    <string>Sigil</string>
    <key>CFBundleIdentifier</key>
    <string>com.sndrgrdn.sigil</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Sigil</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD}</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>Sigil uses System Events when you trigger Toggle Dark Mode.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>LSEnvironment</key>
    <dict>
        <key>MallocLargeCache</key>
        <string>0</string>
    </dict>
</dict>
</plist>
PLIST

if [ "${SIGN_IDENTITY}" = "-" ]; then
    codesign --force --deep --sign - "${APP_STAGE}"
else
    codesign --force --deep --options runtime --timestamp \
        --entitlements "${ENTITLEMENTS}" \
        --sign "${SIGN_IDENTITY}" "${APP_STAGE}"
fi
codesign --verify --deep --strict "${APP_STAGE}"

rm -rf "${APP_OUT}"
mv "${APP_STAGE}" "${APP_OUT}"
echo "ok: bundled and signed ${APP_OUT}"
