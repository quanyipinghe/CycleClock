#!/usr/bin/env bash
# 循时（CycleClock）Android 真机一键运行脚本
#
# 功能：
#   1. 自动检测通过 adb 连接的 Android 真机（优先排除模拟器）
#   2. 使用项目 FVM 绑定的 Flutter SDK 直接在真机上安装并运行
#   3. 支持 debug（默认，支持热重载）、profile、release 模式
#
# 用法示例：
#   ./scripts/run_android.sh                 # 默认 debug 模式在真机运行（支持 r 热重载）
#   ./scripts/run_android.sh --release       # 以 release 模式在真机运行（接近正式包体验）
#   ./scripts/run_android.sh --device <id>   # 多台设备时手动指定设备 ID

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODE="debug"
DEVICE_ID=""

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

if command -v fvm >/dev/null 2>&1; then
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

# 未手动指定设备时，自动查找第一台在线的 Android 真机
if [[ -z "${DEVICE_ID}" ]]; then
  echo ">>> 正在检测已连接的 Android 真机..."
  mapfile_fallback=()
  while IFS= read -r line; do
    [[ -n "${line}" ]] && mapfile_fallback+=("${line}")
  done < <(adb devices | awk 'NR>1 && $2=="device" && $1 !~ /^emulator-/ {print $1}')

  if [[ ${#mapfile_fallback[@]} -eq 0 ]]; then
    echo "未检测到在线的 Android 真机。当前 adb devices 列表：" >&2
    adb devices >&2
    echo "" >&2
    echo "请检查：" >&2
    echo "  1. 手机已通过数据线连接电脑（或已配对无线调试）" >&2
    echo "  2. 手机已开启「开发者选项 -> USB 调试」并点击「允许调试」" >&2
    exit 1
  fi

  DEVICE_ID="${mapfile_fallback[0]}"
  if [[ ${#mapfile_fallback[@]} -gt 1 ]]; then
    echo "检测到多台 Android 真机，默认选用第一台: ${DEVICE_ID}"
    echo "如需切换，请使用: ./scripts/run_android.sh --device <设备ID>"
  fi
fi

MODEL="$(adb -s "${DEVICE_ID}" shell getprop ro.product.model 2>/dev/null | tr -d '\r' || true)"
echo "✓ 目标真机: ${DEVICE_ID}${MODEL:+ (${MODEL})}"
echo ">>> 启动模式: --${MODE}"

cd "${ROOT_DIR}"
exec "${FLUTTER_CMD[@]}" run "--${MODE}" -d "${DEVICE_ID}"
