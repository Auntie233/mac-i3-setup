# mac-i3-setup

一套专为 **Apple Silicon macOS** 打造的 **纯键盘 i3wm / Omarchy 风格桌面环境**，无需 Homebrew，一条命令即可在全新 Mac 上复原完整工作流。

## 包含内容

| 模块 | 组件 | 核心特性 |
| --- | --- | --- |
| **平铺窗口管理** | **AeroSpace** + **JankyBorders** | `Option` 作为 `$mod`，1-9 数字工作区无动画秒切、Hyprland 同款彩色聚焦边框、自动浮动小窗 |
| **无边框半透明终端** | **Ghostty** + **Inconsolata / Sarasa Term SC** | 隐藏 macOS 红黄绿标题栏 + 原生毛玻璃半透明 + 关窗即退 + 中英文分离（英文 Inconsolata、中文更纱黑体） |
| **纯净原生启动器** | **TaiLauncher**（自研 Swift/AppKit） | 类似 Linux `rofi`，零冗余无 Store，自动同步当前主题配色与毛玻璃，支持中/英/拼音缩写搜索，常驻内存极低 |
| **7 套联动主题** | **`tai-theme`**（移植自 `omarchy-themes`） | 一键联动：桌面壁纸 + macOS 深浅模式 + JankyBorders 边框色 + AeroSpace 间距 + Ghostty & Terminal 配色 |
| **AI CLI 套件** | **Antigravity CLI (`agy`)** + **Codex CLI (`codex`)** | 官方原生安装包 + 封装为 `Option + D` 可直接用 Ghostty 启动的 `.app` |
| **免费数据库工具** | **Beekeeper Studio** + **LazySQL** + **Tiny RDM** | 多库 SQL 图形界面 + 终端键盘流 SQL + 轻量免费 Redis 客户端 |
| **极简 Dock** | **macOS 紧凑常驻 Dock** | 图标缩至 `36px`、常驻显示、关闭放大特效与“最近使用”区，小巧克制不抢画面 |
| **一键风格切换** | **`tai-mode`** + **`切换桌面风格.app`** | 一键在 **i3 极简风格** 与 **macOS 原生风格** 间自由往返（同步启停 AeroSpace / 边框 / 启动器、还原或应用 Dock / 壁纸 / 开机自启） |

---

## 快速安装

前置条件：macOS（Apple Silicon）已安装 Xcode Command Line Tools（`xcode-select --install`）。

```bash
git clone git@github.com:Auntie233/mac-i3-setup.git
cd mac-i3-setup
./install.sh
```

### 按需安装选项

```bash
./install.sh --all            # 安装全部组件（默认）
./install.sh --configs-only   # 仅部署配置、主题与 TaiLauncher（不重新下载软件）
./install.sh --wm             # 仅安装 AeroSpace + JankyBorders + ~/.aerospace.toml
./install.sh --terminal       # 仅安装 Ghostty + 无标题栏毛玻璃配置
./install.sh --launcher       # 仅编译安装 TaiLauncher.app + CLI 启动器封装
./install.sh --themes         # 仅部署 7 套主题（自动拉取壁纸并生成 Terminal 配色）
./install.sh --cli            # 仅安装 agy + codex CLI
./install.sh --db             # 仅安装 Beekeeper Studio + LazySQL + Tiny RDM
./install.sh --dock           # 仅优化 macOS Dock（36px 紧凑常驻 + 隐藏最近使用）
./install.sh --no-wallpapers  # 跳过从私有仓库拉取壁纸
```

> **壁纸说明**：本仓库不包含受版权限制的原版壁纸文件。`install.sh` 默认会通过 SSH 从 `OMARCHY_THEMES_REPO`（默认 `git@github.com:Auntie233/omarchy-themes.git`）自动拉取 7 张壁纸到 `~/.config/tai-themes/wallpapers/`；如果当前机器尚未配置该私有仓库权限，安装脚本会自动跳过壁纸步骤，其余配色、边框和终端主题均可正常生效。

---

## 快捷键速查（`Option` = i3 `$mod`）

保留了所有 `Cmd`、`Ctrl` 与 `Option + Space` 快捷键，不与日常编辑/输入法冲突：

| 快捷键 | 功能 |
| --- | --- |
| `Option + Enter` | 新建无标题栏毛玻璃 **Ghostty** 终端 |
| `Option + D` | 呼出 / 收起纯净启动器 **TaiLauncher**（应用 + 7 套主题） |
| `Option + Q` | 关闭当前窗口（Ghostty 关窗即彻底退出；微信/钉钉等后台常驻） |
| `Option + Shift + Q` | 弹窗确认后彻底退出当前整个 App（`Enter` 确认 / `Esc` 取消） |
| `Option + ← / ↓ / ↑ / →` | 切换窗口焦点 |
| `Option + Shift + ← / ↓ / ↑ / →` | 移动窗口位置 |
| `Option + 1 ~ 9` | 无动画秒切工作区 1~9 |
| `Option + Shift + 1 ~ 9` | 把当前窗口移到工作区 1~9 |
| `Option + Tab` | 在最近两个工作区之间回切 |
| `Option + F` | 瞬时全屏切换（无 macOS 动画） |
| `Option + Shift + Space` | 切换当前窗口浮动 / 平铺 |
| `Option + E` | 切换左右 / 上下平铺方向 |
| `Option + W` | 切换手风琴堆叠模式 |
| `Option + R` | 进入 Resize 模式（方向键调宽高，`b` 均分，`Esc/Enter` 退出） |
| `Option + -` / `Option + =` | 快速缩小 / 放大当前窗口 |
| `Option + Shift + C` | 手动重载 AeroSpace 配置 |
| `Option + Shift + ;` | 进入 Service 维护模式（`r` 重置布局、`b` 均分、`Option+Shift+方向键` 嵌套分屏） |

---

## 7 套 macOS 联动主题

```bash
tai-theme list              # 查看所有主题与当前激活项
tai-theme 01                # 01 夜渡（深色 · 朱砂边框 #B64026）
tai-theme 02                # 02 最后一枚游戏币（深色 · 亮青边框 #61F6EC）
tai-theme 03                # 03 雪满雄关（深色 · 朱红细边 #FF7969）
tai-theme 04                # 04 星期天的阁楼（浅色 · 梅紫描边 #371D40）
tai-theme 12                # 12 山海遗机（浅色 · 赭金细边 #955922）
tai-theme 14                # 14 雪霁出关（浅色 · 赭金细边 #926729）
tai-theme 15                # 15 晴海环线（浅色 · 海青边框 #006979）
tai-theme opacity 0.80      # 自定义 Ghostty 终端不透明度（0.30 ~ 1.00 或 auto）
```

也可直接按 `Option + D` 搜索中文主题名（如 `夜渡`、`阁楼`、`山海`、`雪霁`、`晴海`）回车秒切。

---

## 一键切换风格（i3 ↔ macOS 原生）

随时可以在 **i3 平铺风格** 与 **macOS 原生风格** 之间一键往返：

```bash
tai-mode toggle   # 一键切换（i3 ↔ macOS 原生）
tai-mode macos    # 切回 macOS 原生风格（关闭 AeroSpace/边框/启动器，还原默认 Dock、壁纸与开机自启）
tai-mode i3       # 切回 i3 极简风格（恢复上次使用的 Tai 主题、36px Dock、AeroSpace 与边框）
tai-mode status   # 查看当前模式与组件状态
```

也可以直接通过图形入口操作：
- **在 i3 模式下**：按 `Option + D` 搜 **`切换桌面风格`**（或 `macos` / `原生`）回车。
- **在 macOS 原生模式下**：按 Spotlight `Cmd + Space` 搜 **`切换桌面风格`** 回车，或直接点击 `/Applications/切换桌面风格.app`（可拖到 Dock 一键点击）。

---

## 自定义启动器清单

编辑 `~/.config/tai-themes/launcher.json` 增删应用条目，保存后下次按 `Option + D` 自动生效，无需重启。

## 安全说明

本仓库仅包含通用桌面配置与安装脚本，**不包含任何数据库地址、账号密码、SSH 密钥或公司内网配置**。数据库客户端连接请在新机上按需单独配置。
