lock:
    blood pkg lock

load:
    blood load .

check:
    blood check

test *args:
    blood test {{args}}

lint *args='pkg/sigil apps/':
    blood lint {{args}}

verify: check test lint

build-dev:
    mkdir -p build
    blood build sigil.main --dev -o build/sigil

build:
    mkdir -p build
    BLOOD_CPU="${BLOOD_CPU:-apple-m1}" blood build sigil.main --release --lto=thin -o build/sigil

icon:
    ./scripts/make_icon.sh

bundle:
    ./scripts/bundle.sh

bundle-pgo:
    ./scripts/bundle.sh --pgo

install: bundle-pgo
    rm -rf /Applications/Sigil.app.staging
    ditto build/Sigil.app /Applications/Sigil.app.staging
    rm -rf /Applications/Sigil.app
    mv /Applications/Sigil.app.staging /Applications/Sigil.app
    @echo "ok: installed /Applications/Sigil.app"

otool-check: build
    @bad=$(otool -L build/sigil | tail -n +2 | awk '{ print $1 }' | grep -Ev '^(/System/Library/|/usr/lib/)' || true); \
    if [ -n "$bad" ]; then echo "disallowed dylib in build/sigil: $bad"; exit 1; fi
    @echo "ok: otool-check (system libraries only)"

asan-macos:
    blood test --asan pkg/sigil/macos

ubsan-macos:
    blood test --ubsan pkg/sigil/macos

scrub-test:
    BLOOD_RT_SCRUB=1 BLOOD_RT_NOCACHE=1 blood test

lockdep-test:
    BLOOD_RT_LOCKDEP=strict blood test

guard-test:
    blood test --guard=underflow

bench:
    blood bench

profile-static:
    blood profile sigil.main --static
    blood profile sigil.main --prove

profile-alloc:
    blood profile sigil.main --alloc --heap-live --no-checksum -- --bench-open

golden-update:
    mkdir -p tests/goldens
    ./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --emoji-picker --screenshot tests/goldens/emoji.png
    ./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --query "s" --screenshot tests/goldens/results.png

golden-check:
    mkdir -p build/goldens-actual
    ./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --emoji-picker --screenshot build/goldens-actual/emoji.png
    ./build/Sigil.app/Contents/MacOS/Sigil --seed-demo --query "s" --screenshot build/goldens-actual/results.png
    ./build/Sigil.app/Contents/MacOS/Sigil --diff-png tests/goldens/emoji.png build/goldens-actual/emoji.png
    ./build/Sigil.app/Contents/MacOS/Sigil --diff-png tests/goldens/results.png build/goldens-actual/results.png

package-release version:
    ./scripts/package-release.sh {{version}}

release-gates: verify asan-macos ubsan-macos lockdep-test guard-test bench bundle-pgo golden-check
