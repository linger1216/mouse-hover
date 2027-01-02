# MouseHover

[English](README.en.md)

**少点鼠标，手指不疼。**

MouseHover 是一个 macOS 菜单栏小工具：鼠标在 Finder（或其他 App）里悬停一下，就自动帮你双击打开、进入文件夹、点击按钮、后退/前进或激活窗口。

## 解决什么问题

- 手指痛、手腕酸：反复双击文件夹、连点返回、来回点按钮。
- 把重复点击换成“悬停一下”：按住 `⌥ Option` 停在目标上约 0.3 秒即可触发。

## 怎么用

- 悬停**文件 / 文件夹** → 双击：文件用默认应用打开，文件夹在当前 Finder 窗口进入。
- 悬停**按钮、边栏、路径栏**等 → 单击。
- 悬停 Finder **返回 / 前进**按钮不动 → 连续后退 / 前进（默认每秒一次）。
- 触发方式可选：**停留**（默认，停稳后触发）、**快速左右滑动**（在同一目标上快速左右摆动立即触发：手势起点与终点须落在同一控件上、垂直摆动不超出一行，列表视图可大范围左右滑；无触发键时阈值更严）、**两者皆可**。
- 悬停**未激活窗口**（可选开启）→ 激活到前台，不发送点击。
- **安全**：密码框与文本输入框永不触发；安全模式给按钮等界面元素额外 300 ms 等待（默认开启）。
- **全局快捷键**：按一次启用，再按一次停用；触发时可选提示音 + 鼠标处涟漪动画（菜单栏图标不变）。
- 设置页可改触发键、悬停时间（可按文件/文件夹/其他元素分别设置）、动作、生效 App、菜单栏图标、中英文等。
- 菜单栏支持暂停 5/30 分钟或自定义时长、诊断信息；更新后首次打开会弹出简短的版本更新说明。

## 安装

一键安装（推荐）：

```bash
curl -fsSL https://raw.githubusercontent.com/linger1216/mouse-hover/main/scripts/install.sh | bash
```

或手动：从 [Releases](https://github.com/linger1216/mouse-hover/releases/latest) 下载 DMG，拖入 Applications。

或 Homebrew：

```bash
brew tap linger1216/mouse-hover https://github.com/linger1216/mouse-hover
brew install --cask mousehover
```

首次启动请在 **系统设置 → 隐私与安全性 → 辅助功能** 中勾选 MouseHover。

## 默认行为

| 项目 | 默认 |
| --- | --- |
| 触发键 | `⌥ Option`（可组合，也可设为无） |
| 悬停时间 | `300 ms`（滑动中不触发；可分别设置文件/文件夹/其他元素延迟） |
| 触发方式 | 停留（可选快速左右滑动） |
| 安全模式 | 开（其他界面元素额外 +300 ms） |
| 触发反馈 | 开（提示音 + 鼠标涟漪动画，可关闭） |
| 生效 App | 访达 |
| 文件 / 文件夹 | 双击 |
| 其他界面元素 | 单击 |
| 返回/前进自动重复 | `1000 ms` |
| 自动更新 | 开启（GitHub Release） |

## 自动更新

- 启动后自动检查 GitHub Release；关于页可查看版本号、手动检查、查看下载进度并一键安装重启，失败可重试或打开发布页。
- 更新后首次打开显示当前版本与简短 change log。
- Release 同时提供 Universal（默认下载）与 `arm64` / `x86_64` 独立 DMG。
- 本地自签名版本首次安装若被 Gatekeeper 拦截，可执行：
  ```bash
  xattr -dr com.apple.quarantine /Applications/MouseHover.app
  ```
  （一键安装脚本已自动处理。）

## 说明

- 仅需辅助功能权限；除检查/下载更新外不联网、无遥测。
- 支持 macOS 13+，Universal Binary（arm64 + x86_64）；实测空闲 CPU 0%、内存约 71 MB。
- 发布：版本 tag 触发 GitHub Actions 构建并校验三种架构 DMG；配置 Secrets `MOUSEHOVER_P12_BASE64` / `MOUSEHOVER_P12_PASSWORD`（见 `scripts/export_signing_identity.sh`）可让 CI 与本地使用同一签名证书。
- MIT License · 作者 lid.guan · [GitHub](https://github.com/linger1216/mouse-hover) · lid.guan@gmail.com
