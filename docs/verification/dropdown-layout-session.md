# Verification for dropdown overflow and overlapping opens

The panel now computes available width on the same display it uses for positioning. The offscreen check measures actual AppKit controls and scrolls to the last button. It also runs two consecutive opens through the production reveal session on the main run loop. The test uses a shorter timeout to exercise the same timer during a quick run.

## Local regression

Run from the repository root in Bash or Zsh. The test creates no status item and does not request Accessibility or Screen Recording.

```sh
out=$(mktemp -d)
layout=hidden/Features/Dropdown/DropdownLayout.swift
controller=hidden/Features/Dropdown/DropdownController.swift
placement=hidden/Features/Palette/PalettePlacement.swift
session=hidden/Features/Palette/PaletteRevealSession.swift
ext=hidden/Extensions/String+Extension.swift
testFile=HiddenBarTests/DropdownRegression/main.swift
```

```text
Command: swiftc "$layout" "$controller" "$placement" "$session" "$ext" "$testFile" -o "$out/dropdown-check" && "$out/dropdown-check"
Exit: 0
Output:
PASS placement and scrolling, 1/10/14/15/120 icons
PASS late and duplicate click completions
PASS superseded timer and current timer
Verdict: PASS
```

## Negative controls

Only the copies in the temporary directory are mutated. This keeps uncommitted edits intact.

```text
Command: sed 's/id == self.session, self.isActive/self.isActive/' "$session" > "$out/PaletteRevealSession.swift" && swiftc "$layout" "$controller" "$placement" "$out/PaletteRevealSession.swift" "$ext" "$testFile" -o "$out/dropdown-negative" && "$out/dropdown-negative"
Exit: 1
Output:
PASS placement and scrolling, 1/10/14/15/120 icons
PASS late and duplicate click completions
FAIL first timer hid the newer click
Verdict: RED, as expected
```

```text
Command: sed 's/(available - gaps)/(available)/' "$controller" > "$out/DropdownController.swift" && swiftc "$layout" "$out/DropdownController.swift" "$placement" "$session" "$ext" "$testFile" -o "$out/layout-negative" && "$out/layout-negative"
Exit: 1
Output:
FAIL scroll threshold at 10
Verdict: RED, as expected
```

```text
Command: "$out/dropdown-check"
Exit: 0
Output:
PASS placement and scrolling, 1/10/14/15/120 icons
PASS late and duplicate click completions
PASS superseded timer and current timer
Verdict: PASS
```

## AppKit appearance

The four PNG files in `dropdown-layout-session/` capture the production `DropdownController.iconRow` offscreen with 24 standard system symbols in a 348 pt viewport. Each pair shows the beginning and end of the same scroll view. This avoids recording the user's installed apps. No text changed.

| Appearance | Start | End |
| --- | --- | --- |
| Light | ![Light start](dropdown-layout-session/light-first.png) | ![Light end](dropdown-layout-session/light-last.png) |
| Dark | ![Dark start](dropdown-layout-session/dark-first.png) | ![Dark end](dropdown-layout-session/dark-last.png) |

## Scheme checks

Use a disposable derived data directory for `$dd`. The summary below omits the temporary result path and wall clock. HiddenTests requires the menu-bar host, so it is compiled separately without launching that application.

```text
Command: HIDDEN_TEST_EXTRA_SETTINGS='-skip-testing:HiddenTests -skipPackageUpdates' bash scripts/test.sh --dd "$dd" --no-parallel-testing
Exit: 0
Output:
scheme                    build_s   test_s  total_s  passed  failed  result
Hidden Bar                   24.4     10.5     34.9     591       0  ok
Hidden Bar App Store         21.6     11.2     32.8     599       0  ok
Verdict: PASS
```

```text
Command: xcodebuild build-for-testing -project 'Hidden Bar.xcodeproj' -scheme 'Hidden Bar' -configuration Debug-Direct -derivedDataPath "$dd/direct" -skipPackageUpdates CODE_SIGNING_ALLOWED=NO
Exit: 0
Output:
** TEST BUILD SUCCEEDED **
Verdict: PASS
```

## Direct host on macOS 27

[Full CI run before the engine check](https://github.com/shenziggy0/HiddenBar-Dropdown/actions/runs/48956721560) ran 929 Direct tests, with 9 failures in AutoCollapseRetryTests. Manual clicks went to the system permission explanation even when the active engine did not require Accessibility. Only the native engine should observe that permission and redirect a click. The follow-up keeps all nine assertions and the native permission policy intact.

## Not proven

These checks do not drive the user's live menu bar, display another app's menu, or exercise macOS permission dialogs. The committed-diff checks in scripts/check.sh do not cover local uncommitted edits.
