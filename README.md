# 循时（CycleClock）

一款 **100% 纯离线**、跨平台（iOS & Android）的高自由度自定义周期闹钟工具。  
在完整覆盖系统原生闹钟体验的基础上，突破原生闹钟仅支持「按周重复」的局限，支持 **小时 / 天 / 周 / 月 / 季 / 年** 任意步长的自定义周期触发，适用于倒班（如做二休二）、定时服药、周期性保养与长期账单提醒等场景。

---

## 核心特性

- **100% 离线与零第三方依赖**：无账号体系、无网络请求、无云端依赖；仅依赖 Flutter SDK 与内置 `flutter_localizations`，不引入外部第三方 Pub 包。
- **常规闹钟全覆盖**：支持仅响一次、每天、工作日、周末、自定义星期；支持 12/24 小时制、独立音量、铃声渐强（15s/30s/60s）、铃声+震动/仅震动/仅铃声、标签与详细备注。
- **自定义间隔/周期引擎**：
  - 支持时间单位：**小时、天、周、月、季（每 3 个月）、年**。
  - **严格固定节拍**：始终按 `起始锚点 + N × 间隔` 推算，稍后提醒（Snooze）不影响主周期节拍。
  - **生效时段（免打扰窗口）**：支持普通时段（如 `09:00-21:00`）与跨午夜时段（如 `22:00-06:00`），窗口外自动静默跳过。
  - **月末/闰年边界策略**：针对 29/30/31 日或闰年 2 月 29 日，支持「当月最后一天触发」或「顺延至下月 1 日」。
  - **结束条件与预览**：支持永不结束、重复 N 次后结束、截止日期结束；编辑页实时预览未来 5 次具体响铃日期、星期与时间。
- **实用增强**：
  - **跳过下一次**：单次跳过即将到来的响铃，不关闭整个周期闹钟。
  - **稍后提醒（Snooze）**：对标 iOS 闹钟体验，支持自定义间隔（1–60 分钟）与最大次数（1–5 次或无限次）。
  - **休假模式**：一键暂停全部闹钟或仅暂停间隔闹钟，并支持设置自动恢复日期。
  - **本地备份与恢复**：支持导出与导入本地 JSON 备份文件，方便离线换机迁移。
- **双端原生闹钟引擎**：
  - **Android (Kotlin)**：`AlarmManager.setAlarmClock()` Doze 准时唤醒、短时前台服务独立 `USAGE_ALARM` 音频流与渐强播放、全屏锁屏 Intent、`BOOT_COMPLETED` / `TIME_SET` / `TIMEZONE_CHANGED` 免启动 Flutter 引擎直读共享 JSON 重建调度、内置 4 项系统权限自检中心。
  - **iOS (Swift)**：`UNUserNotificationCenter` 60 条动态滚动通知队列、`AVAudioPlayer` 前台循环渐强播放与震动、`AVFoundation` 自动将本地导入的 MP3/M4A/WAV 裁剪转码为 ≤29s `.caf` 存入 `Library/Sounds/`、内置专注模式白名单引导。
- **内置无版权铃声**：随工程打包 5 首程序化合成的双端原生铃声（清晨钟声、柔和和弦、经典双铃、清脆木琴、活力脉冲），同时支持从本地导入音频文件。

---

## 目录结构

```text
CycleClock/
├── lib/
│   ├── data/        # 共享 JSON 原子存储与备份导入导出（AlarmRepository）
│   ├── engine/      # 周期计算与 60 条滚动调度队列引擎（CycleEngine）
│   ├── l10n/        # 简体中文文案与日期/倒计时/周期规则格式化
│   ├── models/      # 闹钟实体、全局设置与休假模式模型
│   ├── pages/       # 首页列表、新建/编辑、全屏响铃、设置与权限自检页
│   ├── platform/    # MethodChannel / EventChannel 原生桥接
│   ├── state/       # ChangeNotifier 状态控制器（AlarmController）
│   └── theme/       # 浅色/深色极简现代时钟主题
├── android/         # Android Kotlin 原生闹钟引擎与 WAV 内置铃声
├── ios/             # iOS Swift 原生调度/音频转码与 CAF 内置铃声
├── scripts/
│   ├── run_android.sh        # Android 真机一键运行脚本
│   ├── build_release.sh      # Android APK + 无签名 iOS IPA 一键打包脚本
│   └── generate_ringtones.py # 5 首无版权内置铃声合成脚本
└── test/            # 周期引擎单测、持久化单测与核心交互 Widget 测试
```

---

## 开发与运行

本项目使用 **FVM** 管理 Flutter SDK（当前绑定版本见 `.fvmrc`：`3.47.7`）。

### 1. 获取依赖与代码检查

```bash
fvm flutter pub get
fvm flutter analyze
fvm flutter test --timeout 20s
```

### 2. Android 真机一键运行

通过 USB 或无线调试连接 Android 真机后运行：

```bash
# 默认 debug 模式运行（支持热重载）
./scripts/run_android.sh

# release 模式运行（适合测试杀进程、锁屏唤醒与真实性能）
./scripts/run_android.sh --release

# 多台设备时手动指定设备 ID
./scripts/run_android.sh --device <device_id>
```

### 3. 一键打包（APK & 无签名 IPA）

打包产物统一输出至 `dist/` 目录，并在完成后自动打开该文件夹：

```bash
# 同时打包 Android Release APK + 无签名 iOS IPA
./scripts/build_release.sh

# 仅打包 Android APK（加 --debug 可打调试包）
./scripts/build_release.sh --target apk

# 仅打包无签名 iOS IPA（适用于无证书环境，可通过自签工具或 TrollStore 安装）
./scripts/build_release.sh --target ipa
```

### 4. 重新合成内置铃声（可选）

```bash
python3 scripts/generate_ringtones.py
```

---

## 双端权限说明

- **Android**：首次安装打开 App 会自动请求通知权限；为确保上滑杀进程与息屏状态下正常弹出顶部横幅及全屏响铃页，建议在 App 右上角「权限自检」中确认开启：
  1. 通知权限
  2. 精准闹钟权限
  3. 锁屏全屏响铃权限
  4. 忽略电池优化
- **iOS**：请在「权限自检」中开启通知与声音权限，并按页面指引将「循时」加入系统「专注模式（睡眠/勿扰）」允许通知白名单，避免静音或专注模式拦截提醒。
