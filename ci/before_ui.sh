set -euo pipefail
name="iPhone SE (3rd generation) - ${PROJECT} small $$"
printf 'GITHUB_SHA=%s device=%s\n' "${GITHUB_SHA:-unknown}" "$name"
out=build/extra/small id_pattern='^[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}$'
[[ ! -e build/small.xcresult && ! -e build/small-shots && ! -e "$out" ]] || { echo 'error: existing small UI artifacts' >&2; exit 1; }
mkdir -p "$out"
udid=$(xcrun simctl create "$name" com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation) || { rc=$?; echo "error: cannot create $name" >&2; exit "$rc"; }
[[ $udid =~ $id_pattern ]] || { echo 'error: invalid new simulator ID' >&2; exit 1; }
trap 'xcrun simctl shutdown "$udid" >/dev/null 2>&1 || :; xcrun simctl delete "$udid" || :' EXIT
rc=0 export_rc=0 count=0
# Batch 57: the app failed to launch on a freshly created simulator, so wait for boot and retry that case once.
run_small() {
    xcrun simctl bootstatus "$udid" -b >/dev/null || echo 'warning: simulator boot wait failed' >&2
    rm -rf build/small.xcresult
    xcodebuild test -project "${PROJECT}.xcodeproj" -scheme "${PROJECT}UI" -destination "id=$udid" -only-testing:"${PROJECT}UITests/FlowUITests/testStoreLocales" -parallel-testing-enabled NO -resultBundlePath build/small.xcresult CODE_SIGNING_ALLOWED=NO 2>&1 |
        tee build/small.log | awk '/Test [Cc]ase .* (passed|failed|skipped)|[Ee]rror:|[Tt]esting failed|^[[:space:]]*Executed |^\*\* TEST /'
}
run_small || rc=$?
if (( rc )) && grep -qE 'failed to launch|Failed to get launch progress' build/small.log; then
    echo 'retry: simulator launch failure' >&2
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || :
    rc=0
    run_small || rc=$?
fi
python3 -I ci/export_shots.py build/small.xcresult build/small-shots >/dev/null || export_rc=$?
for lang in ja zh-Hans zh-Hant ko de fr es pt-BR; do
    for file in build/small-shots/flow-tackle-bottom-"$lang".png build/small-shots/store-"$lang"-{01-home,02-board,03-draft,07-waters,11-sonar}.png; do
        if [[ -f "$file" && -s "$file" && ! -L "$file" ]] && cp "$file" "$out/"; then ((++count)); else echo "error: missing or uncopied $file" >&2; fi
    done
done
printf 'small UI: test=%d export=%d screenshots=%d/48\n' "$rc" "$export_rc" "$count"
exit "$((rc ? rc : export_rc ? export_rc : count != 48))"
