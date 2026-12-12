# Verification: Hide icons when their apps quit

The dropdown and General settings filter saved icons by the running apps. The saved Hide choices survive a quit and relaunch.

## Swift fixture

Run from the repo root with Swift 6.1.2. This extracts the production bundle selection method and supplies fixed saved, pinned and offscreen items. The three snapshots simulate all three owners running, all three quitting and all three restarting.

```bash
fixture="$(mktemp -d)/check.swift"
{
  cat <<'SWIFT'
import Foundation
enum Section { case visible, hidden }
struct UserDefaultsPinnedSections { let sections = ["pinned": Section.hidden] }
struct MenuBarGlyphCapture {
    let bundleIdentifier = "offscreen"
    static func offscreenStatusIcons() -> [Self] { [Self()] }
}
enum Choices {
    static func hiddenBundles() -> Set<String> { ["saved"] }
    static func runningBundles() -> Set<String> { [] }
SWIFT
  sed -n '/^    static func effectivelyHiddenBundles(/,/^    }/p' hidden/Features/Dropdown/HiddenIconChoices.swift
  cat <<'SWIFT'
}
let all: Set<String> = ["saved", "pinned", "offscreen"]
for running in [all, [], all] {
    let actual = Choices.effectivelyHiddenBundles(running: running)
    print(actual.count)
    if actual != running { exit(1) }
}
SWIFT
} > "$fixture"
```

```text
Command: swift "$fixture"
Exit: 0
Output:
3
0
3
Verdict: PASS
```

## Negative control

Removing the running-app filter from the temporary copy leaves all three icons after quit.

```text
Command: sed 's/return set.intersection(running)/return set/' "$fixture" | swift -
Exit: 1
Output:
3
3
Verdict: RED, as expected
```

## Repository checks

The first and last output lines are shown. The 16 intermediate lines are omitted.

```text
Command: bash scripts/check.sh
Exit: 0
Output:
note  uncommitted changes are not checked: PR shape reads commits, so commit first
check: all clear
Verdict: PASS
```

## macOS verification

[GitHub Actions on Xcode 27](https://github.com/shenziggy0/HiddenBar-Dropdown/actions/runs/48962511901) passed both schemes on `abf7a37`, including the hosted `HiddenIconChoicesTests` in the Direct build.

The [AppKit proof job](https://github.com/shenziggy0/HiddenBar-Dropdown/actions/runs/48963031451/job/150596407313) ran the dropdown regression and captured the production icon row using system symbols and fixture owners. From top to bottom the cloud app is running, quits and restarts. A separate log retrieval job failed in that run.

| Light | Dark |
| --- | --- |
| ![Light dropdown rows](dropdown-running-apps/light.png) | ![Dark dropdown rows](dropdown-running-apps/dark.png) |

## Not proven

Live third-party app interaction remains untested. With the dropdown open, quit and relaunch a hidden menu-bar agent. Check that it disappears and returns once. Repeat with Settings > General open and confirm that Hide stays on.
