# MouseHover

[English](README.en.md)

原生 macOS 菜单栏小工具：在生效 App 中悬停文件、文件夹或其他界面元素达到设定时间后，按目标配置执行单击 / 双击 / 右键；可选悬停激活未激活窗口。Swift + AppKit，事件驱动，无第三方依赖。

## 功能

- 菜单栏常驻（`LSUIElement`），无 Dock 图标。
- 触发键：`Option` / `Command` / `Control` / `Shift` 任意组合，或显式选择“无触发键”；支持“严格匹配”（不允许多余修饰键）。
- 悬停时间：预置 `200 / 300 / 500 / 800 ms`，自定义 `100–2000 ms`；鼠标滑动期间不判断，停稳约 100 ms 后解析并计时。
- 打开目标复选框 + 各自动作（单击 / 双击 / 右键）：
  - 文件（后缀过滤，默认 `双击`）
  - 文件夹（默认 `双击`）
  - 其他界面元素：按钮、链接、边栏、路径栏、工具栏、文本行等（默认 `单击`）
- 生效 App 多选（默认仅访达）：可搜索已安装 App 列表勾选、文件选择、运行中 App、拖拽 `.app`；支持“所有 App”通配与按 App 覆盖动作规则（跟随全局/不触发/单击/双击/右键）；列表为空不触发；MouseHover 自身与设置页面不触发。
- 任意位置触发，不限于 Finder 内容区。
- **悬停激活未激活窗口**（默认关闭）：悬停在未激活窗口达到延迟后将其激活到前台，不发送点击；可选“任意 App（不受生效 App 限制）”“激活后继续执行目标动作”，激活后 0.5 秒保护期防止误点。
- Finder 返回 / 前进按钮悬停保持不动自动重复，间隔可配置（默认 `1000 ms`，范围 `200–5000 ms`）。
- 冷却仅限制同一目标短时间重复进入；不同目标可立即触发。
- 全局启用/停用快捷键：设置页录制/清除，按一次启用、再按一次停用（系统任意位置生效，需至少一个修饰键）。
- 自动更新：启动后静默检查 GitHub Release（最新 tag 版本高于当前版本时在菜单提示）；关于页显示当前版本号，支持“检查更新”“下载并安装”并自动替换 App、重启。
- 更新后首次打开会弹出简短更新说明（当前版本号 + 对应 change log，每个版本仅显示一次）。
- 菜单栏快捷控制：状态摘要、暂停 5/30 分钟、恢复、窗口激活快捷开关、悬停时间预设、权限/事件监听状态与图标区分。
- 配置导出/导入 JSON、恢复默认设置；开机启动（`SMAppService.mainApp`）、中英文设置、辅助功能权限引导。
- `CGEventTap`（`listenOnly`）监听事件，不拦截系统事件；AX 查询在后台队列执行并去抖/缓存。

## 构建

需要 macOS 13+、Swift 5.9+、Xcode 15+。

```bash
./scripts/build_app.sh release   # 构建 build/MouseHover.app 并部署到 /Applications
./scripts/package_dmg.sh         # 生成 build/MouseHover-<版本>.dmg
./scripts/make_icon.sh           # 重新生成 Resources/MouseHover.icns
./scripts/bump_version.sh        # 版本号末位 +1（0.1.0 -> 0.1.1）
```

- Xcode：打开根目录 `Package.swift`，运行 `MouseHover` scheme。构建默认产出 Universal Binary（arm64 + x86_64），版本号自动写入 `Info.plist`；DMG 使用应用图标作为卷图标。
- 构建脚本会自动创建本地签名证书 `MouseHover Local Signing`（登录钥匙串），使重建后的 App 保持相同的签名要求，辅助功能授权无需重复授予。可用 `MOUSEHOVER_SIGN_IDENTITY` 指定其他签名身份。
- 对外分发需 Apple Developer Program 的 **Developer ID Application** 证书 + 公证：

```bash
xcrun notarytool store-credentials "mousehover-notary" \
  --apple-id "you@example.com" --team-id "TEAMID" --password "app-specific-password"

MOUSEHOVER_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="mousehover-notary" ./scripts/package_dmg.sh 0.1.0
```

- 没有 Developer ID 时生成的 DMG 使用本地自签名证书，仅适合本机/内部测试；他人 Mac 会被 Gatekeeper 拦截，需要手动“仍要打开”或 `xattr -dr com.apple.quarantine /Applications/MouseHover.app`。

## 发布与自动更新

- 版本号格式 `0.1.x`，tag 即版本号（`0.1.0`、`0.1.1`…），每次分发布补丁位 +1；`./scripts/bump_version.sh` 自动更新 `Resources/Info.plist`。
- 自动更新读取 `https://api.github.com/repos/linger1216/mouse-hover/releases/latest` 的 `tag_name` 与 `.dmg` 资产：发现更高版本后下载、校验签名、替换当前 `.app` 并重启。
- 推荐本地构建并发布（使用稳定本地证书签名，更新后辅助功能权限保持）：

```bash
./scripts/bump_version.sh
./scripts/package_dmg.sh
gh release create 0.1.1 build/MouseHover-0.1.1.dmg --title 0.1.1 --notes "MouseHover 0.1.1"
```

- 也可以创建并推送版本 tag（如 `0.1.1`），`.github/workflows/release.yml` 会构建并创建 GitHub Release 上传 DMG。注意：CI runner 生成的本地证书与之前版本不同，自动更新替换后辅助功能权限可能需要重新授予；正式分发请统一使用稳定签名身份（Developer ID 或共享证书）。

## Homebrew 安装

仓库内已提供 `Casks/mousehover.rb`。发布首个 GitHub Release（tag 为纯版本号，如 `0.1.0`）后即可安装：

```bash
# 直接使用当前仓库作为 tap
brew tap linger1216/mouse-hover https://github.com/linger1216/mouse-hover
brew install --cask mousehover
```

- 每次发布新版本后，执行 `./scripts/update_cask.sh` 同步 Cask 的 `version` 与 `sha256`（需先生成对应 DMG）。
- 想要短命令（如 `brew tap linger1216/tap && brew install --cask mousehover`），新建 GitHub 仓库 `homebrew-tap`（或 `homebrew-mouse-hover`），把 `Casks/mousehover.rb` 放进去；版本发布后更新版本号和 sha256 即可。
- 想加入官方 `Homebrew/homebrew-cask`：Fork 官方仓库，添加 `Casks/m/mousehover.rb`（内容同本仓库），运行 `brew audit --cask --new mousehover` 与 `brew style` 后提交 PR；官方要求项目具备一定知名度（stars/forks/下载量）且 Release 资产 URL 固定可用。
- Homebrew 不能替代 Apple 公证：未公证的版本首次运行仍可能被 Gatekeeper 拦截，可加 `--no-quarantine`：
  ```bash
  brew install --cask --no-quarantine mousehover
  ```
  仍需在系统设置中手动授予辅助功能权限；若使用固定签名证书构建版本，自动更新后权限可保留。

## 权限

只需要 **辅助功能（Accessibility）** 权限，不需要自动化（Apple Events）权限：

1. 首次启动会弹出授权提示；未授权时应用不崩溃，菜单栏与设置页显示提示。
2. 手动路径：**系统设置 → 隐私与安全性 → 辅助功能**，点 `+` 添加 `/Applications/MouseHover.app`。
3. 授权后点击菜单栏图标或设置页“重新检测”创建事件监听；应用不做权限轮询。

## 使用

默认配置：按住 `⌥ Option`，悬停文件 / 文件夹 `300 ms`。

- 动作按目标在“打开目标”中配置，全部通过 `CGEvent` 合成光标处鼠标事件执行。
- 仅当前台 App 在“生效 App”列表时执行普通动作；开启“悬停激活未激活窗口”后，悬停生效 App 的未激活窗口会激活该窗口。
- 起始滑动、移出目标、释放触发键、拖拽鼠标、切换前台 App 都会取消待触发。
- 实际触发耗时 ≈ 停稳 `100 ms` + 悬停时间。
- 触发后同一目标移出前不重复；冷却仅限制同一目标在 `1 s` 内重新进入。

## 配置

配置保存在 `UserDefaults`（`com.mousehover.app`），修改立即生效。

| 配置项 | 默认 | 说明 |
| --- | --- | --- |
| `enabled` | `true` | 总开关 |
| `triggerModifiers` | `Option` | 修饰键组合；空集合 = 无触发键 |
| `strictTriggerModifiers` | `false` | 是否严格匹配（不允许多余修饰键） |
| `hotkeyKeyCode` / `hotkeyModifiers` | `-1` / `0` | 全局启用/停用快捷键（keyCode 与修饰键位；-1 表示未设置） |
| `hoverDelayMs` | `300` | 悬停时间（100–2000 ms） |
| `autoRepeatIntervalMs` | `1000` | 返回/前进自动重复间隔（200–5000 ms） |
| `effectiveBundleIDs` | `["com.apple.finder"]` | 生效 App 的 bundleIdentifier 列表 |
| `effectiveAllApps` | `false` | 所有 App 生效（仍排除 MouseHover 自身与登录窗口） |
| `appActionOverrides` | `{}` | 按 App 覆盖动作规则：`disabled` / `singleClick` / `doubleClick` / `rightClick` |
| `openFiles` / `fileAction` | `true` / `doubleClick` | 文件目标及动作（`singleClick` / `doubleClick` / `rightClick`） |
| `openFolders` / `folderAction` | `true` / `doubleClick` | 文件夹目标及动作 |
| `openOtherElements` / `otherAction` | `true` / `singleClick` | 其他界面元素目标及动作 |
| `fileExtensions` | `[]` | 文件后缀过滤；逗号/空格分隔，大小写与点号不敏感，空 = 全部 |
| `activateInactiveWindow` | `false` | 是否悬停激活未激活窗口 |
| `activateAnyAppWindow` | `false` | 激活任意 App 的未激活窗口（不受生效 App 限制） |
| `continueActionAfterActivation` | `false` | 激活窗口后继续执行该目标动作 |
| `launchAtLogin` | `false` | 登录时自动启动 |
| `language` | `zh-Hans` | `zh-Hans` / `en` |

旧版配置（`openTarget`、`monitoredApp`、`triggerAction`、`openSidebarItems` 等）会自动迁移。

## 已知限制

- Finder 文件夹双击行为跟随 Finder 自身设置（默认当前窗口进入；如设置了新窗口则新开窗口）。
- 文件/文件夹识别依赖 App 的 AX `AXURL` / `AXDocument`（Finder 行内列会回退读取行子元素）；未暴露 file URL 时按其他界面元素处理。
- 生效 App 中的任意界面元素都会在悬停后执行配置动作（默认单击），可能误触按钮；建议保留触发键并只添加可信 App。
- 返回/前进自动重复仅对 Finder 返回/前进按钮生效。
- 本地自签名证书未做公证；对外分发请使用 Developer ID + 公证。自动更新依赖 GitHub Release 中存在 `.dmg` 资产；跨版本保持辅助功能权限需要稳定的代码签名身份。

## 测试

- 单元测试共 **74** 个（状态机、触发键严格匹配、目标过滤、动作映射、全局快捷键、配置持久化/迁移/导入导出、HoverMonitor 时序/暂停/窗口激活/自动重复/按 App 覆盖、自动更新版本比较/Release 解析/下载/安装替换、更新日志弹窗逻辑）：

```bash
swift test   # 需要完整 Xcode 工具链提供 XCTest
```

- GitHub Actions：
  - `.github/workflows/tests.yml`：push `main`、PR、手动触发运行 `swift test` 与 release 构建。
  - `.github/workflows/release.yml`：版本 tag 或手动触发构建；tag 触发时创建 GitHub Release 并上传 DMG 资产（若 Release 已存在则跳过，便于本地先发布）；同时上传 Actions artifact。
- 已用本地测试进程在真实 Finder 验证：整行文件/文件夹识别、窗口激活、路径栏/边栏/返回按钮单击、快速下钻、返回按钮自动重复、滑动暂停、合成单击/双击。
- 设置页冒烟：三标签页、App 覆盖规则、所有 App 开关、严格匹配、窗口激活子选项、App 选择器与英文切换通过。
- 未验证：`SMAppService` 注册、多显示器/Stage Manager、完整 Xcode `xcodebuild` 构建。

## License

MIT，见 [LICENSE](LICENSE)。
