#!/usr/bin/env bash
# 循时（CycleClock）跨平台打包脚本
#
# 功能：
#   1. 优先使用项目 FVM 绑定的 Flutter SDK 构建 Android APK（release / debug）
#   2. 构建无签名 iOS IPA（flutter build ios --release --no-codesign -> Payload/Runner.app -> .ipa）
#   3. 将产物归集至 dist/ 目录，并在打包完成后自动打开该文件夹
#
# 用法示例：
#   ./scripts/build_release.sh                         # 交互模式：键盘 ↑/↓ 选择 APK / IPA 及架构
#   ./scripts/build_release.sh --target apk            # 命令行模式：直接打 arm64 Android Release APK
#   ./scripts/build_release.sh --target apk --abi all  # 命令行模式：打包含全架构的通用 APK
#   ./scripts/build_release.sh --target ipa            # 命令行模式：仅打无签名 iOS IPA
#   ./scripts/build_release.sh --no-open               # 打包完成后不自动打开文件夹

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
DIST_DIR="${ROOT_DIR}/dist"

# 加载公共终端上下键选择器
# shellcheck source=_tui_select.sh
source "${SCRIPT_DIR}/_tui_select.sh"

TARGET="all"
ABI="arm64"
DEBUG_MODE=false
NO_OPEN=false
HAS_CLI_ARGS=false
if [[ $# -gt 0 ]]; then
  HAS_CLI_ARGS=true
fi

usage() {
  cat <<'EOF'
用法: ./scripts/build_release.sh [选项]

选项:
  --target <all|apk|ipa>  打包目标（默认: all）
  --abi <arm64|all>       Android 目标架构（默认: arm64，体积最小）
  --debug                 仅对 Android APK 生效，构建 debug 包而非 release 包
  --no-open               打包完成后不自动打开输出目录
  -h, --help              显示此帮助信息
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      if [[ $# -lt 2 ]]; then
        echo "错误: --target 缺少参数值（all | apk | ipa）" >&2
        exit 1
      fi
      TARGET="$2"
      shift 2
      ;;
    --abi)
      if [[ $# -lt 2 ]]; then
        echo "错误: --abi 缺少参数值（arm64 | all）" >&2
        exit 1
      fi
      ABI="$2"
      shift 2
      ;;
    --debug)
      DEBUG_MODE=true
      shift
      ;;
    --no-open)
      NO_OPEN=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "错误: 未知参数 '$1'" >&2
      usage
      exit 1
      ;;
  esac
done

if [[ "${TARGET}" != "all" && "${TARGET}" != "apk" && "${TARGET}" != "ipa" ]]; then
  echo "错误: --target 仅支持 all / apk / ipa，当前为 '${TARGET}'" >&2
  exit 1
fi

if [[ "${ABI}" != "arm64" && "${ABI}" != "all" ]]; then
  echo "错误: --abi 仅支持 arm64 / all，当前为 '${ABI}'" >&2
  exit 1
fi

# 无命令行参数且在交互终端下运行时，自动进入上下键选择菜单
if [[ "${HAS_CLI_ARGS}" == false && -t 0 && -t 1 ]]; then
  echo ""
  echo "=== 循时（CycleClock）跨平台打包向导 ==="
  tui_select "请选择要打包的平台" \
    "Android APK" \
    "iOS 无签名 IPA" \
    "同时打包 Android APK + iOS IPA"

  case "${TUI_SELECTED_INDEX}" in
    0) TARGET="apk" ;;
    1) TARGET="ipa" ;;
    2) TARGET="all" ;;
  esac

  if [[ "${TARGET}" == "apk" || "${TARGET}" == "all" ]]; then
    tui_select "请选择 Android APK 构建配置" \
      "Release · arm64（推荐，仅 ~18MB）" \
      "Release · 全架构通用（arm64 + armv7 + x86_64）" \
      "Debug · arm64（调试包）" \
      "Debug · 全架构通用（调试包）"

    case "${TUI_SELECTED_INDEX}" in
      0) DEBUG_MODE=false; ABI="arm64" ;;
      1) DEBUG_MODE=false; ABI="all" ;;
      2) DEBUG_MODE=true;  ABI="arm64" ;;
      3) DEBUG_MODE=true;  ABI="all" ;;
    esac
  fi
fi

# 优先使用 FVM 管理的 Flutter SDK
if command -v fvm >/dev/null 2>&1; then
  FLUTTER_CMD=(fvm flutter)
elif command -v flutter >/dev/null 2>&1; then
  FLUTTER_CMD=(flutter)
else
  echo "错误: 未检测到 fvm 或 flutter 命令，请先检查本地环境。" >&2
  exit 1
fi

timestamp_tag() {
  date +"%Y%m%d_%H%M%S"
}

BUILT_FILES=()

build_apk() {
  local mode_flag="--release"
  local apk_name="app-release.apk"
  local mode_label="release"
  local abi_label="arm64"
  local extra_flags=()

  if [[ "${DEBUG_MODE}" == true ]]; then
    mode_flag="--debug"
    apk_name="app-debug.apk"
    mode_label="debug"
  fi

  if [[ "${ABI}" == "arm64" ]]; then
    extra_flags=(--target-platform android-arm64)
  else
    abi_label="universal"
  fi

  echo ""
  echo ">>> 执行命令: ${FLUTTER_CMD[*]} build apk ${mode_flag}${extra_flags[*]:+ ${extra_flags[*]}}"
  (cd "${ROOT_DIR}" && "${FLUTTER_CMD[@]}" build apk "${mode_flag}" ${extra_flags[@]+"${extra_flags[@]}"})

  local src_apk="${ROOT_DIR}/build/app/outputs/flutter-apk/${apk_name}"
  if [[ ! -f "${src_apk}" ]]; then
    echo "错误: 未找到生成的 APK 文件: ${src_apk}" >&2
    exit 1
  fi

  mkdir -p "${DIST_DIR}"
  local dest_apk="${DIST_DIR}/CycleClock_${mode_label}_${abi_label}_$(timestamp_tag).apk"
  cp "${src_apk}" "${dest_apk}"
  BUILT_FILES+=("${dest_apk}")
  echo "✓ Android APK 已输出: ${dest_apk}"
}

build_unsigned_ipa() {
  if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "错误: 构建 iOS IPA 必须在 macOS 环境下运行。" >&2
    exit 1
  fi

  echo ""
  echo ">>> 执行命令: ${FLUTTER_CMD[*]} build ios --release --no-codesign"
  (cd "${ROOT_DIR}" && "${FLUTTER_CMD[@]}" build ios --release --no-codesign)

  local runner_app="${ROOT_DIR}/build/ios/iphoneos/Runner.app"
  if [[ ! -d "${runner_app}" ]]; then
    echo "错误: 未找到编译产物 Runner.app: ${runner_app}" >&2
    exit 1
  fi

  mkdir -p "${DIST_DIR}"
  local dest_ipa="${DIST_DIR}/CycleClock_unsigned_$(timestamp_tag).ipa"
  local staging_dir
  staging_dir="$(mktemp -d)"

  # 组装标准 Payload/Runner.app 结构并打包为无签名 .ipa
  mkdir -p "${staging_dir}/Payload"
  cp -R "${runner_app}" "${staging_dir}/Payload/Runner.app"
  (cd "${staging_dir}" && zip -qry "${dest_ipa}" Payload)
  rm -rf "${staging_dir}"

  BUILT_FILES+=("${dest_ipa}")
  echo "✓ 无签名 iOS IPA 已输出: ${dest_ipa}"
}

open_dist_folder() {
  case "$(uname -s)" in
    Darwin)
      open "${DIST_DIR}" || true
      ;;
    Linux)
      xdg-open "${DIST_DIR}" >/dev/null 2>&1 || true
      ;;
    MINGW*|MSYS*|CYGWIN*)
      explorer.exe "$(cygpath -w "${DIST_DIR}")" || true
      ;;
  esac
}

if [[ "${TARGET}" == "apk" || "${TARGET}" == "all" ]]; then
  build_apk
fi

if [[ "${TARGET}" == "ipa" || "${TARGET}" == "all" ]]; then
  build_unsigned_ipa
fi

echo ""
echo "=== 打包完成 ==="
for f in "${BUILT_FILES[@]}"; do
  size_h="$(du -h "${f}" | awk '{print $1}')"
  echo "  - $(basename "${f}") (${size_h})"
done
echo "输出目录: ${DIST_DIR}"

if [[ "${NO_OPEN}" == false ]]; then
  open_dist_folder
fi
