#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

version="${1:?usage: scripts/package-release.sh <version>}"
version="${version#v}"
profile="${NOTARYTOOL_PROFILE:-GaryNotary}"
identity="${DEVELOPER_ID_APPLICATION:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)}"
[[ -n "${identity}" ]] || { echo "no Developer ID Application identity; set DEVELOPER_ID_APPLICATION" >&2; exit 1; }

APP="build/Sigil.app"
zip="Sigil-${version}.zip"
build_num="$(git rev-list --count HEAD)"

echo "==> Building PGO + thin-LTO Sigil ${version} (build ${build_num}) with ${identity}"
VERSION="${version}" BUILD="${build_num}" SIGN_IDENTITY="${identity}" ./scripts/bundle.sh --pgo
codesign --verify --deep --strict "${APP}"

mkdir -p dist
rm -f dist/Sigil-*.zip dist/Sigil-*.zip.sha256 dist/sigil.rb
tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

echo "==> Notarizing with profile ${profile}"
ditto -c -k --keepParent "${APP}" "${tmp}/upload.zip"
xcrun notarytool submit "${tmp}/upload.zip" --keychain-profile "${profile}" --wait --output-format json >"${tmp}/result.json"
id="$(plutil -extract id raw "${tmp}/result.json")"
if [[ "$(plutil -extract status raw "${tmp}/result.json")" != "Accepted" ]]; then
    xcrun notarytool log "${id}" --keychain-profile "${profile}" >&2 || true
    echo "Apple did not accept submission ${id}" >&2
    exit 1
fi

xcrun stapler staple "${APP}"
xcrun stapler validate "${APP}"

ditto -c -k --keepParent "${APP}" "dist/${zip}"
(cd dist && shasum -a 256 "${zip}" >"${zip}.sha256")
sed -e "s/@VERSION@/${version}/" -e "s/@SHA256@/$(cut -d ' ' -f 1 "dist/${zip}.sha256")/" scripts/sigil.rb.template >dist/sigil.rb
! grep -q '@[A-Z0-9_]*@' dist/sigil.rb || { echo "dist/sigil.rb has an unfilled placeholder" >&2; exit 1; }

echo "==> Verifying shipping zip dist/${zip}"
ditto -x -k "dist/${zip}" "${tmp}/unpacked"
shipped="${tmp}/unpacked/Sigil.app"
codesign --verify --deep --strict "${shipped}"
spctl_out="$(spctl --assess --type execute --verbose=2 "${shipped}" 2>&1)"
echo "${spctl_out}"
[[ "${spctl_out}" == *"source=Notarized Developer ID"* ]] || {
    echo "Gatekeeper does not see a notarized Developer ID app in dist/${zip}" >&2
    exit 1
}

"${shipped}/Contents/MacOS/Sigil" --seed-demo --bench-open
echo "==> ok: dist/${zip} ($(du -h "dist/${zip}" | cut -f 1)), sha256=$(cut -d ' ' -f 1 "dist/${zip}.sha256")"
