# MouseHover

原生 macOS 菜单栏小工具：在生效的 App 中按住配置的触发键（可为空），把鼠标悬停在文件、文件夹或其他界面元素上达到设定时间后，按目标配置执行单击、双击或右键。Swift + AppKit，事件驱动，无第三方依赖。

## 功能

- 常驻菜单栏，`LSUIElement = true`，不显示 Dock 图标。
- 触发键支持 `Option` / `Command` / `Control` / `Shift` 任意组合，也可显式选择“无触发键”。
- 悬停时间支持预置 `200 / 300 / 500 / 800 ms` 与自定义 `100–2000 ms`；鼠标滑动期间不做判断，停稳约 100 ms 后才解析并开始悬停计时；滑动时立即作废旧位置的 AX 查询结果。
- 体验优化：切换到不同目标不受冷却限制（冷却仅限制同一目标短时间重复进入）；Finder 返回/前进按钮悬停期间保持不动会自动重复后退/前进（间隔可配置，默认 1000 ms，范围 200–5000 ms；按钮禁用或鼠标移动后停止）。
- 触发动作跟随“打开目标”配置：文件、文件夹、其他界面元素各自独立勾选并选择动作（单击 / 双击 / 右键）；默认文件=双击、文件夹=双击、其他界面元素=单击。
- 生效 App 可多选（默认仅访达），仅当前台 App 命中生效列表时触发；MouseHover 自身与设置页面不触发。
- 任意位置均可触发，不限于 Finder 内容区：按钮、链接、边栏、路径栏、工具栏、文本行等均作为“其他界面元素”处理。
- 设置界面可切换简体中文 / English，立即生效。
- 打开目标复选框：文件（含后缀过滤）、文件夹、其他界面元素（默认全部勾选）。
- 仅需要辅助功能权限，不需要自动化（Apple Events）权限。
- 文件后缀过滤：多后缀、逗号或空格分隔、大小写与点号不敏感；仅对文件生效。
- 开机启动（`SMAppService.mainApp`）。
- 辅助功能权限检测、首次启动引导与系统设置跳转。
- 配置写入 `UserDefaults`，修改后立即生效。
- `CGEventTap`（`listenOnly`）监听鼠标与修饰键事件，不拦截系统事件；AX 查询在后台队列执行并做去抖/短时缓存。

## 环境要求

- macOS 13+
- Swift 5.9+
- Xcode 15+（推荐，`swift test` 需要完整 Xcode 工具链）或 Command Line Tools

## 构建

### Xcode

用 Xcode 打开仓库根目录的 `Package.swift`，选择 `MouseHover` scheme 运行即可。项目为标准 Swift Package，无需额外依赖。

### 命令行

图标由 `./scripts/make_icon.sh` 生成（`Resources/MouseHover.icns`），改动图标后重跑该脚本再打包。

```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh release
open build/MouseHover.app
```

生成产物为 `build/MouseHover.app`（含 `Resources/Info.plist`，`LSUIElement = true`），脚本会自动同步部署到 `/Applications/MouseHover.app`（若可写）。建议从 `/Applications` 运行并启用开机启动，登录项注册更稳定。

**稳定签名（重建后无需重新授权）**：

- 首次构建会自动运行 `scripts/setup_signing_identity.sh`，在登录钥匙串创建本地自签名代码签名证书 `MouseHover Local Signing`，之后使用该证书签名。
- 签名后的 designated requirement 为 `identifier "com.mousehover.app" and certificate leaf = H"..."`，不随二进制 cdhash 变化；在系统设置授权一次后，后续重建版本继续匹配同一条目。
- 可通过环境变量 `MOUSEHOVER_SIGN_IDENTITY` 指定其他已有签名身份；证书创建失败时回退 ad-hoc 签名并输出警告。
- 从旧 ad-hoc 版本升级到证书签名版本时，需要移除旧授权条目并重新添加一次 `/Applications/MouseHover.app`。

> 说明：本机环境只安装了 Command Line Tools 且 `PackageDescription` 残留过期接口，构建脚本会自动准备清理后的模块副本绕过该工具链问题；安装了完整 Xcode 的机器直接 `swift build` 即可。

## 分发与 DMG 打包

### 对外正确分发需要什么

要给别人的 Mac 正常安装（无“无法验证开发者”拦截），需要：

1. **Apple Developer Program 会员**（约 $99/年）。
2. **Developer ID Application 证书**：用于签名 `.app` 与 `.dmg`。仅打 DMG 不需要 Developer ID Installer（那只用于 `.pkg`）。
3. **Hardened Runtime + 时间戳签名**。
4. **Apple 公证（notarization）** 并把公证票据 staple 到 DMG。

别人拿到的是：
- 你 App 签名里的**公开证书链**（显示 `Developer ID Application: 你的名字 (TEAMID)`）和公钥，不含你的私钥、Apple ID、密码。
- Apple 签发的**公证票据**（stapled 在 DMG/App 内）。
- 仍然需要**每位用户自行授权**：辅助功能权限（`系统设置 → 隐私与安全性 → 辅助功能`），TCC 权限无法随 App 预置分发。

### 打包步骤

```bash
# 1. 准备 Developer ID Application 证书并导入登录钥匙串
#    Xcode → Settings → Accounts → Manage Certificates → "+" → Developer ID Application

# 2. 保存公证凭据（只需一次；密码是 Apple ID 的 App 专用密码）
xcrun notarytool store-credentials "mousehover-notary" \
  --apple-id "you@example.com" \
  --team-id "TEAMID" \
  --password "app-specific-password"

# 3. 构建 + 签名 + 打 DMG + 公证 + staple
MOUSEHOVER_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="mousehover-notary" \
./scripts/package_dmg.sh 1.0.0

# 4. 校验
codesign --verify --deep --strict --verbose=2 build/MouseHover.app
spctl -a -vv --type execute build/MouseHover.app
xcrun stapler validate build/MouseHover-1.0.0.dmg
shasum -a 256 build/MouseHover-1.0.0.dmg
```

脚本会自动：`swift build -c release` → 用 Developer ID + hardened runtime + timestamp 签名 → 生成含 `MouseHover.app` 与 `Applications` 软链接的 DMG → 签名 DMG → 提交公证并 staple → `hdiutil verify`。

### 接收者安装步骤

1. 下载 `MouseHover-1.0.0.dmg`，双击打开。
2. 把 `MouseHover` 拖到 `Applications`，推出 DMG。
3. 从“应用程序”启动；首次启动会请求辅助功能权限（或到 `系统设置 → 隐私与安全性 → 辅助功能` 点 `+` 添加 `/Applications/MouseHover.app` 并打开）。
4. 应用只出现在菜单栏，无 Dock 图标；设置页可配置触发键、生效 App、各目标动作、语言等。

### 没有 Developer ID 时

- 使用默认本地自签名证书执行 `./scripts/package_dmg.sh` 也能生成 DMG（适合本机/团队测试），但**别人的 Mac 上的 Gatekeeper 不会信任该证书**，会提示“无法验证开发者”。接收者需在 `系统设置 → 隐私与安全性` 中手动点“仍要打开”，或执行 `xattr -dr com.apple.quarantine /Applications/MouseHover.app`。
- 同一本地证书签名的后续版本会保持相同的 designated requirement（证书 leaf），接收者授权一次辅助功能后可跨版本保留；但 Gatekeeper 仍需手动绕过一次。
- ad-hoc 签名的版本不建议分发：Gatekeeper 会拦截，且每次重建 TCC 授权失效。

## 权限

### 辅助功能（Accessibility）

1. 首次启动会弹出系统授权提示；未授权时应用不会崩溃，菜单栏显示 `⚠️ 需要辅助功能权限`，设置页显示“未授予”。
2. 也可手动前往：**系统设置 → 隐私与安全性 → 辅助功能**，点 `+` 选择 `/Applications/MouseHover.app`（或从 Finder 拖入）。
3. 授权后点击菜单栏警告项、重新打开菜单，或在设置页点击“重新检测”，即可创建事件监听。应用不做权限轮询。
4. 构建脚本使用本地稳定证书签名；首次授权后重新构建无需重复授权。仅在从旧 ad-hoc 条目升级或更换签名证书时，需要移除旧条目并重新添加一次。

> 不需要“自动化（Automation）”权限：所有打开/点击动作均通过 `CGEvent` 合成鼠标事件完成。

## 使用方式

1. 打开一个 Finder 窗口。
2. 默认配置：按住 `⌥ Option`，把鼠标悬停在文件或文件夹上 300 ms。
   - 动作按目标分别在“打开目标”中配置：文件=双击、文件夹=双击、其他界面元素（按钮、链接、边栏、路径栏、工具栏、文本行等）=单击；也可各自改为单击或右键。
   - 所有动作都通过在光标处发送合成鼠标事件执行（单击 / 双击 / 右键）；Finder 文件夹双击行为跟随 Finder 自身的双击偏好（默认当前窗口进入，如设置了新窗口则新开窗口）。
   - 仅当前台 App 的 bundleIdentifier 在“生效 App”列表中时触发；列表为空时不触发；MouseHover 自身的设置页面不触发。
   - 是否允许悬停触发由“打开目标”复选框控制：文件、文件夹、其他界面元素默认全部勾选。
3. 松开任意已配置的修饰键、移出项目、开始滑动鼠标、Finder 失去前台、按下/拖拽鼠标，都会立即取消待触发；滑动过程中不解析、不判断，停稳约 100 ms 后才重新评估。
4. 实际触发耗时 ≈ 停稳稳定时间（100 ms）+ 悬停时间。
5. 触发后进入 1 秒冷却；同一项目在鼠标移出前不会重复触发。
5. 点击菜单栏图标可启用/停用、查看权限、打开设置、退出；设置页可切换中英文，菜单与设置文案立即更新。

## 配置说明

| 配置项 | 默认值 | 说明 |
| --- | --- | --- |
| `enabled` | `true` | 总开关；关闭后立即取消待触发并停止响应。 |
| `triggerModifiers` | `Option` | 修饰键集合，支持 `Option` / `Command` / `Control` / `Shift` 任意组合。配置的键必须全部按住（子集语义：额外按住的修饰键不影响匹配）；释放任意一个已配置修饰键即取消。空集合表示“无触发键”，需要在设置页显式开启“不使用触发键”，会显示误触发提示；延迟低于 300 ms 时额外警告但不阻止。 |
| `hoverDelayMs` | `300` | 预置 200/300/500/800 ms，自定义范围 100–2000 ms；越界值会被限制到范围内。鼠标停稳约 100 ms 后才开始计时，滑动中立即取消待触发。 |
| `autoRepeatIntervalMs` | `1000` | Finder 返回/前进按钮悬停保持不动时的自动重复点击间隔，范围 200–5000 ms；越界值会被限制到范围内。 |
| `openFiles` | `true` | 是否允许文件触发；取消勾选时文件后缀输入框禁用（后缀仍保留）。 |
| `openFolders` | `true` | 是否允许文件夹触发。 |
| `openOtherElements` | `true` | 是否允许其他界面元素（按钮、链接、边栏、路径栏、工具栏、文本行等）触发；双击动作下执行单击，右键动作下执行右键。 |
| `fileExtensions` | `[]` | 仅对文件生效，文件夹与 Finder 界面控件不受后缀过滤影响。空数组表示所有文件；支持逗号、空格、全角逗号、顿号分隔；`.pdf` 与 `pdf` 等价，大小写不敏感。 |
| `launchAtLogin` | `false` | 通过 `SMAppService.mainApp` 注册/注销，失败时在设置页显示错误，不影响其他功能。 |
| `fileAction` | `doubleClick` | 文件目标的动作：`singleClick` / `doubleClick` / `rightClick`。 |
| `folderAction` | `doubleClick` | 文件夹目标的动作：`singleClick` / `doubleClick` / `rightClick`。 |
| `otherAction` | `singleClick` | 其他界面元素目标的动作：`singleClick` / `doubleClick` / `rightClick`。 |
| `effectiveBundleIDs` | `["com.apple.finder"]` | 生效 App 的 bundleIdentifier 列表，可多选；仅当前台 App 命中时触发。默认仅访达。 |
| `language` | `zh-Hans` | 界面语言：`zh-Hans` 简体中文 / `en` English；修改后菜单与设置窗口立即更新。 |

配置保存在标准 `UserDefaults` 域，键名即上表字段名。旧版 `openTarget`（`foldersOnly` / `filesOnly` / `both`）自动迁移到 `openFolders` / `openFiles`；旧版 `monitoredApp` 迁移到 `effectiveBundleIDs`；旧版 `openSidebarItems` / `openPathBarItems` / `openNavigationButtons` 组合迁移到 `openOtherElements`（未设置时默认 `true`）；旧版单一 `triggerAction` 自动迁移到 `fileAction` / `folderAction` / `otherAction`（`doubleClick` → 双击/双击/单击，`rightClick` → 全部右键）。所有修改立即生效并持久化。

## 项目结构

```text
MouseHover/
  App/
    MouseHoverApp.swift
    AppDelegate.swift
  MenuBar/
    StatusItemController.swift
  Core/
    HoverMonitor.swift
    HoverStateMachine.swift
    TriggerKeyMatcher.swift
    SystemTargetResolver.swift
    ActionPlanner.swift
    OpenTargetFilter.swift
    OpenActionService.swift
    PermissionService.swift
    LaunchAtLoginService.swift
  Settings/
    SettingsView.swift
    SettingsStore.swift
    Localization.swift
  Tests/
    HoverStateMachineTests.swift
    TriggerKeyMatcherTests.swift
    OpenTargetFilterTests.swift
    ActionPlannerTests.swift
    SettingsStoreTests.swift
Resources/Info.plist
Resources/MouseHover.icns
scripts/build_app.sh
scripts/setup_signing_identity.sh
scripts/package_dmg.sh
scripts/make_icon.sh
scripts/make_icon.swift
Package.swift
```

实现要点：

- 状态机 `HoverStateMachine` 为纯逻辑，时间注入，单测覆盖调度、取消、冷却、触发后去重。
- 设置窗口使用纯 AppKit（`NSViewController` + `NSStackView`），不依赖 SwiftUI 宏插件。
- 事件回调在主线程序列；AX 解析放到串行后台队列，鼠标移动时做 25 ms 最小间隔去抖、同位置 150 ms 缓存，且只应用最新一次请求结果。
- 定时器为可取消的 `DispatchWorkItem` + 代际校验，无常驻高频 Timer。

## 已知限制

1. **文件夹打开方式**：所有动作均为合成鼠标事件，不要求自动化权限。Finder 内容区文件夹双击是否在当前窗口进入取决于 Finder 自身设置；如需强制当前窗口进入需使用自动化 AppleScript，本版本未启用。合成事件带本应用标记，监听器忽略自身事件，避免自我触发。
2. **触发键范围**：仅支持修饰键组合；不支持字母、数字、功能键（结构上可扩展）。
3. **目标识别**：通过 `AXUIElementCreateSystemWide` → `AXUIElementCopyElementAtPosition` 获取光标下元素并向上遍历：文件/文件夹要求命中元素（或条目型祖先）暴露有效 file URL（`AXURL` / `AXDocument`，`filePathURL` 转换），并排除覆盖大部分窗口的容器；Finder 列表/分栏视图会回退读取命中 `AXRow` 子元素上的 `AXURL`，因此悬停在整行任意列（名称/日期/大小/空白）都识别为对应文件/文件夹；找不到文件 URL 的元素统一归为“其他界面元素”。Finder 工具栏/边栏/路径栏强制归为“其他界面元素”（执行单击/右键）。App 不暴露 AX 树或 file URL 时按其他元素处理（仍可单击），因此跨 App 的文件/文件夹识别取决于目标 App 的 AX 实现。不同 Finder 视图、macOS 版本、多显示器/Stage Manager/全屏下元素层次可能不同，极端情况可能漏判。
4. **任意位置单击的风险**：生效 App 中悬停会自动点击其他界面元素（按钮、对话框操作、链接等），可能触发非预期操作；建议保持触发键（默认 Option）、仅添加可信 App，并谨慎使用无触发键模式。
5. **返回/前进自动重复**：悬停停止在返回/前进按钮上会按“自动重复间隔”（默认 1000 ms，可配置 200–5000 ms）重复点击，直到按钮禁用（如无历史）、光标移动、松开触发键、切换 App 或关闭启用开关；只对 Finder 返回/前进按钮启用自动重复。
6. **文件删除/移动**：解析时要求路径存在；定时器触发前再次校验 `fileExists`，不存在则取消且不进入冷却。
7. **同项目去重**：触发后保持悬停不会重复打开，需移出项目后重新悬停；冷却期内不调度新的触发。
8. **额外修饰键**：按“配置的修饰键全部按下即匹配”的子集语义实现，额外修饰键不阻止触发。
9. **权限生效时机**：不做轮询，授权后需通过菜单栏或设置页“重新检测”创建事件监听。
10. **开机启动**：`SMAppService.mainApp` 依赖 App bundle、签名与稳定路径；从 `build/` 运行或 ad-hoc 签名环境下注册可能失败，失败原因会显示在设置页；状态为 `requiresApproval` 时需在 **系统设置 → 通用 → 登录项** 中允许。
11. **网络卷 / iCloud 占位文件**：能解析到 URL 就尝试打开；失败通过 `os.Logger`（subsystem `com.mousehover.app`）记录，不弹窗。
12. **未做自动化验证的部分**：本开发环境没有完整 Xcode，未运行 `xcodebuild`；`SMAppService` 注册、多显示器/Stage Manager、触发时延与拖拽场景需按下方清单人工验证。Finder 解析、滑动暂停与合成单击/双击已通过本地端到端测试进程验证（见测试结果）。
13. **本地签名证书**：`MouseHover Local Signing` 是登录钥匙串中的自签名证书（非 Apple 开发者证书），仅用于本机保持 TCC 授权稳定，未做公证；如需分发应替换为正式 Developer ID 签名与公证。若证书创建失败构建脚本会回退 ad-hoc，此时重建后仍需重新授权。

## 测试结果

### 单元测试

覆盖 5 个测试文件共 47 个用例：

- `HoverStateMachineTests`（16）：调度与触发、滑动暂停/停稳重计、触发后滑动不重复、修饰键按下/松开/重按、移出取消、拖拽取消、不同目标不受冷却限制、同目标冷却期内禁止重入、同目标去重、切换目标、提前定时容错、自定义延迟、重置。
- `TriggerKeyMatcherTests`（8）：空配置、单键、组合键、额外修饰键、释放取消、非修饰 flags 忽略、显示文案。
- `OpenTargetFilterTests`（8）：文件/文件夹复选框独立组合、其他界面元素开关、空后缀、多后缀大小写/点号、不匹配、文件夹忽略过滤、其他元素不受后缀过滤、输入解析。
- `ActionPlannerTests`（3）：默认按目标动作（文件双击/文件夹双击/其他单击）、自定义按目标动作、旧触发动作迁移。
- `SettingsStoreTests`（12）：默认值、持久化往返、旧版 `openTarget` 迁移、旧版界面开关与 `monitoredApp` 迁移、bundleId 去重、旧 `triggerAction` 迁移、非法值回退、空触发键持久化、悬停时间与自动重复间隔范围钳制、后缀规范化、变更回调。

结果：**47/47 通过，0 断言失败**。

```bash
swift test   # 需要完整 Xcode 工具链提供 XCTest
```

GitHub Actions：`.github/workflows/tests.yml` 在 push 到 `main`、PR 和手动触发时，在 `macos-15` runner 上执行 `swift test` 与 `swift build -c release`。

本机只有 Command Line Tools、没有 XCTest 框架，因此使用临时 XCTest 兼容 runner 直接编译同一批测试源文件执行，结果为 `合计: 47/47 通过, 0 个断言失败`。

### 构建与运行

- Release 构建成功，生成 `build/MouseHover.app`，稳定本地证书签名有效，`Info.plist` 中 `LSUIElement = true`。
- 连续两次重建验证：二进制哈希不同，但 `codesign -dr -` 输出的 designated requirement 均为 `identifier "com.mousehover.app" and certificate leaf = H"788c92f4b29fa81d9511595063f857dc17b93233"`，保持一致。
- 启动后进程常驻且仅出现在菜单栏（无 Dock 图标）。
- 设置页布局冒烟验证通过：内容可滚动（视口 600×700，文档 600×864）；打开目标每项带独立动作下拉（默认 文件=双击 / 文件夹=双击 / 其他=单击），取消勾选后对应动作禁用；切换 English 后动作选项为 Single-click / Double-click / Right-click，设置页已无自动化相关项。
- Finder 当前窗口导航脚本已用 `osascript` 对真实 Finder 窗口验证（含空格与双引号路径），可将 `front window` 的 `target` 切换到目标文件夹且不新开窗口。
- 本地端到端测试进程（使用开发环境已有权限，直接驱动 `HoverMonitor`）验证通过：
  - 滑动暂停：在文件夹条目上连续滑动 0.7 s 不触发；停止移动后触发并在当前 Finder 窗口进入文件夹（窗口数保持 1）。

### 性能实测

测量条件：Release 构建，macOS 27.2.1 arm64，启动 10 秒后每 2 秒用 `ps -o %cpu,rss` 采样 5 次；当前未授予辅助功能权限（事件监听未创建，处于菜单栏空闲状态）。

| 指标 | 目标 | 实测 |
| --- | --- | --- |
| 空闲 CPU | < 1% | **0.0%**（5 次采样均为 0.0%） |
| 常驻内存 RSS | < 80 MB | **57.2–66.8 MB**（最新构建，启动后 8–12 s 采样）；较早构建为 28.4–40.5 MB |

> 授权后事件监听建立，空闲状态仍为事件驱动；触发延迟 ±50 ms 与触发到调用打开动作 <100 ms 需在真机授权后结合手动清单/Instruments 实测。

## 手动测试清单

准备：`open build/MouseHover.app`；在 `/tmp` 准备测试文件夹，包含文件夹与 `a.pdf`、`b.PDF`、`c.txt`、`d.docx` 等文件。

**基础与权限**

- [ ] 启动后只在菜单栏出现，Dock 中没有图标。
- [ ] 未授权时不崩溃：菜单栏显示 `⚠️ 需要辅助功能权限`，设置页显示“未授予”，点击按钮跳到系统设置辅助功能页。
- [ ] 授权后通过菜单或设置页“重新检测”生效，菜单显示“已授予”。
- [ ] 配置修改后立即生效，退出重启后保持。
- [ ] 深色模式下菜单栏图标（template）可见。

**核心触发**

- [ ] 默认配置：Finder 前台按住 `Option` 悬停文件 300 ms，用默认应用打开。
- [ ] 默认配置：悬停文件夹，用 Finder 打开；记录是当前窗口还是新窗口（已知限制）。
- [ ] 默认动作：文件=双击（默认应用打开）；文件夹=双击（跟随 Finder 偏好，默认当前窗口进入）；其他界面元素=单击；不弹出自动化授权。
- [ ] 分别把文件/文件夹/其他界面元素动作改为单击/双击/右键，行为随之变化；取消勾选后对应目标不触发且动作下拉禁用。
- [ ] 打开 MouseHover 设置窗口并在其内部悬停：不触发任何动作。
- [ ] 右键动作：悬停后在光标处弹出右键菜单，不触发重复打开；菜单操作正常。
- [ ] 生效 App 默认仅“访达”；切到其他 App 为前台时不触发；添加 TextEdit 等 App 后可多选生效；移除全部 App 后不触发并显示警告。
- [ ] 添加运行中的 App 菜单能列出并添加当前运行 App；NSOpenPanel 支持多选 .app。
- [ ] 设置页切换 English：菜单栏与设置窗口文案立即变英文；重启后保持；切回简体中文正常。
- [ ] 勾选“其他界面元素”：在 Finder 侧边栏、路径栏、返回/前进、共享按钮上悬停执行单击；取消勾选后这些位置不触发。
- [ ] 在其他 App（如 TextEdit/浏览器）中悬停按钮/链接执行“其他界面元素”配置的动作；检测到文件/文件夹时执行其配置动作。
- [ ] 触发键改为 `Option+Command`：两者同时按住才触发，只按其中一个不触发。
- [ ] 组合键按住悬停中，释放任意一个修饰键：立即取消，不打开。
- [ ] `Command` 单键、`Control+Shift` 等组合正常工作。
- [ ] 触发键设为“无”：设置页显式开关开启并显示误触发提示；延迟 <300 ms 时显示警告但不阻止；悬停达到延迟即触发。
- [ ] 悬停时间选 200/300/500/800 ms 与自定义 150 ms：行为与选择一致并持久化。
- [ ] 快速划过多个项目：不触发；在单个项目上来回缓慢滑动：不触发。
- [ ] 滑动停止后开始计时，达到延迟后触发（总耗时约停稳 100 ms + 悬停延迟）。
- [ ] 稳定驻留达到延迟：触发；中途移出项目：取消。
- [ ] 鼠标左键按下/拖拽文件时：不触发。
- [ ] 触发后立即移动到另一个项目：不同目标可正常触发；同一目标在 1 秒冷却内重新进入不重复触发。
- [ ] Finder 列表视图悬停文件夹整行任意位置（名称/日期/大小/空白列）都执行配置的双击动作。
- [ ] 连续下钻多层文件夹（间隔小于 1 秒）每次都能正常打开，不降级为单击。
- [ ] 自动重复间隔（默认 1000 ms，范围 200–5000 ms）修改后立即生效并持久化。
- [ ] 悬停 Finder 返回/前进按钮保持不动：按自动重复间隔连续后退/前进，到无历史（按钮禁用）或移动鼠标后停止。
- [ ] 在同一项目上保持悬停：不会重复打开；移出后重新悬停可再次触发。

**过滤**

- [ ] 仅勾选“文件夹”：悬停文件不触发，悬停文件夹触发。
- [ ] 仅勾选“文件”：悬停文件夹不触发，悬停文件触发。
- [ ] “文件”“文件夹”都取消勾选：内容区均不触发，后缀输入框禁用。
- [ ] 后缀 `pdf, docx`：`a.pdf`、`b.PDF`、`d.docx` 触发，`c.txt` 不触发且不进入冷却。
- [ ] 后缀输入 `.pdf` 与 `pdf` 等价；清空后缀后所有文件触发。
- [ ] 后缀过滤存在时悬停文件夹仍可触发（勾选文件夹）。
- [ ] 路径栏/边栏/返回前进属于“其他界面元素”，勾选时悬停执行单击（导航/点击），取消勾选时不触发。
- [ ] 悬停其他 App 的空白/文本等其他元素时执行单击（注意可能误点按钮，保持触发键）。

**边界情况**

- [ ] Finder 不是前台应用或未运行：不触发；悬停中切换到其他应用：立即取消。
- [ ] Finder 空白区/边栏/工具栏：归类为其他元素，勾选“其他界面元素”时执行单击，取消勾选时不触发；滑动/拖拽/冷却规则同样适用。
- [ ] 悬停等待期间删除/移动该文件：定时器到点后不打开、不进入冷却。
- [ ] 网络卷或 iCloud 占位文件：尝试打开；失败时在 Console 查看 `com.mousehover.app` 日志。
- [ ] 多显示器、Stage Manager、全屏 Finder：按屏幕坐标能正确解析对应项目。
- [ ] 开机启动开关：注册/注销成功且重启后状态保持；若注册失败设置页显示错误且其他功能可用；`requiresApproval` 时系统设置登录项中有提示。
- [ ] 空闲 CPU <1%、内存 <80 MB（Activity Monitor / `ps`）。
- [ ] 触发延迟误差在 ±50 ms 内、触发到打开调用 <100 ms（可结合日志/Instruments 验证）。

## License

MIT，见 [LICENSE](LICENSE)。
