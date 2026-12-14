# Verification for dropdown menu lifetime

The dropdown starts checking for a new menu as soon as it sends the Accessibility press. A visible menu survives the short timeout. A stalled request with no menu still ends. The tests use the production dropdown timing and a manual clock.

## Swift session tests

On Linux with Swift 6.1.2 and GNU sed, create a temporary XCTest entry point. The runner reports failed tests and the suite count. Use a disposable clean checkout for the negative control.

```bash
export runner=$(mktemp)
cat > "$runner" <<'RUN'
set -eo pipefail
out=$(mktemp -d)
tests=HiddenBarTests/PaletteRevealSessionTests.swift
{
    echo 'import XCTest'
    echo 'XCTMain([testCase(['
    sed -nE 's/^    func (test_[A-Za-z0-9_]+)\(\).*/    ("\1", PaletteRevealSessionTests.\1),/p' "$tests"
    echo '])])'
} > "$out/main.swift"
swiftc -use-ld=lld hidden/Features/Palette/PaletteRevealSession.swift "$tests" "$out/main.swift" -o "$out/tests"
"$out/tests" | grep -E 'failed \(|Executed [0-9]+ tests' | sed -E 's/ in [0-9.]+ .*//;s/ \([0-9.]+ seconds\)//;s/^\s+//' | uniq
RUN
```

```text
Command: bash "$runner"
Exit: 0
Output:
Executed 22 tests, with 0 failures (0 unexpected)
Verdict: PASS
```

## Negative control

Deleting the deadline guard reinstates the unconditional timeout. The helper restored the file and reran the tests.

```bash
bash scripts/negctl.sh 'bash "$runner"' "sed -i '/Only a started press/,+7d' hidden/Features/Palette/PaletteRevealSession.swift"
```

```text
Command: bash "$runner"
Exit: 1
Output:
Test Case 'PaletteRevealSessionTests.test_dropdownKeepsMenuUntilDismissalPastShortDeadline' failed
Test Case 'PaletteRevealSessionTests.test_dropdownObservesMenuWhilePressBlocksAndIgnoresLateFailure' failed
Test Case 'PaletteRevealSessionTests.test_dropdownMenuCanAppearJustAfterPressFailure' failed
Test Case 'PaletteRevealSessionTests.test_dropdownDeadlineChecksBetweenPolls' failed
Test Case 'PaletteRevealSessionTests.test_dropdownSupersededPressCannotEndNextMenu' failed
Executed 22 tests, with 9 failures (0 unexpected)
Verdict: RED, as expected
```

```text
Command: bash "$runner"
Exit: 0
Output:
Executed 22 tests, with 0 failures (0 unexpected)
Verdict: PASS
```

## Installation detection

Run only the installation tests from the AppKit test file on Linux. They use a temporary executable and an isolated preference suite. They never call the system privacy tool.

```bash
export runner=$(mktemp)
cat > "$runner" <<'RUN'
set -eo pipefail
out=$(mktemp -d)
tests="$out/InstallTests.swift"
{
    echo 'import XCTest'
    sed -n '/^final class InstallationPermissionResetTests/,$p' HiddenBarTests/AccessibilityPermissionTests.swift
} > "$tests"
{
    echo 'import XCTest'
    echo 'XCTMain([testCase(['
    sed -nE 's/^    func (test_[A-Za-z0-9_]+)\(\).*/    ("\1", InstallationPermissionResetTests.\1),/p' "$tests"
    echo '])])'
} > "$out/main.swift"
swiftc -use-ld=lld hidden/Common/AppDefaults.swift "$tests" "$out/main.swift" -o "$out/tests"
"$out/tests" | grep -E 'failed \(|Executed [0-9]+ tests' | sed -E 's/ in [0-9.]+ .*//;s/ \([0-9.]+ seconds\)//;s/^\s+//' | uniq
RUN
```

```text
Command: bash "$runner"
Exit: 0
Output:
Executed 4 tests, with 0 failures (0 unexpected)
Verdict: PASS
```

Negative control in the temporary clone removes the check for an unchanged installation. The helper restored the guard before the final run.

```bash
bash scripts/negctl.sh 'bash "$runner"' "sed -i '/guard defaults.string(forKey: key) != installation/d' hidden/Common/AppDefaults.swift
```

```text
Command: bash "$runner"
Exit: 1
Output:
Test Case 'InstallationPermissionResetTests.test_onlyResetsTwoServicesOnceAndKeepsSettings' failed
Test Case 'InstallationPermissionResetTests.test_sameBuildReplacedAtSamePath' failed
Test Case 'InstallationPermissionResetTests.test_versionAndBuildChanges' failed
Executed 4 tests, with 4 failures (0 unexpected)
Verdict: RED, as expected
```

```text
Command: bash "$runner"
Exit: 0
Output:
Executed 4 tests, with 0 failures (0 unexpected)
Verdict: PASS
```

## Not proven

Linux cannot run the Xcode schemes, AppKit or macOS privacy checks. On macOS, open the Englishwords menu from the dropdown, leave it open for 30 seconds, enter a submenu and choose a command. Repeat with Escape and a click outside. Confirm the icon returns to hiding after each dismissal. Repeat without Screen Recording.

For an in-place update, install the Direct release in Applications, launch it and grant both permissions. Quit and relaunch to check that both grants persist. Replace the app with another copy of the same build, then verify that only this app's Accessibility and Screen Recording grants need reauthorization. Confirm that the saved Hide choices and hotkeys survive.

## Rollback

Reverting the launch hook stops future automatic resets. A reset already performed cannot be undone by reverting code. Grant the desired permissions again in System Settings. No real privacy settings changed during these tests.

## Repository checks

A temporary local clone held a committed copy of the changes. The base was the original checkout's HEAD. The check used a conventional PR title and the body line `no-board-row: user reported the menu closing during selection`.

```text
Command: bash scripts/check.sh
Exit: 0
Output:
== owners (CI-05)
owners: 49 paths, all have a row
== secret scan (BLD-06)
secret-scan: 550 tracked files, no secret found
== tenant leak (BLD-06)
check-no-tenant-leak: PASS (542 tracked files, 0 leaks)
== PR shape (PLAN-04, VER-02 to VER-05, MRG-02, REL-01, BLD-02)
ok    title is a conventional commit subject
ok    proof: docs/verification/dropdown-menu-lifetime.md has Exit, Output, Verdict: RED and a negative control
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

## macOS release validation

The first [macOS 26 build](https://github.com/shenziggy0/HiddenBar-Dropdown/actions/runs/49317092597) passed the universal Release-Direct build, AppKit dropdown regression and package checks. Direct reported 940 passing tests and one failure. The [failure log](https://github.com/shenziggy0/HiddenBar-Dropdown/actions/runs/49318023320) shows that the next-turn notice callback had not fired after the test's fixed 100 ms wait. The test now waits for the callback with a bounded XCTest expectation and keeps both weakly captured objects alive. The assertions still require no immediate presentation, rejection of a second notice and exactly one eventual presentation.
