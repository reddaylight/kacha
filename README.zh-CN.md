<div align="center">
  <a href="https://github.com/reddaylight/kacha/releases">
    <img src="docs/images/social-preview.png" alt="Kacha 咔嚓 — 跨平台原生截图 · 贴图 · 离线 OCR · AI 识别 · 录屏神器" width="100%" />
  </a>

  <br />
  <br />

  <h1>Kacha（咔嚓）</h1>
  <p><strong>轻量原生、完全开源的跨平台截图、贴图、离线 OCR、多模态 AI 工作台与专业录屏工具 —— 原生支持 macOS（Apple Silicon M 系列 &amp; Intel 芯片）与 Windows 10/11。</strong></p>

  <p>
    <a href="README.md">English</a> · <strong>简体中文</strong>
  </p>

  <p>
    <a href="https://github.com/reddaylight/kacha/releases"><img src="https://img.shields.io/github/v/release/reddaylight/kacha?style=flat-square&color=6366f1&label=Release" alt="Release" /></a>
    <a href="https://github.com/reddaylight/kacha/releases"><img src="https://img.shields.io/github/downloads/reddaylight/kacha/total?style=flat-square&color=10b981&label=Downloads" alt="Downloads" /></a>
    <a href="https://github.com/reddaylight/kacha/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/reddaylight/kacha/ci.yml?style=flat-square&label=CI" alt="CI" /></a>
    <img src="https://img.shields.io/badge/macOS-Apple%20Silicon%20%7C%20Intel-06b6d4?style=flat-square" alt="macOS Apple Silicon & Intel" />
    <img src="https://img.shields.io/badge/Windows-10%20%7C%2011%20(x64)-0ea5e9?style=flat-square" alt="Windows 10/11 x64" />
    <img src="https://img.shields.io/badge/license-MIT-34d399?style=flat-square" alt="MIT License" />
  </p>

  <p>
    <a href="#快速安装"><strong>快速下载</strong></a> ·
    <a href="#实机界面预览"><strong>界面预览</strong></a> ·
    <a href="#核心功能与使用场景"><strong>功能场景</strong></a> ·
    <a href="#ai-引擎配置"><strong>BYOK / 本地 Ollama</strong></a> ·
    <a href="#默认快捷键"><strong>快捷键</strong></a> ·
    <a href="#跨平台双原生架构"><strong>技术架构</strong></a>
  </p>
</div>

---

## 实机界面预览

### 1. CleanShot X 级 90-9-1 极简磨砂悬浮截图栏
告别传统截图工具花花绿绿的彩虹按钮，采用单一同心圆暗色磨砂玻璃坞（外 `16px` / 内 `10px`）：上排整合矢量标注、智能去杂物擦除与单点色彩粗细弹出舱；下排以克制银白胶囊承载打码、美化、离线 OCR、翻译、AI 套件、长截图、录屏与贴图，全场仅保留右侧唯一纯白高对比 `✓ 复制` 主按钮。

<img src="docs/images/preview-toolbar.png" alt="Kacha 90-9-1 极简磨砂悬浮截图栏" width="100%" />

### 2. 同心圆瓷白画廊 — 样机美化套壳工作室
内置 7 套高质感渐变/极简背景预设、多画幅比例、毛玻璃微光窗口描边与冷调空气阴影，一键生成可直接发博客或社交媒体的高颜值样机图。

<img src="docs/images/preview-beautify.png" alt="Kacha 样机美化套壳工作室" width="100%" />

### 3. 多模态 AI 视觉工作台 &amp; 问截图副驾驶
支持截图就地采色译文替换、论文文档转 Markdown/Word、财务表格转 Excel/CSV、复杂公式转 LaTeX，以及围绕当前截图的多轮 AI 问答（支持自带 Key 或 100% 本地离线 Ollama）。

<img src="docs/images/preview-ai.png" alt="Kacha AI 视觉工作台与副驾驶" width="100%" />

### 4. 清透器物风偏好设置 &amp; 实体键帽实时录制
单色触感侧边栏搭配实体键帽快捷键录制器（默认 `⌥ 1` ~ `⌥ 6` 单手直达，点击即可改绑），支持多服务商 AI 管理、Luhn 隐私打码规则与多端无锁配置同步。

<img src="docs/images/preview-settings.png" alt="Kacha 清透瓷白偏好设置与键帽快捷键录制" width="100%" />

---

## 核心功能与使用场景

**Kacha（咔嚓）** 针对 **macOS（Apple Silicon & Intel）** 与 **Windows 10/11（x64）** 分别采用系统原生框架打造，无会员收费墙、无后台遥测、默认本地优先，覆盖日常办公、研发调试、外文阅读、科研写作与教程录制全流程：

### 1. 日常截屏标注与智能去杂物
- **智能窗口吸附与高分矢量标注**：鼠标悬停自动吸附任意应用窗口，方向键支持 1px 精细微调；选区内直接绘制圆角矩形、椭圆、箭头、直线、画笔、荧光笔、递增序号气泡（`1`、`2`、`3`）、行内文字、马赛克与高斯模糊，完整支持撤销/重做与二次拖动。
- **本地内容感知智能擦除**：涂抹文字、日期、角标或水印，通过纯本地边界传播 + 谐波扩散修补算法自动重建平滑背景，无需上传云端。
- **多格式无损导出**：一键复制到剪贴板、自动落盘保存，或导出为 **PNG / JPEG / WebP / 无损高分 PDF**。

### 2. 多任务参考、对照与屏幕贴图
- **万物皆可置顶贴图 (Pin)**：支持将截图、剪贴板图片甚至剪贴板纯文本卡片置顶悬浮于所有桌面之上。
- **丝滑贴图操控**：滚轮无级缩放、`⌥`/`Alt` + 滚轮调节不透明度、双击折叠为角落缩略图、90° 旋转、水平镜像、灰度对照，以及**鼠标穿透模式**（参考描图/对齐设计稿神器）。
- **两张贴图视觉 Diff 对比**：右键任意贴图即可与另一张贴图开启**分屏拉杆**、**像素差异热力图**与**半透明叠影**对比，前端还原设计稿与 UI 回归验收一步到位。

### 3. 外文资料阅读、表格整理与科研公式提取
- **零配置本地离线 OCR & 条码扫描**：macOS 调用系统 **Apple Vision**、Windows 调用系统 **Windows.Media.Ocr (WinRT)**，离线秒级提取中/英/日/韩文字，并支持二维码与工业条码识别。
- **截图 AI 翻译与就地译文替换**：自动提取文字框并采样周边底色，将译文直接无缝替换渲染到原图或悬浮贴图上，支持一键切换原图与译文。
- **结构化文档 / 表格 / 公式识别**：
  - 截取论文、PPT 或网页文档，直接重构为 **Markdown** 或可编辑 **Word (`.doc`)**。
  - 截取财务/数据表格，可视化预览行列并一键复制 **Excel / Numbers (TSV)**、导出 **CSV** 或 **Markdown 表格**。
  - 截取复杂数学公式，精准识别为标准 **LaTeX** 代码。
- **问截图 AI 副驾驶**：框选报错日志、代码片段、统计图表或设计稿，直接在截图旁开展多轮问答、排错与要点总结。

### 4. 发图隐私保护与一键美化输出
- **一键隐私自动打码**：发终端日志、后台数据或聊天截图到群聊/博客前，点击「隐私打码」即可本地自动识别 API Key（`sk-`、`AIza`、`ghp_`、`AKIA`）、JWT、邮箱、手机号、IPv4、18 位身份证、通过 Luhn 校验的银行卡号及自定义正则，精准覆盖马赛克/模糊/纯色条。
- **智能美化套壳工作室**：内置 7 套高颜值渐变/极简预设，支持自适应与 `16:9` / `4:3` / `1:1` / `3:2` 社媒博客画幅、深/浅色窗口标题栏与毛玻璃微光描边、环境投影和自定义水印。

### 5. 长文归档与软件操作教程录制
- **实时滚动长截图**：穿透式选区边框不拦截滚轮事件，自然滚动网页、聊天记录或长表格即可实时拼接纵向/横向长图，自动忽略吸顶导航栏。
- **演示级区域录屏**：录制时支持实时叠加**键盘按键 HUD**、**鼠标左右键点击波纹**，以及可自由拖拽的圆形**摄像头画中画**（macOS）。
- **双向 + 中段删减裁剪工作台**：录后不仅可裁剪首尾，还支持**剪除中间失误或停顿片段**、调节 `0.5x–3x` 倍速，导出高清 **GIF / 动态 WebP / APNG / H.264 MP4**。

### 6. 开发者效率套件与多设备配置同步
- **像素放大镜与开发者吸色器**：选区前按 `Tab` 实时切换 `HEX` / `RGB` / `HSL` / **`OKLCH`** / **最近似 `Tailwind` 色号** / `SwiftUI Color`，按 `C` 键秒复制。
- **OCR 全文检索历史库**：每次截图后台自动离线建立文字索引，搜任意关键词秒找历史旧图。
- **开放式 Mac ↔ Windows 配置同步**：通过**本地/Git/OneDrive 目录**、**iCloud Drive** 或 **WebDAV** 在多台电脑间同步偏好与规则（默认自动剥离 API Key 以确保安全）。

---

## 快速安装

### 🍎 macOS（Apple Silicon M1–M4 & Intel 全芯片 · macOS 14+）

**方式一：小白一键安装（强烈推荐，自动识别本机芯片并清除未公证拦截）**
打开 Mac「终端 (Terminal)」，复制粘贴以下一行命令并回车：
```bash
curl -fsSL https://raw.githubusercontent.com/reddaylight/kacha/main/scripts/install-mac.sh | bash
```

**方式二：手动下载 `.dmg` 安装包**
前往 **[GitHub Releases](https://github.com/reddaylight/kacha/releases)** 选择对应版本：

| 安装包 | 适用芯片 | 说明 |
| :--- | :--- | :--- |
| **`Kacha-x.y.z-arm64.dmg`** | Apple Silicon (M1/M2/M3/M4) | 原生精简 `arm64` 版（DMG 仅约 2.5 MB） |
| **`Kacha-x.y.z-x64.dmg`** | Intel Mac (`x86_64`) | 原生 Intel 芯片版 |
| **`Kacha-x.y.z-universal.dmg`** | Apple Silicon + Intel 通用 | 不确定芯片可直接选此版本 |

> 开源软件无付费苹果开发者公证，如首次打开提示「无法验证开发者 / 已损坏」，在终端执行一次：
> `xattr -cr /Applications/Kacha.app`
> 启动后常驻顶部菜单栏，首次截屏（`⌥ 1`）请在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 **Kacha**。

### 🪟 Windows 10 / 11（64 位 x64）

前往 **[GitHub Releases](https://github.com/reddaylight/kacha/releases)** 下载：

| 安装包 | 推荐度 | 说明 |
| :--- | :--- | :--- |
| **`Kacha-x.y.z-win-x64-setup.exe`** | **强烈推荐** | 标准安装版，自带开始菜单快捷方式、可选开机自启与完整卸载 |
| `Kacha-x.y.z-win-x64-portable.exe` | 便携免装 | 单文件绿色版，双击即用 |
| `Kacha-x.y.z-win-x64.zip` | 压缩包 | 解压运行 `Kacha.exe` |

> 若首次运行弹出蓝色 **Windows SmartScreen** 提示（开源项目未购商业签名证书的正常提示），点击 **「更多信息 (More info)」 → 「仍要运行 (Run anyway)」** 即可正常运行。每个版本均附带 `SHA256SUMS.txt` 校验文件。

---

## AI 引擎配置

Kacha 不设会员订阅，也不经由第三方服务器中转截图。在 **偏好设置 → AI 引擎** 中填入你自己的 API Key 或使用本地模型即可启用全部 AI 功能：
- **OpenAI 兼容协议**：GPT-4o、DeepSeek、通义千问 Qwen-VL (DashScope)、硅基流动、OpenRouter、LM Studio
- **Google Gemini**：原生多模态接口
- **Anthropic Claude**：原生视觉模型接口
- **本地 Ollama**：运行 `ollama pull qwen2.5vl:7b`，完全离线零费用运行翻译、表格、公式、文档识别与 AI 副驾驶

---

## 默认快捷键

所有快捷键均可在 **偏好设置 → 通用与快捷键** 中点击键帽实时改绑（支持一键恢复默认）：

| 功能 | macOS | Windows |
| :--- | :---: | :---: |
| 截屏与标注（选区前 `C` 复制色值、`Tab` 切换色值格式） | `⌥ 1` | `Alt + 1` |
| 贴图剪贴板（支持图片与纯文本卡片） | `⌥ 2` | `Alt + 2` |
| 滚动长截图 | `⌥ 3` | `Alt + 3` |
| 区域录屏（GIF / WebP / MP4） | `⌥ 4` | `Alt + 4` |
| 快捷离线 OCR | `⌥ 5` | `Alt + 5` |
| 显示 / 隐藏全部贴图 | `⌥ 6` | `Alt + 6` |

---

## 跨平台双原生架构

```mermaid
flowchart TB
    subgraph Mac["macOS 原生端 (Swift · Apple Silicon + Intel 通用)"]
        MCore["KachaCore: Apple Vision OCR · 隐私自动打码 · 本地智能擦除 · 长图拼接 · 渲染引擎 · 开发者吸色 · BYOK AI"]
        MApp["KachaApp: AppKit/SwiftUI · ScreenCaptureKit · Carbon 热键 · 硬件录屏 · 键鼠 HUD · 摄像头画中画"]
        MApp --> MCore
    end

    subgraph Win["Windows 原生端 (.NET 8 · x64)"]
        WCore["Kacha.Core: WinRT 离线 OCR · 隐私自动打码 · 本地智能擦除 · 长图拼接 · 渲染引擎 · 开发者吸色 · BYOK AI"]
        WApp["Kacha.App: WinForms/GDI+ · DWM 窗口吸附 · Win32 热键 · 全局键鼠钩子 HUD · GIF/MP4 剪辑台"]
        WApp --> WCore
    end

    Sync["互通配置 kacha-config.json (本地/Git 目录 · iCloud · WebDAV)"]
    MCore <--> Sync
    WCore <--> Sync
```

---

## 从源码构建

### macOS（支持 Apple Silicon / Intel / Universal）
```bash
swift test
./scripts/build-app.sh release universal   # 可选 arm64 / x86_64 / universal
./scripts/package-release.sh 0.4.0 all
```

### Windows (x64)
```powershell
dotnet test windows/Kacha.Core.Tests/Kacha.Core.Tests.csproj -c Release
dotnet publish windows/Kacha.App/Kacha.App.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o windows/publish-win-x64
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。欢迎 Star、提 Issue 与 PR！
