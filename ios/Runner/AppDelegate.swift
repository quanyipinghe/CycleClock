import AudioToolbox
import AVFoundation
import Flutter
import UIKit
import UniformTypeIdentifiers
import UserNotifications

// MARK: - iOS 闹钟事件通道封装

final class AlarmStreamHandler: NSObject, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  var pendingLaunchEvent: [String: Any]?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  func emit(_ payload: [String: Any]) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      if let sink = self.eventSink {
        sink(payload)
      } else if (payload["type"] as? String) == "ringing" {
        self.pendingLaunchEvent = payload
      }
    }
  }
}

// MARK: - iOS 60 条滚动本地通知调度器

final class RollingNotificationScheduler {
  static let categoryId = "CYCLE_CLOCK_ALARM_CATEGORY"
  static let actionSnooze = "CYCLE_CLOCK_ACTION_SNOOZE"
  static let actionDismiss = "CYCLE_CLOCK_ACTION_DISMISS"

  func registerCategories() {
    let snooze = UNNotificationAction(
      identifier: Self.actionSnooze,
      title: "稍后提醒",
      options: []
    )
    let dismiss = UNNotificationAction(
      identifier: Self.actionDismiss,
      title: "关闭",
      options: [.destructive]
    )
    let category = UNNotificationCategory(
      identifier: Self.categoryId,
      actions: [snooze, dismiss],
      intentIdentifiers: [],
      options: [.customDismissAction]
    )
    UNUserNotificationCenter.current().setNotificationCategories([category])
  }

  func syncSchedule(occurrences: [[String: Any]], completion: @escaping () -> Void) {
    let center = UNUserNotificationCenter.current()
    center.removeAllPendingNotificationRequests()

    // 严格限制在 60 条以内，为临时稍后提醒保留 4 条系统余量（Apple 上限 64）
    let limited = Array(occurrences.prefix(60))
    let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
    let group = DispatchGroup()

    for occ in limited {
      guard let triggerMs = (occ["triggerAtMs"] as? NSNumber)?.int64Value,
            triggerMs > nowMs else {
        continue
      }
      group.enter()
      scheduleSingle(occ: occ, triggerMs: triggerMs) {
        group.leave()
      }
    }

    group.notify(queue: .main) {
      completion()
    }
  }

  func scheduleSingle(occ: [String: Any], triggerMs: Int64, completion: (() -> Void)? = nil) {
    let center = UNUserNotificationCenter.current()
    let identifier = (occ["occurrenceId"] as? String) ?? UUID().uuidString
    let title = (occ["title"] as? String) ?? "循时闹钟"
    let notes = (occ["notes"] as? String) ?? ""
    let ringMode = (occ["ringMode"] as? String) ?? "ringAndVibrate"
    let iosSoundName = (occ["iosSoundName"] as? String) ?? "morning_chime.caf"

    let content = UNMutableNotificationContent()
    content.title = title.isEmpty ? "循时闹钟" : title
    content.body = notes.isEmpty ? "周期闹钟时间已到" : notes
    content.categoryIdentifier = Self.categoryId
    if #available(iOS 15.0, *) {
      content.interruptionLevel = .timeSensitive
    }

    if ringMode != "vibrateOnly" {
      content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: iosSoundName))
    }

    // 透传闹钟信息以便点击通知或前台触发时恢复播音与 UI
    var userInfo: [AnyHashable: Any] = [:]
    for (k, v) in occ {
      if !(v is NSNull) {
        userInfo[k] = v
      }
    }
    content.userInfo = userInfo

    let triggerDate = Date(timeIntervalSince1970: TimeInterval(triggerMs) / 1000.0)
    let comps = Calendar.current.dateComponents(
      [.year, .month, .day, .hour, .minute, .second],
      from: triggerDate
    )
    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
    let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    center.add(request) { _ in
      completion?()
    }
  }
}

// MARK: - iOS 音频播放、渐强、震动与 AVFoundation 转码

final class AlarmAudioController {
  private var alarmPlayer: AVAudioPlayer?
  private var previewPlayer: AVAudioPlayer?
  private var fadeTimer: Timer?
  private var vibrateTimer: Timer?

  func startRinging(userInfo: [AnyHashable: Any]) {
    stopRinging()
    let ringMode = (userInfo["ringMode"] as? String) ?? "ringAndVibrate"
    let ringtoneId = (userInfo["ringtoneId"] as? String) ?? "morning_chime"
    let ringtonePath = userInfo["ringtonePath"] as? String
    let targetVol = Float((userInfo["volume"] as? NSNumber)?.doubleValue ?? 0.85)
    let fadeSec = (userInfo["fadeInSeconds"] as? NSNumber)?.intValue ?? 15

    if ringMode != "vibrateOnly" {
      if let url = resolveAudioURL(ringtoneId: ringtoneId, ringtonePath: ringtonePath) {
        playLooping(url: url, targetVolume: max(0.1, min(1.0, targetVol)), fadeInSeconds: max(0, fadeSec))
      }
    }
    if ringMode != "ringOnly" {
      startVibrationLoop()
    }
  }

  func stopRinging() {
    fadeTimer?.invalidate()
    fadeTimer = nil
    vibrateTimer?.invalidate()
    vibrateTimer = nil
    alarmPlayer?.stop()
    alarmPlayer = nil
  }

  func startPreview(ringtoneId: String, ringtonePath: String?, volume: Float) {
    stopPreview()
    guard let url = resolveAudioURL(ringtoneId: ringtoneId, ringtonePath: ringtonePath) else { return }
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
      try AVAudioSession.sharedInstance().setActive(true)
      let player = try AVAudioPlayer(contentsOf: url)
      player.numberOfLoops = -1
      player.volume = max(0.1, min(1.0, volume))
      player.play()
      previewPlayer = player
    } catch {
      // 忽略预览失败
    }
  }

  func stopPreview() {
    previewPlayer?.stop()
    previewPlayer = nil
  }

  private func playLooping(url: URL, targetVolume: Float, fadeInSeconds: Int) {
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, options: [])
      try AVAudioSession.sharedInstance().setActive(true)
      let player = try AVAudioPlayer(contentsOf: url)
      player.numberOfLoops = -1
      if fadeInSeconds <= 0 {
        player.volume = targetVolume
        player.play()
      } else {
        let startVol: Float = 0.05
        player.volume = startVol
        player.play()
        let totalSteps = max(1, fadeInSeconds * 5)
        var step = 0
        fadeTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] timer in
          step += 1
          let ratio = min(1.0, Float(step) / Float(totalSteps))
          self?.alarmPlayer?.volume = startVol + (targetVolume - startVol) * ratio
          if step >= totalSteps {
            timer.invalidate()
          }
        }
      }
      alarmPlayer = player
    } catch {
      // 忽略异常
    }
  }

  private func startVibrationLoop() {
    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    vibrateTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
      AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }
  }

  private func resolveAudioURL(ringtoneId: String, ringtonePath: String?) -> URL? {
    if let path = ringtonePath, !path.isEmpty, FileManager.default.fileExists(atPath: path) {
      return URL(fileURLWithPath: path)
    }
    if let bundled = Bundle.main.url(forResource: ringtoneId, withExtension: "caf") {
      return bundled
    }
    if let inSubdir = Bundle.main.url(forResource: ringtoneId, withExtension: "caf", subdirectory: "Sounds") {
      return inSubdir
    }
    return Bundle.main.url(forResource: "morning_chime", withExtension: "caf")
      ?? Bundle.main.url(forResource: "morning_chime", withExtension: "caf", subdirectory: "Sounds")
  }

  /// 使用原生 AVFoundation（AVAssetReader + AVAssetWriter）将 MP3/M4A/WAV
  /// 截取前 maxSeconds 秒并转码为 Linear PCM .caf，存入 Library/Sounds 供 UNNotificationSound 使用。
  func convertAudioToCaf(
    sourceURL: URL,
    destURL: URL,
    maxSeconds: Double = 29.0,
    completion: @escaping (Bool) -> Void
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        if FileManager.default.fileExists(atPath: destURL.path) {
          try FileManager.default.removeItem(at: destURL)
        }
        try FileManager.default.createDirectory(
          at: destURL.deletingLastPathComponent(),
          withIntermediateDirectories: true
        )

        let asset = AVURLAsset(url: sourceURL)
        guard let track = asset.tracks(withMediaType: .audio).first else {
          DispatchQueue.main.async { completion(false) }
          return
        }

        let reader = try AVAssetReader(asset: asset)
        let trimDuration = CMTime(seconds: maxSeconds, preferredTimescale: 600)
        reader.timeRange = CMTimeRange(start: .zero, duration: trimDuration)

        let readerOutputSettings: [String: Any] = [
          AVFormatIDKey: kAudioFormatLinearPCM,
          AVSampleRateKey: 22050.0,
          AVNumberOfChannelsKey: 1,
          AVLinearPCMBitDepthKey: 16,
          AVLinearPCMIsBigEndianKey: false,
          AVLinearPCMIsFloatKey: false,
          AVLinearPCMIsNonInterleaved: false,
        ]
        let readerOutput = AVAssetReaderTrackOutput(track: track, outputSettings: readerOutputSettings)
        reader.add(readerOutput)

        let writer = try AVAssetWriter(outputURL: destURL, fileType: .caf)
        let writerInput = AVAssetWriterInput(mediaType: .audio, outputSettings: readerOutputSettings)
        writerInput.expectsMediaDataInRealTime = false
        writer.add(writerInput)

        guard reader.startReading(), writer.startWriting() else {
          DispatchQueue.main.async { completion(false) }
          return
        }
        writer.startSession(atSourceTime: .zero)

        let queue = DispatchQueue(label: "com.cycleclock.caf.transcode")
        writerInput.requestMediaDataWhenReady(on: queue) {
          while writerInput.isReadyForMoreMediaData {
            if let buffer = readerOutput.copyNextSampleBuffer() {
              writerInput.append(buffer)
            } else {
              writerInput.markAsFinished()
              writer.finishWriting {
                let ok = writer.status == .completed
                DispatchQueue.main.async { completion(ok) }
              }
              break
            }
          }
        }
      } catch {
        DispatchQueue.main.async { completion(false) }
      }
    }
  }
}

// MARK: - AppDelegate 主入口与 MethodChannel 实现

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate,
  UIDocumentPickerDelegate
{
  private let streamHandler = AlarmStreamHandler()
  private let scheduler = RollingNotificationScheduler()
  private let audioController = AlarmAudioController()

  private var pendingPickerResult: FlutterResult?
  private var pickerMode: String = ""

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    scheduler.registerCategories()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let methodChannel = FlutterMethodChannel(name: "com.cycleclock/alarm", binaryMessenger: messenger)
    let eventChannel = FlutterEventChannel(name: "com.cycleclock/alarm_events", binaryMessenger: messenger)
    eventChannel.setStreamHandler(streamHandler)

    methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call: call, result: result)
    }
  }

  private func handleMethodCall(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getStorageDirectory":
      let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
      result(docs.path)

    case "syncSchedule":
      let args = call.arguments as? [String: Any]
      let occurrences = (args?["occurrences"] as? [[String: Any]]) ?? []
      scheduler.syncSchedule(occurrences: occurrences) {
        result(nil)
      }

    case "stopRinging":
      audioController.stopRinging()
      result(nil)

    case "triggerSnooze":
      audioController.stopRinging()
      if let args = call.arguments as? [String: Any],
         let triggerMs = (args["triggerAtMs"] as? NSNumber)?.int64Value
      {
        scheduler.scheduleSingle(occ: args, triggerMs: triggerMs) {
          result(nil)
        }
      } else {
        result(nil)
      }

    case "startPreview":
      let args = call.arguments as? [String: Any]
      let ringtoneId = (args?["ringtoneId"] as? String) ?? "morning_chime"
      let ringtonePath = args?["ringtonePath"] as? String
      let volume = Float((args?["volume"] as? NSNumber)?.doubleValue ?? 0.85)
      audioController.startPreview(ringtoneId: ringtoneId, ringtonePath: ringtonePath, volume: volume)
      result(nil)

    case "stopPreview":
      audioController.stopPreview()
      result(nil)

    case "importAudioFile":
      presentDocumentPicker(mode: "audio", result: result)

    case "exportBackupJson":
      let args = call.arguments as? [String: Any]
      let content = (args?["jsonContent"] as? String) ?? "{}"
      let fileName = (args?["suggestedFileName"] as? String) ?? "cycle_clock_backup.json"
      exportJsonBackup(content: content, fileName: fileName, result: result)

    case "importBackupJson":
      presentDocumentPicker(mode: "json", result: result)

    case "checkPermissions":
      checkPermissions(result: result)

    case "requestNotificationPermission":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
        DispatchQueue.main.async {
          result(nil)
        }
      }

    case "openPermissionSetting":
      let args = call.arguments as? [String: Any]
      let key = (args?["key"] as? String) ?? ""
      if key == "notifications" {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
          DispatchQueue.main.async {
            if !granted, let url = URL(string: UIApplication.openSettingsURLString) {
              UIApplication.shared.open(url)
            }
            result(nil)
          }
        }
      } else {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
        result(nil)
      }

    case "consumePendingLaunchEvent":
      let ev = streamHandler.pendingLaunchEvent
      streamHandler.pendingLaunchEvent = nil
      result(ev)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - UNUserNotificationCenterDelegate

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let info = notification.request.content.userInfo
    audioController.startRinging(userInfo: info)
    streamHandler.emit(buildRingingEvent(from: info))
    // 前台由 App 全屏响铃页和 AVAudioPlayer 接管，仅展示横幅提示
    completionHandler([.banner])
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let info = response.notification.request.content.userInfo
    let alarmId = (info["alarmId"] as? String) ?? ""

    switch response.actionIdentifier {
    case RollingNotificationScheduler.actionDismiss, UNNotificationDismissActionIdentifier:
      audioController.stopRinging()
      streamHandler.emit(["type": "dismissed", "alarmId": alarmId])

    case RollingNotificationScheduler.actionSnooze:
      audioController.stopRinging()
      let minutes = (info["snoozeIntervalMinutes"] as? NSNumber)?.intValue ?? 9
      let nextSnoozeNum = ((info["snoozeNumber"] as? NSNumber)?.intValue ?? 0) + 1
      let triggerMs = Int64((Date().timeIntervalSince1970 + Double(minutes * 60)) * 1000)
      var snoozeOcc: [String: Any] = [:]
      for (k, v) in info {
        if let ks = k as? String { snoozeOcc[ks] = v }
      }
      snoozeOcc["occurrenceId"] = "\(alarmId)_snooze_\(triggerMs)"
      snoozeOcc["triggerAtMs"] = triggerMs
      snoozeOcc["isSnooze"] = true
      snoozeOcc["snoozeNumber"] = nextSnoozeNum
      scheduler.scheduleSingle(occ: snoozeOcc, triggerMs: triggerMs)
      streamHandler.emit([
        "type": "snoozed",
        "alarmId": alarmId,
        "snoozeMinutes": minutes,
        "snoozeNumber": nextSnoozeNum,
      ])

    default:
      audioController.startRinging(userInfo: info)
      streamHandler.emit(buildRingingEvent(from: info))
    }

    completionHandler()
  }

  private func buildRingingEvent(from info: [AnyHashable: Any]) -> [String: Any] {
    return [
      "type": "ringing",
      "alarmId": (info["alarmId"] as? String) ?? "",
      "occurrenceId": (info["occurrenceId"] as? String) ?? "",
      "isSnooze": (info["isSnooze"] as? Bool) ?? false,
      "snoozeNumber": (info["snoozeNumber"] as? NSNumber)?.intValue ?? 0,
    ]
  }

  // MARK: - 权限自检与文件导入导出

  private func checkPermissions(result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let notifGranted = settings.authorizationStatus == .authorized
        || settings.authorizationStatus == .provisional
      let soundGranted = settings.soundSetting == .enabled
      DispatchQueue.main.async {
        result([
          [
            "key": "notifications",
            "title": "通知权限",
            "description": "允许循时在后台通过本地通知准时触发闹钟提醒",
            "granted": notifGranted,
            "critical": true,
          ],
          [
            "key": "sound",
            "title": "通知声音权限",
            "description": "确保锁屏通知能够播放内置或自定义铃声",
            "granted": soundGranted,
            "critical": true,
          ],
        ])
      }
    }
  }

  private func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let keyWindow = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first
    var top = keyWindow?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  private func presentDocumentPicker(mode: String, result: @escaping FlutterResult) {
    guard let vc = topViewController() else {
      result(nil)
      return
    }
    pendingPickerResult = result
    pickerMode = mode

    let types: [UTType] = mode == "audio"
      ? [.mp3, .mpeg4Audio, .wav, .audio]
      : [.json, .plainText]
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
    picker.delegate = self
    picker.allowsMultipleSelection = false
    vc.present(picker, animated: true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pendingPickerResult?(nil)
    pendingPickerResult = nil
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let callback = pendingPickerResult
    let mode = pickerMode
    pendingPickerResult = nil

    guard let sourceURL = urls.first else {
      callback?(nil)
      return
    }

    if mode == "json" {
      do {
        let text = try String(contentsOf: sourceURL, encoding: .utf8)
        callback?(text)
      } catch {
        callback?(FlutterError(code: "IMPORT_JSON_FAILED", message: error.localizedDescription, details: nil))
      }
      return
    }

    // 音频导入：保留原文件用于 App 前台无限循环，并转码前 29s 为 .caf 存入 Library/Sounds 供锁屏通知使用
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    let ringtonesDir = docs.appendingPathComponent("ringtones", isDirectory: true)
    let id = "custom_\(Int(Date().timeIntervalSince1970 * 1000))"
    let ext = sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension.lowercased()
    let displayName = sourceURL.deletingPathExtension().lastPathComponent
    let savedOriginal = ringtonesDir.appendingPathComponent("\(id).\(ext)")

    let libraryDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
    let cafFileName = "\(id).caf"
    let cafDest = libraryDir.appendingPathComponent("Sounds", isDirectory: true).appendingPathComponent(cafFileName)

    do {
      try FileManager.default.createDirectory(at: ringtonesDir, withIntermediateDirectories: true)
      if FileManager.default.fileExists(atPath: savedOriginal.path) {
        try FileManager.default.removeItem(at: savedOriginal)
      }
      try FileManager.default.copyItem(at: sourceURL, to: savedOriginal)

      audioController.convertAudioToCaf(sourceURL: savedOriginal, destURL: cafDest, maxSeconds: 29.0) { ok in
        callback?([
          "id": id,
          "name": displayName,
          "filePath": savedOriginal.path,
          "iosSoundName": ok ? cafFileName : "morning_chime.caf",
        ])
      }
    } catch {
      callback?(FlutterError(code: "IMPORT_AUDIO_FAILED", message: error.localizedDescription, details: nil))
    }
  }

  private func exportJsonBackup(content: String, fileName: String, result: @escaping FlutterResult) {
    guard let vc = topViewController() else {
      result(false)
      return
    }
    let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
    do {
      try content.write(to: tmpURL, atomically: true, encoding: .utf8)
      let activityVC = UIActivityViewController(activityItems: [tmpURL], applicationActivities: nil)
      activityVC.completionWithItemsHandler = { _, completed, _, _ in
        result(completed)
      }
      if let popover = activityVC.popoverPresentationController {
        popover.sourceView = vc.view
        popover.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 1, height: 1)
      }
      vc.present(activityVC, animated: true)
    } catch {
      result(false)
    }
  }
}
