<p align="center">
	<img width="200" height="200" margin-right="100%" src="https://github.com/consolelabs/hidden/blob/develop/img/icon_512%402x.png?raw=true">
</p>
<p align="center">
	<a href="https://webuild.community">
		<img src="https://raw.githubusercontent.com/webuild-community/badge/master/svg/love.svg" />
	</a>
	<a href="https://github.com/shenziggy0/HiddenBar-Dropdown/actions/workflows/ci.yml">
 		<img src="https://github.com/shenziggy0/HiddenBar-Dropdown/actions/workflows/ci.yml/badge.svg?branch=develop" alt="CI">
	</a>
	<a href="https://github.com/shenziggy0/HiddenBar-Dropdown/releases/latest">
 		<img src="https://img.shields.io/badge/download-latest-brightgreen.svg" alt="download">
	</a>
	<a href="https://img.shields.io/badge/platform-macOS-lightgrey.svg">
 		<img src="https://img.shields.io/badge/platform-macOS-lightgrey.svg" alt="platform">
	</a>
	<a href="https://img.shields.io/badge/requirements-macOS Ventura+-ff69b4.svg">
 		<img src="https://img.shields.io/badge/requirements-macOS Ventura+-ff69b4.svg" alt="systemrequirements">
	</a>
</p>

## Hidden Bar Dropdown（这个分支）

这是 [Hidden Bar](https://github.com/consolelabs/hidden)（上游曾用名 dwarvesf/hidden，MIT）的分支。原作者与 MIT 许可保留，见 [LICENSE](LICENSE)。自 v1.0.2-dropdown 起，可独立授权的原创部分适用[非商业使用许可](LICENSE-DROPDOWN)。没有付费墙，也不会上传使用数据。

点击箭头时，被隐藏的图标默认出现在菜单栏**下方的一条下拉条**里，而不是把菜单栏横向撑开。点下拉条里的图标会打开那个应用自己的菜单。设置里可以把「点击箭头时」改回「在菜单栏中展开」，那就是原来的做法。

设置里的「菜单栏图标」列出当前正在显示的菜单栏图标（名称和图标）。打开「隐藏」后，该应用会离开菜单栏并进入下拉条，不用按住 Command 拖动。拖动仍然可以当作备用。同一应用的多个图标在这台 macOS 上会一起隐藏。

应用显示名为 **Hidden Bar Dropdown**，Bundle ID 为 `com.shenziggy0.hiddenbar-dropdown`，可以和原来的 Hidden Bar 同时安装。登录时打开使用系统的 `SMAppService.mainApp`（1.11 起已不再带独立的 Launcher 辅助程序），登录项跟着这个新的 Bundle ID。

需要两项权限，都会在用到时说明：

- **辅助功能**：读取菜单栏图标，并在你点击下拉条时打开该应用自己的菜单。
- **屏幕录制**（可选）：把菜单栏上的真实图标画进下拉条。不允许时显示各应用自己的图标。画面只留在本机内存里。

### 覆盖安装与权限

退出 Hidden Bar Dropdown，将新版放入「应用程序」并替换旧版，再从那里启动。这个分支使用临时签名，无需付费开发者账号。Direct 发布版仅在 Bundle ID 或代码签名（CDHash、团队标识、签名标识）变化时，才会在首次启动时尝试重置本应用的**辅助功能**和**屏幕录制**权限。用同一份已签名构建再次覆盖安装，或普通重启，都会保留授权。隐藏列表和快捷键不受影响。

请重新允许辅助功能。需要真实菜单栏图标时，再点「显示真实图标」允许屏幕录制。若系统要求重启应用，按提示操作。[查看重置范围与故障处理](docs/dropdown-permissions.md)。

## Hidden Bar Dropdown (this fork)

This is a fork of [Hidden Bar](https://github.com/consolelabs/hidden) (upstream was dwarvesf/hidden, MIT). Original attribution and the MIT license stay in [LICENSE](LICENSE). Only the original contributions identified for v1.0.2-dropdown and v1.1.0-dropdown are covered by [LICENSE-DROPDOWN](LICENSE-DROPDOWN). There is no paywall and no telemetry.

Clicking the arrow opens the hidden icons in a **strip under the menu bar** by default, instead of widening the menu bar. Clicking an icon in the strip opens that app's own menu. Settings → “When you click the arrow” → “In the menu bar” keeps the original inline behavior.

Settings → “Menu bar icons” lists the menu-bar icons that are on screen now (name and icon). Turn on Hide and that app leaves the menu bar and shows up in the dropdown, without a Command-drag. Dragging still works as a fallback. On this macOS, every icon that belongs to one app hides together.

The display name is **Hidden Bar Dropdown** and the bundle id is `com.shenziggy0.hiddenbar-dropdown`, so it can sit next to the original Hidden Bar. Launch at login uses `SMAppService.mainApp` (the separate launcher helper was removed upstream in 1.11) and follows this bundle id.

Two permissions, each explained when you need it:

- **Accessibility**: read menu-bar icons, and open an app's own menu when you click it in the strip.
- **Screen Recording** (optional): copy the real menu-bar pictures into the strip. Until you allow it, the strip shows each app's icon. Pictures stay in memory on this Mac.

### Permissions after installing an update

Quit Hidden Bar Dropdown, replace the copy in Applications and launch it from there. The ad hoc Direct release resets this app's Accessibility and Screen Recording permissions only when the Bundle ID or code signature (CDHash, team, signing identifier) changed. Replacing the app with another copy of the same signed build keeps the existing grants. Allow Accessibility again only after such a reset. Use “Show live icons” to enable optional Screen Recording. Ordinary restarts keep your grants. Saved icons and shortcuts stay intact.

## Hidden Bar
Hidden Bar lets you hide menu bar items to give your Mac a cleaner look.

<p align="center">
	<img width="400" src="img/store/1-tidy-menu-bar.png">
	<img width="400" src="img/store/3-settings.png">
</p>

## 🚀 Install

### Hidden Bar Dropdown (this fork)

- [Download latest Hidden Bar Dropdown release](https://github.com/shenziggy0/HiddenBar-Dropdown/releases/latest)
- Open the archive and drag **Hidden Bar Dropdown** into `/Applications`.

### Upstream Hidden Bar (without Dropdown)

> **Official upstream downloads.** Console Labs publishes upstream Hidden Bar only through [GitHub Releases](https://github.com/consolelabs/hidden/releases), the Homebrew cask `hiddenbar`, and the [Mac App Store listing](https://itunes.apple.com/app/hidden-bar/id1452453066). Any other site offering Hidden Bar (for example `hiddenbar.app`) is not run by Console Labs.

####  App Store

[![AppStore](img/appstore.svg)](https://itunes.apple.com/app/hidden-bar/id1452453066)

The App Store build is sandboxed and cannot hide icons on macOS 27. On macOS 27, use the GitHub or Homebrew build below.

#### Others

The upstream Hidden Bar is notarized before distributed outside App Store.

##### Using Homebrew (upstream)

```
brew install --cask hiddenbar
```

Coming from the App Store version? Quit it and move `/Applications/Hidden Bar.app` to the Trash first: Homebrew does not install over it. Your settings stay; the new version offers to import them on first launch.

##### Manual download (upstream)

- [Download latest upstream version](https://github.com/consolelabs/hidden/releases/latest)
- Open and drag the app to the Applications folder.
- Launch Hidden and drag the icon in your menu bar (hold CMD) to the right so it is between some other icons.

## 🕹 Usage

* `⌘` + drag to move the Hidden icons around in the menu bar.
* Click the Arrow icon to hide menu bar items, and click it again to show them.
* Option-click the Arrow to reach the always-hidden section, a second group that stays hidden when you click the arrow.
* Settings has the hide delay, a global shortcut, other ways to reveal icons (hover, scroll, shake) and the arrow style.

<p align="center">
	<img width="960" src="img/hero.gif">
</p>

## 📚 Documentation

- [Manual](docs/MANUAL.md): every setting, the hidden Terminal-only options, and troubleshooting.
- [Architecture](docs/ARCHITECTURE.md): how the hiding trick works, topology, and known limits.
- [macOS 27 known limits](docs/macos27-known-limits.md): why some menu bar items stay hidden, and the pause switch.
- [Maintainer runbook](docs/RUNBOOK.md): build, behavioral verification, and release process.

## ✨<a href="https://github.com/consolelabs/hidden/graphs/contributors">Contributors</a>

This project exists thanks to all the people who contribute. Thank you guys so much 👏

[![](https://sourcerer.io/fame/phucledien/consolelabs/hidden/images/0)](https://sourcerer.io/fame/phucledien/consolelabs/hidden/links/0)[![](https://sourcerer.io/fame/phucledien/consolelabs/hidden/images/1)](https://sourcerer.io/fame/phucledien/consolelabs/hidden/links/1)[![](https://sourcerer.io/fame/phucledien/consolelabs/hidden/images/2)](https://sourcerer.io/fame/phucledien/consolelabs/hidden/links/2)[![](https://sourcerer.io/fame/phucledien/consolelabs/hidden/images/3)](https://sourcerer.io/fame/phucledien/consolelabs/hidden/links/3)[![](https://sourcerer.io/fame/phucledien/consolelabs/hidden/images/4)](https://sourcerer.io/fame/phucledien/consolelabs/hidden/links/4)[![](https://sourcerer.io/fame/phucledien/consolelabs/hidden/images/5)](https://sourcerer.io/fame/phucledien/consolelabs/hidden/links/5)[![](https://sourcerer.io/fame/phucledien/consolelabs/hidden/images/6)](https://sourcerer.io/fame/phucledien/consolelabs/hidden/links/6)[![](https://sourcerer.io/fame/phucledien/consolelabs/hidden/images/7)](https://sourcerer.io/fame/phucledien/consolelabs/hidden/links/7)

Please read [this](CONTRIBUTING.md) before you make a contribution.

## Requirements
macOS version >= 13.0 (Ventura)

Running an older macOS? The last release supporting macOS 10.13 High Sierra
through 12 Monterey is [v1.10](https://github.com/consolelabs/hidden/releases/tag/v1.10).
Later versions require macOS 13 because autostart moved to the `SMAppService`
API introduced there.

## You may also like
- [Blurred](https://apps.apple.com/app/id1497527363) - A macOS utility that helps reduce distraction by dimming your inactive noise
- [VimMotion](https://github.com/consolelabs/VimMotionApp) Vim style shortcut for MacOS
## License

Upstream Hidden Bar retains the [MIT license](LICENSE) and its Dwarves Foundation and Console Labs copyright notices. See [LICENSE-DROPDOWN](LICENSE-DROPDOWN) for the limited scope of this fork’s additional terms.
