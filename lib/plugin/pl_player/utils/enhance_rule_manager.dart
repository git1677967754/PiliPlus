import 'dart:convert';
import 'dart:io' show File;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/frame_interpolation_type.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as path;

class EnhanceMatchRule {
  final bool? isLive;
  final List<int> pgcTypes;
  final List<int> tids;
  final List<String> tnameKeywords;
  final List<int> liveParentAreaIds;
  final List<int> liveAreaIds;

  const EnhanceMatchRule({
    this.isLive,
    this.pgcTypes = const [],
    this.tids = const [],
    this.tnameKeywords = const [],
    this.liveParentAreaIds = const [],
    this.liveAreaIds = const [],
  });

  factory EnhanceMatchRule.fromJson(Map<String, dynamic> json) {
    return EnhanceMatchRule(
      isLive: json['isLive'] as bool?,
      pgcTypes: _intList(json['pgcTypes']),
      tids: _intList(json['tids']),
      tnameKeywords: _stringList(json['tnameKeywords']),
      liveParentAreaIds: _intList(json['liveParentAreaIds']),
      liveAreaIds: _intList(json['liveAreaIds']),
    );
  }

  static List<int> _intList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is int) item else if (item is num) item.toInt(),
    ];
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim().toLowerCase(),
    ];
  }
}

class EnhanceRuleCategory {
  final String id;
  final String label;
  final SuperResolutionType defaultSuperResolution;
  final FrameInterpolationType defaultInterpolation;
  final EnhanceMatchRule match;

  const EnhanceRuleCategory({
    required this.id,
    required this.label,
    required this.defaultSuperResolution,
    required this.defaultInterpolation,
    required this.match,
  });

  factory EnhanceRuleCategory.fromJson(Map<String, dynamic> json) {
    return EnhanceRuleCategory(
      id: json['id'] as String,
      label: (json['label'] as String?) ?? (json['id'] as String),
      defaultSuperResolution:
          SuperResolutionType.tryFromName(
            json['defaultSuperResolution'] as String?,
          ) ??
          SuperResolutionType.disable,
      defaultInterpolation:
          FrameInterpolationType.tryFromName(
            json['defaultInterpolation'] as String?,
          ) ??
          FrameInterpolationType.disable,
      match: json['match'] is Map<String, dynamic>
          ? EnhanceMatchRule.fromJson(json['match'] as Map<String, dynamic>)
          : const EnhanceMatchRule(),
    );
  }
}

class EnhanceRulesConfig {
  final int version;
  final List<EnhanceRuleCategory> categories;

  const EnhanceRulesConfig({
    this.version = 1,
    this.categories = const [],
  });

  factory EnhanceRulesConfig.fromJson(Map<String, dynamic> json) {
    final rawCategories = json['categories'];
    final categories = <EnhanceRuleCategory>[];
    if (rawCategories is List) {
      for (final item in rawCategories) {
        if (item is Map<String, dynamic> && item['id'] is String) {
          categories.add(EnhanceRuleCategory.fromJson(item));
        }
      }
    }
    return EnhanceRulesConfig(
      version: (json['version'] as num?)?.toInt() ?? 1,
      categories: categories,
    );
  }
}

class EnhanceMediaMetadata {
  final bool isLive;
  final int? pgcType;
  final int? tid;
  final String? tname;
  final int? tidV2;
  final String? tnameV2;
  final int? liveParentAreaId;
  final int? liveAreaId;

  const EnhanceMediaMetadata({
    required this.isLive,
    this.pgcType,
    this.tid,
    this.tname,
    this.tidV2,
    this.tnameV2,
    this.liveParentAreaId,
    this.liveAreaId,
  });
}

class EnhanceResolutionResult {
  final String? categoryId;
  final String categoryLabel;
  final SuperResolutionType superResolution;
  final FrameInterpolationType interpolation;

  const EnhanceResolutionResult({
    required this.categoryId,
    required this.categoryLabel,
    required this.superResolution,
    required this.interpolation,
  });

  bool get isFallback => categoryId == null;
}

class EnhanceRuleManager {
  EnhanceRuleManager._();

  static final EnhanceRuleManager instance = EnhanceRuleManager._();

  EnhanceRulesConfig _config = const EnhanceRulesConfig();
  bool _loaded = false;
  bool _isUsingCustomFile = false;
  Future<void>? _loadingFuture;

  EnhanceRulesConfig get config => _config;
  List<EnhanceRuleCategory> get categories => _config.categories;
  bool get isLoaded => _loaded;
  bool get isUsingCustomFile => _isUsingCustomFile;

  static String get customRulesFilePath =>
      path.join(appSupportDirPath, 'enhance_rules.json');

  Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    return _loadingFuture ??= _loadInternal();
  }

  Future<void> reload() {
    _loaded = false;
    _loadingFuture = null;
    return ensureLoaded();
  }

  Future<void> _loadInternal() async {
    try {
      try {
        final customFile = File(customRulesFilePath);
        if (customFile.existsSync()) {
          final raw = await customFile.readAsString();
          loadFromJsonString(raw, isCustomFile: true);
          return;
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('EnhanceRuleManager custom file load error: $e');
        }
      }

      final assetRaw = await rootBundle.loadString(Assets.enhanceRulesConfig);
      loadFromJsonString(assetRaw, isCustomFile: false);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('EnhanceRuleManager asset load error: $e');
      }
      _loaded = true;
    } finally {
      _loadingFuture = null;
    }
  }

  void loadFromJsonString(String jsonStr, {bool isCustomFile = false}) {
    final decoded = jsonDecode(jsonStr);
    if (decoded is Map<String, dynamic>) {
      _config = EnhanceRulesConfig.fromJson(decoded);
      _isUsingCustomFile = isCustomFile;
      _loaded = true;
    }
  }

  EnhanceRuleCategory? matchCategory(EnhanceMediaMetadata media) {
    final candidates = _config.categories
        .where((c) => c.match.isLive == null || c.match.isLive == media.isLive)
        .toList(growable: false);

    if (media.isLive) {
      if (media.liveAreaId case final areaId?) {
        for (final c in candidates) {
          if (c.match.liveAreaIds.contains(areaId)) return c;
        }
      }
      if (media.liveParentAreaId case final parentAreaId?) {
        for (final c in candidates) {
          if (c.match.liveParentAreaIds.contains(parentAreaId)) return c;
        }
      }
      if (media.liveAreaId != null || media.liveParentAreaId != null) {
        for (final c in candidates) {
          if (c.match.isLive == true &&
              c.match.liveAreaIds.isEmpty &&
              c.match.liveParentAreaIds.isEmpty) {
            return c;
          }
        }
      }
      return null;
    }

    if (media.pgcType case final pgcType?) {
      for (final c in candidates) {
        if (c.match.pgcTypes.contains(pgcType)) return c;
      }
    }

    final tid = media.tid;
    final tidV2 = media.tidV2;
    if (tid != null || tidV2 != null) {
      for (final c in candidates) {
        if ((tid != null && c.match.tids.contains(tid)) ||
            (tidV2 != null && c.match.tids.contains(tidV2))) {
          return c;
        }
      }
    }

    final tnames = [
      if (media.tname case final s? when s.isNotEmpty) s.toLowerCase(),
      if (media.tnameV2 case final s? when s.isNotEmpty) s.toLowerCase(),
    ];
    if (tnames.isNotEmpty) {
      for (final c in candidates) {
        for (final keyword in c.match.tnameKeywords) {
          for (final tname in tnames) {
            if (tname.contains(keyword)) return c;
          }
        }
      }
    }

    return null;
  }

  EnhanceResolutionResult resolve({
    required EnhanceMediaMetadata media,
    required bool enableSuperResolution,
    required bool enableFrameInterpolation,
    required Map<String, SuperResolutionType> superResolutionZoneMap,
    required Map<String, FrameInterpolationType> frameInterpolationZoneMap,
    required SuperResolutionType superResolutionFallback,
    required FrameInterpolationType frameInterpolationFallback,
  }) {
    final category = matchCategory(media);
    final categoryLabel = category?.label ?? '全局兜底';

    // 直播尚未获取到分区信息前，避免插帧误命中点播全局兜底而短暂开启后又关闭。
    final waitingLiveArea =
        media.isLive &&
        category == null &&
        media.liveAreaId == null &&
        media.liveParentAreaId == null;

    final SuperResolutionType sr;
    if (!enableSuperResolution || waitingLiveArea) {
      sr = SuperResolutionType.disable;
    } else if (category != null) {
      sr =
          superResolutionZoneMap[category.id] ??
          category.defaultSuperResolution;
    } else {
      sr = superResolutionFallback;
    }

    final FrameInterpolationType interp;
    if (!enableFrameInterpolation || waitingLiveArea) {
      interp = FrameInterpolationType.disable;
    } else if (category != null) {
      interp =
          frameInterpolationZoneMap[category.id] ??
          category.defaultInterpolation;
    } else {
      interp = frameInterpolationFallback;
    }

    return EnhanceResolutionResult(
      categoryId: category?.id,
      categoryLabel: categoryLabel,
      superResolution: sr,
      interpolation: interp,
    );
  }
}
