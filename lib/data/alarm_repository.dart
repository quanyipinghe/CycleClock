/// 循时（CycleClock）本地共享 JSON 持久化仓库。
///
/// 采用「临时文件写入 → 旧文件备份 .bak → 原子替换」策略，防止意外断电或强杀导致数据损坏；
/// 同时供 Android 原生广播接收器（BOOT_COMPLETED / TIME_SET / TIMEZONE_CHANGED）直接读取。
library;

import 'dart:convert';
import 'dart:io';

import '../models/app_settings.dart';

class AlarmRepository {
  AlarmRepository({required String storageDirectoryPath})
      : _directoryPath = storageDirectoryPath;

  static const String storeFileName = 'cycle_clock_store.json';
  static const String backupFileName = 'cycle_clock_store.json.bak';
  static const String tempFileName = 'cycle_clock_store.json.tmp';

  final String _directoryPath;

  File get _storeFile => File('$_directoryPath/$storeFileName');
  File get _backupFile => File('$_directoryPath/$backupFileName');
  File get _tempFile => File('$_directoryPath/$tempFileName');

  /// 从本地加载存储数据；主文件损坏时自动尝试回退 .bak 备份文件。
  Future<CycleClockStoreData> load() async {
    final primary = await _tryReadFile(_storeFile);
    if (primary != null) return primary;

    final backup = await _tryReadFile(_backupFile);
    if (backup != null) {
      // 从备份恢复后同步回写主文件
      await save(backup);
      return backup;
    }

    return const CycleClockStoreData();
  }

  /// 原子写入本地存储文件。
  Future<void> save(CycleClockStoreData data) async {
    final dir = Directory(_directoryPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final encoded = const JsonEncoder.withIndent('  ').convert(data.toJson());
    await _tempFile.writeAsString(encoded, flush: true);

    if (await _storeFile.exists()) {
      await _storeFile.copy(_backupFile.path);
    }

    await _tempFile.rename(_storeFile.path);
  }

  /// 导出为格式化 JSON 字符串用于备份迁移。
  String exportToJsonString(CycleClockStoreData data) {
    return const JsonEncoder.withIndent('  ').convert(data.toJson());
  }

  /// 解析并校验导入的 JSON 备份字符串；格式无效时抛出 [FormatException]。
  CycleClockStoreData parseImportJson(String rawJson) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (e) {
      throw FormatException('JSON 格式解析失败：$e');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('备份文件顶层结构无效，应为 JSON 对象');
    }

    if (!decoded.containsKey('alarms') || decoded['alarms'] is! List) {
      throw const FormatException('备份文件缺少有效的 alarms 列表字段');
    }

    return CycleClockStoreData.fromJson(decoded);
  }

  Future<CycleClockStoreData?> _tryReadFile(File file) async {
    try {
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      if (content.trim().isEmpty) return null;
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic>) return null;
      return CycleClockStoreData.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}
