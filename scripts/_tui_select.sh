#!/usr/bin/env bash
# 循时（CycleClock）终端交互式上下键单选菜单工具库（纯原生 Bash，兼容 macOS Bash 3.2+）
#
# 用法：
#   source "${SCRIPT_DIR}/_tui_select.sh"
#   tui_select "请选择打包目标" "Android APK" "iOS IPA" "全部"
#   echo "选中索引: ${TUI_SELECTED_INDEX}, 选中文本: ${TUI_SELECTED_LABEL}"

TUI_SELECTED_INDEX=0
TUI_SELECTED_LABEL=""

_tui_restore_cursor() {
  printf '\033[?25h' 2>/dev/null || true
}

tui_select() {
  local prompt="$1"
  shift
  local options=("$@")
  local count="${#options[@]}"

  if [[ "${count}" -eq 0 ]]; then
    echo "错误: tui_select 至少需要提供一个选项" >&2
    return 1
  fi

  # 非交互终端（如管道/CI）自动回退第一项
  if [[ ! -t 0 || ! -t 1 ]]; then
    TUI_SELECTED_INDEX=0
    TUI_SELECTED_LABEL="${options[0]}"
    return 0
  fi

  local selected=0
  local rendered=false
  local i key seq

  # 确保 Ctrl+C 或异常退出时恢复终端光标
  trap '_tui_restore_cursor; echo ""; exit 130' INT TERM
  printf '\033[?25l'

  while true; do
    if [[ "${rendered}" == true ]]; then
      # 回到标题行重新绘制（标题 1 行 + count 个选项行）
      printf '\033[%dA' "$((count + 1))"
    fi

    printf '\033[2K\033[1;36m?\033[0m \033[1m%s\033[0m \033[2m(↑/↓ 选择，Enter 确认，q 退出)\033[0m\n' "${prompt}"
    for ((i = 0; i < count; i++)); do
      if [[ "${i}" -eq "${selected}" ]]; then
        printf '\033[2K  \033[1;36m❯ %s\033[0m\n' "${options[$i]}"
      else
        printf '\033[2K    %s\n' "${options[$i]}"
      fi
    done
    rendered=true

    IFS= read -rsn1 key || break

    case "${key}" in
      ""|$'\r'|$'\n')
        # Enter 键确认
        break
        ;;
      $'\x1b')
        # 方向键转义序列：ESC [ A / ESC O A（上），ESC [ B / ESC O B（下）
        IFS= read -rsn2 seq || true
        case "${seq}" in
          "[A"|"OA")
            selected=$(((selected - 1 + count) % count))
            ;;
          "[B"|"OB")
            selected=$(((selected + 1) % count))
            ;;
        esac
        ;;
      k|K)
        selected=$(((selected - 1 + count) % count))
        ;;
      j|J)
        selected=$(((selected + 1) % count))
        ;;
      q|Q)
        _tui_restore_cursor
        trap - INT TERM
        echo "已取消操作。"
        exit 0
        ;;
    esac
  done

  # 收起完整菜单，仅保留一行最终确认结果
  printf '\033[%dA' "$((count + 1))"
  for ((i = 0; i < count + 1; i++)); do
    printf '\033[2K\n'
  done
  printf '\033[%dA' "$((count + 1))"
  printf '\033[1;32m✓\033[0m %s: \033[1;36m%s\033[0m\n' "${prompt}" "${options[$selected]}"

  _tui_restore_cursor
  trap - INT TERM

  TUI_SELECTED_INDEX="${selected}"
  TUI_SELECTED_LABEL="${options[$selected]}"
}
