#!/usr/bin/env bash
# 循时（CycleClock）Android 真机一键运行脚本
#
# 功能：
#   1. 自动检测通过 adb 连接的 Android 真机（多台设备时支持 ↑/↓ 选择）
#   2. 使用项目 FVM 绑定的 Flutter SDK 直接在真机上安装并运行
#   3. 支持 debug（默认，支持热重载）、profile、release 模式
#   4. 直接交由 Flutter CLI 接管终端：r 热重载、R 热重启、h 帮助、q / Ctrl+C 退出调试
#
# 用法示例：
#   ./scripts/run_android.sh                 # 交互模式：键盘 ↑/↓ 选择运行模式（多台设备时支持选设备）
#   ./scripts/run_android.sh --release       # 命令行模式：以 release 模式在真机运行
#   ./scripts/run_android.sh --device <id>   # 命令行模式：多台设备时手动指定设备 ID

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# 加载公共终端上下键选择器
# shellcheck source=_tui_select.sh
source "${SCRIPT_DIR}/_tui_select.sh"

MODE="debug"
DEVICE_ID=""
HAS_CLI_ARGS=false
if [[ $# -gt 0 ]]; then
  HAS_CLI_ARGS=true
fi

usage() {
  cat <<'EOF'
用法: ./scripts/run_android.sh [选项]

选项:
  --debug            以 debug 模式运行（默认，支持热重载）
  --profile          以 profile 模式运行
  --release          以 release 模式运行（适合测试杀进程/真机性能）
  --device <id>      手动指定目标设备 ID（来自 adb devices）
  -h, --help         显示此帮助信息
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --debug)
      MODE="debug"
      shift
      ;;
    --profile)
      MODE="profile"
      shift
      ;;
    --release)
      MODE="release"
      shift
      ;;
    --device)
      if [[ $# -lt 2 ]]; then
        echo "错误: --device 缺少设备 ID" >&2
        exit 1
      fi
      DEVICE_ID="$2"
      shift 2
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

# 优先直接使用 FVM 绑定的真实 Flutter 可执行文件，避免 fvm 二次包装干扰 TTY 快捷键与信号
if [[ -x "${ROOT_DIR}/.fvm/flutter_sdk/bin/flutter" ]]; then
  FLUTTER_CMD=("${ROOT_DIR}/.fvm/flutter_sdk/bin/flutter")
elif command -v fvm >/dev/null 2>&1; then
  FLUTTER_CMD=(fvm flutter)
elif command -v flutter >/dev/null 2>&1; then
  FLUTTER_CMD=(flutter)
else
  echo "错误: 未检测到 fvm 或 flutter 命令。" >&2
  exit 1
fi

if ! command -v adb >/dev/null 2>&1; then
  echo "错误: 未检测到 adb 命令，请确认 Android SDK platform-tools 已加入 PATH。" >&2
  exit 1
fi

# 未手动指定设备时，自动查找在线 Android 真机（多台设备时交互选择）
if [[ -z "${DEVICE_ID}" ]]; then
  echo ">>> 正在检测已连接的 Android 真机..."
  devices=()
  while IFS= read -r line; do
    [[ -n "${line}" ]] && devices+=("${line}")
  done < <(adb devices | awk 'NR>1 && $2=="device" && $1 !~ /^emulator-/ {print $1}')

  if [[ ${#devices[@]} -eq 0 ]]; then
    echo "未检测到在线的 Android 真机。当前 adb devices 列表：" >&2
    adb devices >&2
    echo "" >&2
    echo "请检查：" >&2
    echo "  1. 手机已通过数据线连接电脑（或已配对无线调试）" >&2
    echo "  2. 手机已开启「开发者选项 -> USB 调试」并点击「允许调试」" >&2
    exit 1
  fi

  if [[ ${#devices[@]} -eq 1 ]]; then
    DEVICE_ID="${devices[0]}"
  elif [[ -t 0 && -t 1 ]]; then
    device_labels=()
    for dev in "${devices[@]}"; do
      dev_model="$(adb -s "${dev}" shell getprop ro.product.model 2>/dev/null | tr -d '\r' || true)"
      device_labels+=("${dev}${dev_model:+ (${dev_model})}")
    done
    tui_select "检测到多台 Android 真机，请选择目标设备" "${device_labels[@]}"
    DEVICE_ID="${devices[$TUI_SELECTED_INDEX]}"
  else
    DEVICE_ID="${devices[0]}"
    echo "检测到多台 Android 真机，默认选用第一台: ${DEVICE_ID}"
  fi
fi

# 无命令行参数且在交互终端下运行时，通过上下键选择运行模式
if [[ "${HAS_CLI_ARGS}" == false && -t 0 && -t 1 ]]; then
  tui_select "请选择 Android 真机运行模式" \
    "Debug 模式（推荐，支持 r 热重载）" \
    "Release 模式（正式包性能，适合测后台响铃/杀进程）" \
    "Profile 模式（性能分析）"

  case "${TUI_SELECTED_INDEX}" in
    0) MODE="debug" ;;
    1) MODE="release" ;;
    2) MODE="profile" ;;
  esac
fi

MODEL="$(adb -s "${DEVICE_ID}" shell getprop ro.product.model 2>/dev/null | tr -d '\r' || true)"
echo "✓ 目标真机: ${DEVICE_ID}${MODEL:+ (${MODEL})}"
echo ">>> 启动模式: --${MODE}"
if [[ "${MODE}" == "debug" ]]; then
  echo ">>> 运行后: r 热重载 / R 热重启 / h 帮助 / q 退出（Ctrl+C 也可退出）"
else
  echo ">>> 运行后: q 退出 / Ctrl+C 退出（${MODE} 模式不支持热重载）"
fi

# 确保交接给 Flutter CLI 前恢复终端光标，直接由原生终端运行，避免 PTY 代理干扰连接与按键
_tui_restore_cursor
cd "${ROOT_DIR}"
exec "${FLUTTER_CMD[@]}" run "--${MODE}" -d "${DEVICE_ID}"
