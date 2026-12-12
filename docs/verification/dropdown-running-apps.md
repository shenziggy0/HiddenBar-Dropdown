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

## Not proven

Linux lacks Xcode and AppKit. Run `bash scripts/test.sh` on macOS to run the hosted `HiddenIconChoicesTests`. With the dropdown open, quit and relaunch a hidden menu-bar agent. Check that it disappears and returns once. Repeat with Settings > General open and confirm that Hide stays on.
