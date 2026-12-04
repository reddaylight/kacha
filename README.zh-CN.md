<div align="center">
  <a href="https://github.com/reddaylight/kacha/releases">
    <img src="docs/images/social-preview.png" alt="Kacha 咔嚓 — 开源原生 macOS 截图 · 贴图 · OCR · AI Pro · 录屏神器" width="100%" />
  </a>

  <br />
  <br />

  <h1>Kacha（咔嚓）</h1>
  <p><strong>仅 4.2 MB 的原生 macOS 开源截图、贴图、离线 OCR、零会员墙 AI Pro 套件与专业录屏工具 —— 站在 PixPin、Snipaste、CleanShot X 与 Shottr 的肩膀上优化创造。</strong></p>

  <p>
    <a href="README.md">English</a> · <strong>简体中文</strong>
  </p>

  <p>
    <a href="https://github.com/reddaylight/kacha/releases"><img src="https://img.shields.io/github/v/release/reddaylight/kacha?style=flat-square&color=6366f1&label=Release" alt="Release" /></a>
    <a href="https://github.com/reddaylight/kacha/releases"><img src="https://img.shields.io/github/downloads/reddaylight/kacha/total?style=flat-square&color=10b981&label=Downloads" alt="Downloads" /></a>
    <a href="https://github.com/reddaylight/kacha/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/reddaylight/kacha/ci.yml?style=flat-square&label=CI" alt="CI" /></a>
    <img src="https://img.shields.io/badge/platform-macOS%2014%2B%20(Native%20Swift)-06b6d4?style=flat-square" alt="macOS 14+ Native Swift" />
    <img src="https://img.shields.io/badge/3rd--party%20deps-0-8b5cf6?style=flat-square" alt="零第三方依赖" />
    <img src="https://img.shields.io/badge/license-MIT-34d399?style=flat-square" alt="MIT License" />
  </p>

  <p>
    <a href="#快速安装"><strong>一键安装</strong></a> ·
    <a href="#功能全景对比"><strong>vs PixPin Pro</strong></a> ·
    <a href="#创新亮点"><strong>超越 PixPin 的创新</strong></a> ·
    <a href="#默认快捷键"><strong>快捷键</strong></a> ·
    <a href="#从源码构建"><strong>源码构建</strong></a>
  </p>
</div>

---

## 功能全景对比

**PixPin** 非常好用，但最提效的高级功能（AI 翻译与就地替换、文档/表格/公式识别、智能擦除、键鼠轨迹/摄像头画中画录屏、中段裁剪、PDF 导出、配置同步）都属于闭源 Pro 收费会员，且部分录屏增强在 macOS 上并不提供。

**Kacha（咔嚓）** 以 100% 原生 Swift 从零重写，**零第三方重型依赖、无会员墙、无云端绑定**，完整涵盖 PixPin 免费版 + Pro 收费版核心功能，并加入多项开发者与创作者高频刚需创新：

| 功能模块 | PixPin 免费版 | PixPin Pro 收费版 | **Kacha 开源版** |
| :--- | :---: | :---: | :--- |
| 智能窗口吸附 + 全套矢量标注（矩形/椭圆/箭头/序号/文字/马赛克/模糊） | ✅ | ✅ | ✅ 原生 Retina 渲染 + 撤销/重做 + 拖拽移动 + 1px 微调 |
| 浮动贴图 Pin（置顶/缩放/透明度/旋转翻转/鼠标穿透/剪贴板文字转贴图） | ✅ | ✅ | ✅ 完整支持 + **贴图内直接就地替换译文** |
| 滚动长截图（纵向/横向自动拼接） | ✅ | ✅ | ✅ 实时动态拼接预览 + 自动忽略吸顶导航栏 |
| 离线 OCR &amp; 二维码/工业条码识别 | 基础 | 条码 Pro | ✅ Apple Vision 全本地离线高精度 OCR + 条码识别 |
| **截图 AI 翻译（原图对照 + 就地替换译文）** | ❌ | 💰 收费 | ✅ **免费开源（BYOK / 本地 Ollama）**，自动采样底色无缝替换 |
| **文档转 Markdown / Word (`.doc`)** | ❌ | 💰 收费 | ✅ **免费开源** |
| **表格识别（CSV / Excel TSV / Markdown）** | ❌ | 💰 收费 | ✅ **免费开源**，可视化表格预览 + 一键直粘 Excel |
| **LaTeX 数学公式识别** | ❌ | 💰 收费 | ✅ **免费开源** |
| **智能擦除（去文字/水印自动修补背景）** | ❌ | 💰 收费 | ✅ **全本地内容感知谐波修补引擎**，无需上传云端 |
| **高分 PDF 导出 &amp; 多端配置云同步** | ❌ | 💰 收费 | ✅ 原生无损 PDF + 本地/Git 目录、iCloud Drive、WebDAV 开放同步 |
| **录屏增强（按键 HUD、鼠标点击波纹、摄像头画中画）** | ❌ | 💰 Win 专属收费 | ✅ **macOS 原生硬件加速支持！** |
| **录屏双向裁剪 + 中段剪切 + 倍速 + GIF/WebP/APNG/MP4** | 基础 | 💰 收费 | ✅ 完整中段删减裁剪 + 双通道调色板高清 GIF &amp; 原生 WebP/APNG |
| **🚀 创新：一键隐私自动打码** | ❌ | ❌ | ✅ 自动检测并遮挡 API Key / JWT / 邮箱 / 手机号 / IP / 身份证 / 银行卡(Luhn 校验) |
| **🚀 创新：问截图 AI 副驾驶 (Copilot)** | ❌ | ❌ | ✅ 截取报错/代码/图表直接多轮对话提问与总结 |
| **🚀 创新：CleanShot 风格美化套壳** | ❌ | ❌ | ✅ 7 套渐变/极简背景、画幅比例、macOS 标题栏、圆角阴影与水印 |
| **🚀 创新：开发者吸色器 (OKLCH / Tailwind)** | 仅 HEX | 仅 HEX | ✅ 放大镜实时换算 HEX / RGB / HSL / **OKLCH** / **Tailwind 色号** / SwiftUI |
| **🚀 创新：两张贴图视觉 Diff 对比** | ❌ | ❌ | ✅ 分屏拉杆、像素差异热力图、半透明叠影三模式对比 |
| **🚀 创新：历史库自动 OCR 全文检索** | ❌ | ❌ | ✅ 后台离线建立 OCR 索引，搜字秒找历史截图 |

---

## 快速安装

### 方式一：macOS 小白一键安装（强烈推荐，彻底避免「已损坏 / 无法验证开发者」拦截）

打开 Mac「终端 (Terminal)」，复制粘贴以下一行命令并回车，装完自动启动：

```bash
curl -fsSL https://raw.githubusercontent.com/reddaylight/kacha/main/scripts/install-mac.sh | bash
```

### 方式二：手动下载 `.dmg` 安装

1. 前往 **[GitHub Releases](https://github.com/reddaylight/kacha/releases)** 下载 `Kacha-*-arm64.dmg`，将 `Kacha.app` 拖入「应用程序」。
2. 开源项目无付费苹果开发者公证，如首次打开弹出「无法验证开发者 / 已损坏」，在终端执行一次：
   ```bash
   xattr -cr /Applications/Kacha.app
   ```
3. 启动后图标常驻顶部菜单栏，首次截屏（默认 `⌘⇧A`）请在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 **Kacha**。

> 可选安装 `brew install ffmpeg` 以启用双通道调色板超清 GIF 编码（不安装也可通过系统原生 `AVFoundation` + `ImageIO` 正常导出 GIF / WebP / APNG / MP4）。

---

## 创新亮点

### 1. 零会员墙 AI 引擎（支持自带 Key 与本地离线 Ollama）
打开顶部菜单栏 **Kacha → 偏好设置 (`⌘,`) → AI 引擎 (Pro)**：
- 支持 **OpenAI 兼容协议**（GPT-4o / DeepSeek / 通义千问 Qwen-VL / 硅基流动 / OpenRouter / LM Studio）
- 支持 **Google Gemini** 原生接口
- 支持 **Anthropic Claude** 原生接口
- 支持 **本地 Ollama** 视觉模型（如 `ollama pull qwen2.5vl:7b`，断网也能用全部 AI Pro 功能！）

### 2. 发图前一键隐私打码
发终端日志、后台数据或代码截图前，点击浮动工具栏「隐私打码」，本地瞬间识别并遮盖敏感密钥、Token、手机号、邮箱与银行卡号。

---

## 默认快捷键

| 功能 | 默认快捷键 |
| :--- | :---: |
| 截屏与标注（选区前按 `C` 复制色值、`Tab` 切换颜色格式） | `⌘ ⇧ A` |
| 贴图剪贴板（支持图片与纯文本卡片） | `⌘ ⇧ P` |
| 滚动长截图 | `⌘ ⇧ L` |
| 区域录屏 / GIF / WebP / MP4 | `⌘ ⇧ R` |
| 快捷离线 OCR / 条码识别 | `⌘ ⇧ O` |
| 显示 / 隐藏全部贴图 | `⌥ ⇧ H` |

---

## 从源码构建

环境要求：**macOS 14.0+**、**Swift 5.10+ / Xcode**。

```bash
git clone https://github.com/reddaylight/kacha.git
cd kacha

# 运行单元测试
swift test

# 编译并启动 Release 版 Kacha.app (~4.2 MB)
./scripts/run-app.sh

# 打包 Release DMG + ZIP + SHA256SUMS.txt
./scripts/package-release.sh 0.1.0
```

## 开源协议

基于 [MIT License](LICENSE) 开源。欢迎 Star、提 Issue 与 PR！
