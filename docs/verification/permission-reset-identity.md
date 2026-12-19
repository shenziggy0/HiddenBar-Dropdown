# Verification: reset permissions only when signing identity changes

The Direct launch path used to treat every overwrite as a new install, because it compared version, build, inode and modification time. It now records Bundle ID, CDHash, team ID and signing identifier, and resets Accessibility and Screen Recording only when one of those values changes. The tests inject identities and never call `tccutil`.

## Identity and launch decision tests

On Linux with Swift 6.1.2, compile `hidden/Common/AppDefaults.swift` with the identity and installation tests. The runner never reads a real signature and never resets a privacy grant.

```bash
export runner=$(mktemp)
cat > "$runner" <<'RUN'
set -eo pipefail
export PATH="/usr/share/swift/usr/bin:$PATH"
out=$(mktemp -d)
tests="$out/InstallTests.swift"
{
    echo 'import XCTest'
    sed -n '/^final class CodeSigningIdentityTests/,$p' HiddenBarTests/AccessibilityPermissionTests.swift
} > "$tests"
{
    echo 'import XCTest'
    echo 'XCTMain(['
    echo '  testCase(['
    awk '/^final class InstallationPermissionResetTests/ { exit } /^    func test_/ { name=$2; sub(/\(\).*/, "", name); printf "    (\"%s\", CodeSigningIdentityTests.%s),\n", name, name }' "$tests"
    echo '  ]),'
    echo '  testCase(['
    awk 'BEGIN { on=0 } /^final class InstallationPermissionResetTests/ { on=1 } on && /^    func test_/ { name=$2; sub(/\(\).*/, "", name); printf "    (\"%s\", InstallationPermissionResetTests.%s),\n", name, name }' "$tests"
    echo '  ]),'
    echo '])'
} > "$out/main.swift"
swiftc -use-ld=lld hidden/Common/AppDefaults.swift "$tests" "$out/main.swift" -o "$out/tests"
"$out/tests" | grep -E 'failed \(|Executed [0-9]+ tests' | sed -E 's/ in [0-9.]+ .*//;s/ \([0-9.]+ seconds\)//;s/^\s+//' | uniq
RUN
```

```text
Command: bash "$runner"
Exit: 0
Output:
Executed 7 tests, with 0 failures (0 unexpected)
Executed 14 tests, with 0 failures (0 unexpected)
Verdict: PASS
```

## Negative control

Removing the identity comparison makes every eligible launch reset again. The helper restored the guard before the final run.

```bash
bash scripts/negctl.sh 'bash "$runner"' "sed -i '/guard identity.requiresReset(comparedTo: previous) else { return \\[\\] }/d' hidden/Common/AppDefaults.swift"
```

```text
Command: bash "$runner"
Exit: 1
Output:
hidden/Common/AppDefaults.swift:108:13: warning: initialization of immutable value 'previous' was never used; consider replacing with assignment to '_' or removing it
Executed 7 tests, with 0 failures (0 unexpected)
Test Case 'InstallationPermissionResetTests.test_onlyResetsTwoServicesOnceAndKeepsSettings' failed
Test Case 'InstallationPermissionResetTests.test_sameSignatureReplacementDoesNotReset' failed
Test Case 'InstallationPermissionResetTests.test_cdhashChangeResetsOnce' failed
Test Case 'InstallationPermissionResetTests.test_teamAndSigningIdentifierChangesReset' failed
Test Case 'InstallationPermissionResetTests.test_legacyInstallationRecordResetsOnceThenTracksSignature' failed
Executed 7 tests, with 7 failures (0 unexpected)
Executed 14 tests, with 7 failures (0 unexpected)
Verdict: RED, as expected
```

```text
Command: bash "$runner"
Exit: 0
Output:
Executed 7 tests, with 0 failures (0 unexpected)
Executed 14 tests, with 0 failures (0 unexpected)
Verdict: PASS
```

## Repository checks

```text
Command: CHECK_PR_TITLE='fix(permissions): reset only when signing identity changes' CHECK_PR_BODY='no-board-row: audit asked to stop resetting grants on every overwrite install' bash scripts/check.sh
Exit: 0
Output:
== owners (CI-05)
owners: 49 paths, all have a row
== secret scan (BLD-06)
secret-scan: 551 tracked files, no secret found
== tenant leak (BLD-06)
check-no-tenant-leak: PASS (543 tracked files, 0 leaks)
== PR shape (PLAN-04, VER-02 to VER-05, MRG-02, REL-01, BLD-02)
ok    title is a conventional commit subject
ok    proof: docs/verification/permission-reset-identity.md has Exit, Output, Verdict: RED and a negative control
ok    board: no-board-row line with a reason
ok    dashes: none in added lines
ok    shellcheck: no shell script changed
ok    evidence: the body links no evidence branch
ok    changelog: CHANGELOG.md adds tagged Unreleased entries
ok    mirror: neither AGENTS.md nor TEAM-WORKFLOW.md changed
pr-shape: 0 failed
check: all clear
Verdict: PASS
```

## Not proven

Linux cannot run the Xcode schemes, AppKit, Security.framework signing reads, or macOS privacy resets. On macOS, install a Direct build in Applications, grant both permissions, quit, replace the app with another copy of the same signed build, and confirm both grants still work. Then replace it with a build whose CDHash changed and confirm only this app's Accessibility and Screen Recording grants need reauthorization. Saved Hide choices and hotkeys should survive both replacements.

## Rollback

Reverting the launch hook restores the old inode and timestamp check. A reset already performed cannot be undone by reverting code. Grant the desired permissions again in System Settings. No real privacy settings changed during these tests.
