<div align="center">

<img src="docs/images/logo.png" alt="GithubStore Logo" width="160" height="160" />

# GithubStore

**GitHub Release 订阅追踪与下载辅助工具**

基于 Flutter 的 Windows 桌面应用：自动追踪订阅仓库的最新 Release、匹配 Windows 安装包，一键发送到 Ghost Downloader（`ghd`）下载，并管理下载后的后续动作。

[![version](https://img.shields.io/badge/version-v1.0.1-blue)](README.md)
[![license](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![platform](https://img.shields.io/badge/platform-Windows%20x64-0078D6)](#)
[![flutter](https://img.shields.io/badge/Flutter-3.50-54C5F8)](#)

</div>

---

## 目录

- [功能特性](#功能特性)
- [文件名匹配规则](#文件名匹配规则)
- [下载加速源](#下载加速源)
- [截图](#截图)
- [快速开始](#快速开始)
- [目录结构](#目录结构)
- [ghd 命令对照](#ghd-命令对照)
- [开发与构建](#开发与构建)
- [自动打包](#自动打包)
- [更新日志](#更新日志)
- [技术栈](#技术栈)
- [许可证](#许可证)

---

## 功能特性

### 📦 订阅追踪

- **订阅管理**：添加 / 编辑 / 删除 GitHub 仓库订阅，支持三类链接
  - 仓库主页：`https://github.com/owner/repo`
  - Releases 页面：`https://github.com/owner/repo/releases`
  - 固定 Tag：`https://github.com/owner/repo/releases/tag/v1.2.3`
  - 未指定 Tag 时自动跟随最新 Release；Latest 不存在时回退到 Releases 列表首条。
- **附件匹配**：支持完整文件名精确匹配、`{version}` 版本占位符模板和正则表达式三种写法，模板留空时自动优先挑选 Windows 安装包（exe / msi / zip），排除 sha256 / sig / txt 等校验文件。详见[文件名匹配规则](#文件名匹配规则)。
- **版本通道**：可选择跟随「最新稳定版」或「最新预览版（Pre-release）」。
- **实时预览**：添加 / 编辑订阅时，查询后在下方的名称列表中列出当前 Release 的全部附件；匹配不上的附件不会自动选中，点击某个文件名即可把完整文件名填入模板；模板输入框失去焦点（鼠标离开）后才重新匹配。模板上方会实时提示 `{version}` 当前对应的版本号及语法说明。
- **每次下载重新匹配**：点击「下载」时会重新请求最新 Release 并按模板重新匹配附件；匹配成功会同步更新卡片上的版本、资源与时间，匹配失败直接报错，不会下发旧链接。
- **未匹配也照常检查更新**：模板当前匹配不到附件时（例如新版本还没把对应的包打包上传），订阅仍会参与定时检测与手动检查更新，版本号和更新时间照常刷新；等后续版本打包出来会自动恢复匹配并提示更新。
- **更新红点**：记录已下载版本基线；从未下载过、或基线之后出现新版本时，卡片左上角显示红点；有新版本时版本号与更新时间变红。
- **启动自动检测**：启动后可自动刷新全部订阅（可在设置中关闭）。
- **卡片排序**：支持按更新时间倒序，或自定义顺序（切换到「自定义排序」后长按卡片拖拽调整，拖拽时提示插入位置）；排序方式与顺序持久化保存。
- **更多操作**：编辑订阅、忽略当前版本、删除订阅；支持复制下载链接、打开 Release 页面。

### ⬇️ 下载器集成（Ghost Downloader / `ghd`）

- 在「设置」中配置 `ghd` 命令行路径与下载保存目录；**应用不内置任何默认路径**，未配置时无法下载，添加订阅或触发下载会给出明确提示。
- 卡片「下载」按钮通过 `ghd add <url> -o <目录> --name <文件名>` 把资源发送到 Ghost Downloader。
- **下载管理页**：通过 `ghd tasks` 拉取任务列表，展示名称、状态、进度、大小、保存目录；支持开始 / 暂停 / 移除，以及「打开文件」「打开文件夹」（在资源管理器中定位并选中已下载文件）。
- **后台静默刷新**：任务列表在后台轮询刷新；存在下载中任务时持续跟踪，全部完成后停止。
- 任务完成后自动回填当前 GitHub 资源的版本与更新时间作为红点基线，并按订阅配置执行下载完成后的动作。

### 🛠️ 下载完成后动作（按订阅配置）

| 动作 | 说明 |
| --- | --- |
| 什么都不做 | 仅记录基线 |
| 直接运行 | 拉起已下载的 exe（可配置附加命令行参数，如 `/S /R /NS` 静默安装并打开）；非 exe 走系统默认关联打开 |
| 移动到指定目录 | 移动到该目录下并保留下载文件的原文件名；目录不存在时自动创建，移动完成后按附加参数运行移动后的程序 |
| 直接替换指定文件 | 「移动目标」填完整文件路径（如 `D:\Software\App\App.exe`）时，新文件直接替换该路径的文件，文件名可与下载文件名不同，父目录不存在会自动创建 |

移动 / 替换的细节：

- 覆盖前先结束占用目标文件的进程（`taskkill /IM <文件名> /T /F`，完整文件路径模式下目标名与下载文件名不同时会分别处理），并轮询等待文件句柄释放。
- 旧文件仍被占用（如以管理员权限运行、无法结束）时，将旧文件改名为 `xxx.old.<时间戳>` 让位后再放入新文件；仍失败则用红色错误横幅提示「目标文件正被占用，请先关闭旧版本后重试」，不会清空下载任务列表。
- 同盘用重命名瞬时完成，跨盘符自动退化为「复制 + 删除源文件」；下载目录与目标为同一文件时直接运行、不删除。
- 目标填写判定：已存在的文件夹、以 `\` 或 `/` 结尾、或无扩展名的路径视为目录；已存在的文件或最后一段带扩展名的路径视为完整文件路径。
| 打开下载目录 | 在资源管理器中打开任务保存目录 |

> 下载完成后的运行、移动等操作以管理员权限执行。

### 🔔 托盘、自启与通知

- **系统托盘**：右键托盘菜单包含「我的应用」「下载管理」「退出」；关闭主窗口时静默收起到托盘。
- **开机自启**：可在设置中开启（**默认关闭**），开启后开机静默启动到托盘，不弹主窗口。
- **定时检测**：可设置关闭、30 分钟、1 小时、2 小时轮询订阅更新。
- **通知提醒**：有新版本、下载完成、下载失败时通过右下角系统通知提醒；可在设置中关闭系统通知，关闭后仅保留应用内横幅（主题色 / 错误红色），横幅自动关闭。

### 💾 其他

- **Token 配置**：设置中填入 GitHub Personal Access Token（可选），保存前调用 `/user` 校验有效性；Token 仅保存在本机，不上传仓库。
- **本地持久化**：订阅列表、Token、下载器路径与目录、排序方式、窗口位置、加速源配置等全部保存在软件运行目录下的 `config.json`（与 exe 同级），不依赖系统注册表或应用数据目录；仅记录窗口位置，不记录窗口大小。
- **界面图标**：窗口 / 任务栏 / 托盘 / 应用内顶栏统一使用白猫抱购物袋（下载箭头）图标。

---

## 文件名匹配规则

订阅对话框的「文件名匹配模板（可选）」支持以下写法（按顺序尝试，均忽略大小写）：

| 写法 | 说明 | 示例 |
| --- | --- | --- |
| 完整文件名 | 整名精确匹配 | `App-1.2.3-windows-x64.exe` |
| `{version}` | 替换为当前 Release 的 Tag 版本号（**保持原样**：Tag 带 `v` 就带，不带也不额外添加）；匹配时兼容附件名带 / 不带前导 `v` | `reims-go-v{version}-windows-amd64.zip` |
| 正则表达式 | 按正则匹配，包含即命中（非法正则不报错，按普通文件名处理） | `.*zip`、`^reims-go-.*\.zip$` |
| 留空 | 自动按 Windows 安装包匹配（exe 优先，其次 zip / msi） | — |

- 匹配不到附件时**不会自动选中**任何文件，也不会挑一个“相似”的包；名称列表会列出当前 Release 的全部附件，点击某个名称即可把完整文件名填入模板，保存后按该模板精确匹配。
- 模板输入框上方的语法提示会实时展示 `{version}` 当前对应的版本号：未查询前显示「变量，替换为当前获取到的版本号」，查询成功后显示为「变量，替换为当前获取到的版本号「vX.Y.Z」」。
- 模板输入框在**失去焦点（鼠标离开 / 点击其它地方）或按回车**后才重新匹配，不会边打字边请求。
- 定宽模板（如 `App-1.2.3-windows-x64.exe`）只匹配同名文件；需要跨版本自动匹配请使用 `{version}` 或正则。

---

## 下载加速源

「设置 → 下载加速源」可为 GitHub 资源下载配置镜像加速：

- **总开关**：默认**关闭**，开启后发送给 ghd 的 GitHub 下载链接会自动替换为当前选中的加速源；关闭时使用原始链接。
- **内置加速源**（不可删除，点击可切换为当前使用）：
  - `https://gh-proxy.com/{url}`
  - `https://cdn.gh-proxy.org/{url}`
  - `https://ghproxy.053000.xyz/{url}`
- **自定义加速源**：输入模板（如 `https://example.com/{url}`）后回车或点「添加」；`{url}` 会替换为原始下载链接，不写占位符时自动拼接在模板后面（缺少 `/` 会自动补齐）。自定义项可删除，重复或非 `http(s)://` 开头会被拦截提示。
- **测速并自动选最快**：并发通过各加速源下载真实 GitHub Release 附件的前 1 MB 计算速度，单个加速源 **20 秒超时**；逐个显示「耗时 ms · KB/s」或失败原因，全部完成后自动选中速度最快的加速源并保存。
- 配置持久化在 `config.json` 的 `accel_enabled` / `accel_custom_sources` / `accel_active` 字段。

---

## 截图

| 主页（我的应用） | 下载管理 |
| :---: | :---: |
| ![主页](docs/screenshots/home.png) | ![下载管理](docs/screenshots/downloads.png) |

| 设置 |
| :---: |
| ![设置](docs/screenshots/settings.png) |

---

## 快速开始

### 前置条件

- Windows 10 / 11（x64）
- 已安装 [Ghost Downloader](https://github.com/)（`ghd` 命令行工具）
- 如需编译源码，安装 Flutter 3.50 / Dart 3.14 与 VS「使用 C++ 的桌面开发」工作负载

### 配置下载器

1. 启动 GithubStore，打开「设置」。
2. 填写 `ghd` 命令行完整路径与下载保存目录（二者均为必填，留空时不能下载）。
3. 可选：填写 GitHub Personal Access Token 以提高 API 限额；保存时自动校验。

### 添加订阅

1. 点击主页「添加应用」。
2. 粘贴 GitHub 仓库 / Releases / Tag 链接，选择版本通道，按需填写文件名匹配模板（写法见[文件名匹配规则](#文件名匹配规则)，下方名称列表点击文件名可自动填入模板）。
3. 选择下载完成后的动作（直接运行 / 移动到目录 / 打开目录）及运行参数（如 `/S /R /NS`）。
4. 保存后卡片出现在主页，点击「下载」会重新查询最新 Release 并匹配附件后发送到 ghd。
5. 如需使用镜像下载，可在「设置 → 下载加速源」中开启开关并测速选择最快的加速源。

---

## 目录结构

```
lib/
├── main.dart                      # 应用入口，注入全局状态与主题
├── theme.dart                     # 浅色主题、配色与版本号
├── models/
│   ├── subscription.dart         # 订阅配置模型（含下载基线、序列化）
│   ├── github_asset.dart          # Release 附件模型
│   └── download_task.dart         # ghd 下载任务模型与状态映射
├── services/
│   ├── app_state.dart             # 全局状态：订阅、任务、Token、设置、刷新、加速源
│   ├── github_service.dart        # GitHub REST API：Release 查询、Token 校验、附件挑选
│   ├── github_parser.dart         # 链接解析 + 文件名模板 / 完整文件名 / 正则匹配
│   ├── accel_service.dart         # 下载加速源模板拼接与测速（20 秒超时）
│   ├── ghd_service.dart           # 调用 ghd CLI：tasks / add / pause / start / remove
│   ├── post_action_service.dart   # 下载完成后动作：运行 / 结束进程后移动 / 打开目录
│   ├── notification_service.dart  # 右下角系统通知
│   ├── tray_service.dart          # 系统托盘图标与右键菜单
│   ├── tray_controller.dart       # 托盘与主窗口状态联动
│   ├── banner_service.dart        # 应用内横幅提醒
│   ├── desktop_bridge.dart        # 桌面端原生能力桥接（退出 / 自启等）
│   └── storage_service.dart       # 本地持久化（运行目录 config.json）
├── pages/
│   ├── home_page.dart             # 主页：我的应用 / 下载管理 双标签 + 卡片网格
│   └── downloads_page.dart        # 下载管理：任务列表与简单管理
├── widgets/
│   ├── app_card.dart              # 订阅卡片（红点、下载 / 复制 / 打开、编辑菜单）
│   ├── subscription_dialog.dart    # 添加 / 编辑订阅对话框（语法提示、失焦刷新、名称列表）
│   ├── settings_dialog.dart       # 设置：Token、ghd 路径、下载目录、加速源、通知与自启
│   └── banner_view.dart           # 应用内横幅组件
└── utils/
    └── format.dart                # 北京时间 / 相对时间格式化
```

---

## ghd 命令对照

| 应用内操作 | 对应 ghd 命令 |
| --- | --- |
| 拉取任务列表 | `ghd tasks` |
| 发送下载 | `ghd add <url> -o <目录> --name <文件名>` |
| 暂停 | `ghd pause <taskId>` |
| 继续 | `ghd start <taskId>` |
| 移除 | `ghd remove <taskId>` |

---

## 开发与构建

```bash
# 拉取依赖
flutter pub get

# 本地运行
flutter run

# 静态检查
flutter analyze --no-pub

# 构建 Windows Release（产物在 build/windows/x64/runner/Release/）
flutter build windows --release

# 运行测试
flutter test
```

---

## 自动打包

仓库内置 GitHub Actions 工作流 [`.github/workflows/release.yml`](.github/workflows/release.yml)：

- **触发条件**：推送 `v*` 标签，或在 Actions 页面手动 `workflow_dispatch`。
- **流程**：安装 Flutter 3.50.4 → `pub get` → `analyze` → `build windows --release` → 将整个 Release 目录压缩为 `GithubStore-<版本>-windows-x64.zip`。
- **发布**：推送标签时自动创建 GitHub Release 并上传该压缩包；手动触发时仅作为构建产物上传。

```bash
# 打标签并推送以发布 Release
git tag v1.0.1
git push origin v1.0.1
```

---

## 更新日志

### v1.0.1

- **下载加速源**：设置中新增加速源开关（默认关闭），内置 `gh-proxy.com`、`cdn.gh-proxy.org`、`ghproxy.053000.xyz` 三个源，支持自定义添加 / 删除，测速（单源 20 秒超时）后自动选择最快的源。
- **文件名匹配增强**：支持 `{version}` 变量（取 Release Tag 原样，带 `v` 就带）、完整文件名精确匹配、正则表达式（如 `.*zip`）三种写法；模板上方展示语法说明与当前版本号实际值；模板改为失焦 / 回车后刷新；匹配失败不自动选中，点击名称列表可填入模板。
- **每次下载重新匹配**：点击下载前重新请求最新 Release 并按模板匹配附件，匹配失败直接报错、不下发旧链接。
- **未匹配也检查更新**：模板当前匹配不到附件时仍照常参与更新检测，后续版本打包后会恢复匹配。
- **界面与细节**：应用内顶栏改用新猫咪图标；窗口位置持久化只记录坐标不记录大小。
- **下载完成后移动增强**：移动目标支持填目录（保留原文件名移入）或完整文件路径（直接替换该文件）；覆盖被占用的旧文件时自动结束进程、等待释放、改名让位，失败以红色横幅提示且不影响任务列表。

---

## 技术栈

- **框架**：Flutter 3.50 / Dart 3.14
- **网络**：`http` 调用 GitHub REST API；`dart:io Process` 调用 ghd CLI
- **状态管理**：`provider`
- **其他**：`url_launcher` 打开 Release 页面，`intl` 时间格式化，`tray_manager` 系统托盘，`windows_notification` 系统通知
- **持久化**：`dart:io` 文件读写，配置存运行目录 `config.json`

---

## 许可证

本项目基于 [MIT License](LICENSE) 开源。
