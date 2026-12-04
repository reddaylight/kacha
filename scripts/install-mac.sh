#!/usr/bin/env bash
set -euo pipefail

# Kacha macOS One-Line Beginner Installer
# 自动识别 Apple Silicon (M 系列) 与 Intel (x64) 芯片，下载匹配的最新正式版并安装到 /Applications，
# 自动清除 Quarantine 属性，彻底避免浏览器下载触发的「无法验证开发者 / 已损坏」拦截弹窗。

REPO="reddaylight/kacha"
APP_NAME="Kacha.app"
INSTALL_DIR="/Applications"
TARGET_APP="${INSTALL_DIR}/${APP_NAME}"

echo ""
echo "=================================================="
echo "  Kacha（咔嚓）macOS 一键安装工具（全芯片自动识别）"
echo "=================================================="
echo ""

ARCH="$(uname -m)"
if [[ "${ARCH}" == "arm64" ]]; then
  ARCH_LABEL="Apple Silicon (M1/M2/M3/M4)"
  ASSET_REGEX='Kacha-[0-9.]+-arm64-mac\.zip'
else
  ARCH_LABEL="Intel (x86_64)"
  ASSET_REGEX='Kacha-[0-9.]+-x64-mac\.zip'
fi

echo "▶ 检测到本机架构: ${ARCH_LABEL}"
echo "▶ 正在查询 GitHub 最新正式版本..."

RELEASE_JSON="$(curl -fsSL "https://api.github.com/repos/${REPO}/releases/latest")"
TAG_NAME="$(printf '%s' "${RELEASE_JSON}" | grep -oE '"tag_name"[[:space:]]*:[[:space:]]*"[^"]+"' | head -n 1 | sed -E 's/.*"([^"]+)"/\1/')"
DOWNLOAD_URL="$(printf '%s' "${RELEASE_JSON}" | grep -oE "https://github.com/${REPO}/releases/download/[^\"]+${ASSET_REGEX}" | head -n 1)"

if [[ -z "${DOWNLOAD_URL}" ]]; then
  DOWNLOAD_URL="$(printf '%s' "${RELEASE_JSON}" | grep -oE "https://github.com/${REPO}/releases/download/[^\"]+Kacha-[0-9.]+-universal-mac\.zip" | head -n 1)"
fi

if [[ -z "${DOWNLOAD_URL}" ]]; then
  echo "✗ 未找到匹配当前芯片 (${ARCH}) 的安装包，请前往 https://github.com/${REPO}/releases 手动下载。"
  exit 1
fi

echo "▶ 发现最新版本: ${TAG_NAME}"
echo "▶ 开始下载: ${DOWNLOAD_URL}"

TMP_DIR="$(mktemp -d /tmp/kacha-install.XXXXXX)"
trap 'rm -rf "${TMP_DIR}"' EXIT

ZIP_PATH="${TMP_DIR}/kacha.zip"
curl -fL --progress-bar "${DOWNLOAD_URL}" -o "${ZIP_PATH}"

echo "▶ 正在解压应用包..."
EXTRACT_DIR="${TMP_DIR}/extracted"
mkdir -p "${EXTRACT_DIR}"
ditto -xk "${ZIP_PATH}" "${EXTRACT_DIR}"

FOUND_APP="$(find "${EXTRACT_DIR}" -maxdepth 2 -name "${APP_NAME}" -type d | head -n 1)"
if [[ -z "${FOUND_APP}" ]]; then
  echo "✗ 解压失败：未在压缩包中找到 ${APP_NAME}"
  exit 1
fi

pkill -x "Kacha" >/dev/null 2>&1 || true
sleep 0.5

echo "▶ 正在安装到 ${TARGET_APP} ..."
if [[ -w "${INSTALL_DIR}" ]]; then
  rm -rf "${TARGET_APP}"
  mv "${FOUND_APP}" "${TARGET_APP}"
  xattr -cr "${TARGET_APP}" 2>/dev/null || true
else
  echo "  (需要管理员密码以写入 /Applications)"
  sudo rm -rf "${TARGET_APP}"
  sudo mv "${FOUND_APP}" "${TARGET_APP}"
  sudo xattr -cr "${TARGET_APP}" 2>/dev/null || true
fi

echo ""
echo "✓ Kacha ${TAG_NAME} (${ARCH_LABEL}) 安装完成！"
echo "  提示：启动后常驻顶部菜单栏，默认快捷键 ⌥ 1 截屏（可在偏好设置自定义）；首次使用请在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 Kacha。"
echo ""
open "${TARGET_APP}"
