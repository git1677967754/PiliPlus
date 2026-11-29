import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/frame_interpolation_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/enhance_rule_manager.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';

/// 播放器画质增强（智能超分辨率 + 原生平滑插帧）混入。
mixin PlayerEnhanceMixin {
  Player? get videoPlayerController;
  bool get isLive;
  int? get enhancePgcType;
  Future<String> get copyShadersToExternalDirectory;

  int? _enhanceTid;
  String? _enhanceTname;
  int? _enhanceTidV2;
  String? _enhanceTnameV2;
  int? _enhanceLiveParentAreaId;
  int? _enhanceLiveAreaId;
  String? _enhanceMediaKey;
  int? _enhanceSourceWidth;
  int? _enhanceSourceHeight;

  final Rxn<SuperResolutionType> manualSuperResolution =
      Rxn<SuperResolutionType>();
  final Rxn<FrameInterpolationType> manualInterpolation =
      Rxn<FrameInterpolationType>();

  final Rx<SuperResolutionType> superResolutionType =
      SuperResolutionType.disable.obs;
  final Rx<FrameInterpolationType> interpolationType =
      FrameInterpolationType.disable.obs;
  final Rx<SuperResolutionType> autoResolvedSuperResolution =
      SuperResolutionType.disable.obs;
  final Rx<FrameInterpolationType> autoResolvedInterpolation =
      FrameInterpolationType.disable.obs;
  final RxBool superResolutionSkippedByResolution = false.obs;
  final RxString enhanceCategoryLabel = '全局兜底'.obs;

  SuperResolutionType? _lastAppliedSr;
  bool? _lastAppliedSrMobileMode;
  FrameInterpolationType? _lastAppliedInterp;
  String? _lastAppliedTscale;
  String? _lastAppliedDisplayFps;

  void prepareEnhanceForMedia({
    required String mediaKey,
    int? tid,
    String? tname,
    int? tidV2,
    String? tnameV2,
    int? liveParentAreaId,
    int? liveAreaId,
    int? width,
    int? height,
  }) {
    final isNewMedia = _enhanceMediaKey != mediaKey;
    _enhanceMediaKey = mediaKey;
    if (isNewMedia) {
      manualSuperResolution.value = null;
      manualInterpolation.value = null;
      superResolutionSkippedByResolution.value = false;
      _enhanceTid = tid;
      _enhanceTname = tname;
      _enhanceTidV2 = tidV2;
      _enhanceTnameV2 = tnameV2;
      _enhanceLiveParentAreaId = liveParentAreaId;
      _enhanceLiveAreaId = liveAreaId;
      _enhanceSourceWidth = width;
      _enhanceSourceHeight = height;
    } else {
      if (tid != null) _enhanceTid = tid;
      if (tname != null) _enhanceTname = tname;
      if (tidV2 != null) _enhanceTidV2 = tidV2;
      if (tnameV2 != null) _enhanceTnameV2 = tnameV2;
      if (liveParentAreaId != null) {
        _enhanceLiveParentAreaId = liveParentAreaId;
      }
      if (liveAreaId != null) _enhanceLiveAreaId = liveAreaId;
      if (width != null && height != null && width > 0 && height > 0) {
        _enhanceSourceWidth = width;
        _enhanceSourceHeight = height;
      }
    }
  }

  void resetAppliedEnhanceCache() {
    _lastAppliedSr = null;
    _lastAppliedSrMobileMode = null;
    _lastAppliedInterp = null;
    _lastAppliedTscale = null;
    _lastAppliedDisplayFps = null;
  }

  Future<void> updateEnhanceSourceResolution(int? width, int? height) async {
    if (width == null || height == null || width <= 0 || height <= 0) {
      return;
    }
    if (width == _enhanceSourceWidth && height == _enhanceSourceHeight) {
      return;
    }
    _enhanceSourceWidth = width;
    _enhanceSourceHeight = height;
    await applyEnhanceConfig();
  }

  Future<void> updateEnhanceMetadata({
    int? tid,
    String? tname,
    int? tidV2,
    String? tnameV2,
    int? liveParentAreaId,
    int? liveAreaId,
  }) async {
    var changed = false;
    if (tid != null && tid != _enhanceTid) {
      _enhanceTid = tid;
      changed = true;
    }
    if (tname != null && tname != _enhanceTname) {
      _enhanceTname = tname;
      changed = true;
    }
    if (tidV2 != null && tidV2 != _enhanceTidV2) {
      _enhanceTidV2 = tidV2;
      changed = true;
    }
    if (tnameV2 != null && tnameV2 != _enhanceTnameV2) {
      _enhanceTnameV2 = tnameV2;
      changed = true;
    }
    if (liveParentAreaId != null &&
        liveParentAreaId != _enhanceLiveParentAreaId) {
      _enhanceLiveParentAreaId = liveParentAreaId;
      changed = true;
    }
    if (liveAreaId != null && liveAreaId != _enhanceLiveAreaId) {
      _enhanceLiveAreaId = liveAreaId;
      changed = true;
    }
    if (changed) {
      await applyEnhanceConfig();
    }
  }

  Future<void> setShader([SuperResolutionType? type, NativePlayer? pp]) async {
    if (type != null) {
      manualSuperResolution.value = type;
      superResolutionSkippedByResolution.value = false;
      superResolutionType.value = type;
      await _applyShaderToPlayer(type, pp ?? videoPlayerController);
      return;
    }
    await applyEnhanceConfig(player: pp, forceShader: true);
  }

  Future<void> resetSuperResolutionToAuto() async {
    manualSuperResolution.value = null;
    await applyEnhanceConfig(forceShader: true);
  }

  Future<void> setInterpolation(FrameInterpolationType? type) async {
    manualInterpolation.value = supportsFrameInterpolation() ? type : null;
    await applyEnhanceConfig(forceInterpolation: true);
  }

  Future<void> applyEnhanceConfig({
    NativePlayer? player,
    bool force = false,
    bool forceShader = false,
    bool forceInterpolation = false,
  }) async {
    await EnhanceRuleManager.instance.ensureLoaded();

    final interpSupported = supportsFrameInterpolation();
    final resolved = EnhanceRuleManager.instance.resolve(
      media: EnhanceMediaMetadata(
        isLive: isLive,
        pgcType: isLive ? null : enhancePgcType,
        tid: _enhanceTid,
        tname: _enhanceTname,
        tidV2: _enhanceTidV2,
        tnameV2: _enhanceTnameV2,
        liveParentAreaId: _enhanceLiveParentAreaId,
        liveAreaId: _enhanceLiveAreaId,
      ),
      enableSuperResolution: Pref.enableSuperResolution,
      enableFrameInterpolation:
          interpSupported && Pref.enableFrameInterpolation,
      superResolutionZoneMap: Pref.superResolutionZoneMap,
      frameInterpolationZoneMap: Pref.frameInterpolationZoneMap,
      superResolutionFallback: Pref.superResolutionFallback,
      frameInterpolationFallback: Pref.frameInterpolationFallback,
    );

    enhanceCategoryLabel.value = resolved.categoryLabel;
    autoResolvedSuperResolution.value = resolved.superResolution;
    autoResolvedInterpolation.value = interpSupported
        ? resolved.interpolation
        : FrameInterpolationType.disable;

    final skippedByRes =
        manualSuperResolution.value == null &&
        resolved.superResolution != SuperResolutionType.disable &&
        shouldSkipSuperResolutionForResolution(
          sourceWidth: _enhanceSourceWidth,
          sourceHeight: _enhanceSourceHeight,
        );
    superResolutionSkippedByResolution.value = skippedByRes;

    final effectiveSr =
        manualSuperResolution.value ??
        (skippedByRes ? SuperResolutionType.disable : resolved.superResolution);
    final effectiveInterp = interpSupported
        ? (manualInterpolation.value ?? resolved.interpolation)
        : FrameInterpolationType.disable;

    superResolutionType.value = effectiveSr;
    interpolationType.value = effectiveInterp;

    final pp = player ?? videoPlayerController;
    if (pp == null) return;

    // 先加载 GLSL 着色器管线，再下发插帧参数，避免渲染上下文多次重建。
    if (force ||
        forceShader ||
        effectiveSr != _lastAppliedSr ||
        (effectiveSr == SuperResolutionType.efficiency &&
            PlatformUtils.isMobile != _lastAppliedSrMobileMode)) {
      await _applyShaderToPlayer(effectiveSr, pp);
    }

    final targetFpsStr = formatTargetFps(resolveTargetFps());
    final tscale = effectiveInterp.tscale;
    if (force ||
        forceInterpolation ||
        effectiveInterp != _lastAppliedInterp ||
        tscale != _lastAppliedTscale ||
        (effectiveInterp != FrameInterpolationType.disable &&
            targetFpsStr != _lastAppliedDisplayFps)) {
      applyInterpolationToPlayer(
        pp,
        type: effectiveInterp,
        targetFpsOverride: targetFpsStr,
        fallbackVideoSync: Pref.videoSync,
      );
      _lastAppliedInterp = effectiveInterp;
      _lastAppliedTscale = tscale;
      _lastAppliedDisplayFps = effectiveInterp == FrameInterpolationType.disable
          ? null
          : targetFpsStr;
    }
  }

  Future<void> _applyShaderToPlayer(
    SuperResolutionType type,
    NativePlayer? pp,
  ) async {
    if (pp == null) return;
    _lastAppliedSr = type;
    _lastAppliedSrMobileMode = PlatformUtils.isMobile;
    final shaders = shaderAssetsForType(type);
    if (shaders == null) {
      await pp.command(const ['change-list', 'glsl-shaders', 'clr', '']);
      return;
    }
    await pp.command([
      'change-list',
      'glsl-shaders',
      'set',
      PathUtils.buildShadersAbsolutePath(
        await copyShadersToExternalDirectory,
        shaders,
      ),
    ]);
  }

  static List<String> anime4kLiteShaders({bool? isMobileOverride}) =>
      (isMobileOverride ?? PlatformUtils.isMobile)
          ? Assets.mpvAnime4KShadersMobileLite
          : Assets.mpvAnime4KShadersLite;

  static List<String>? shaderAssetsForType(
    SuperResolutionType type, {
    bool? isMobileOverride,
  }) => switch (type) {
    SuperResolutionType.disable => null,
    SuperResolutionType.efficiency => anime4kLiteShaders(
      isMobileOverride: isMobileOverride,
    ),
    SuperResolutionType.quality => Assets.mpvAnime4KShaders,
    SuperResolutionType.fsrcnnx => Assets.mpvFsrcnnxShaders,
    SuperResolutionType.cas => Assets.mpvCasShaders,
  };

  /// 超分高分辨率自动跳过阈值常量：
  /// -1 表示自适应当前显示器物理分辨率；0 表示不限制；>0 表示片源短边像素上限。
  static const int maxSourceEdgeScreenAdaptive = -1;
  static const int maxSourceEdgeUnlimited = 0;
  static const int _macroblockAlignmentTolerance = 32;

  /// 返回视频解码 `(shortEdge, longEdge)`，未知或无效时返回 null。
  static ({int shortEdge, int longEdge})? resolveSourceBounds(
    int? width,
    int? height,
  ) {
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    return (
      shortEdge: math.min(width, height),
      longEdge: math.max(width, height),
    );
  }

  /// 返回视频解码短边像素，未知或无效时返回 null。
  static int? resolveSourceShortEdge(int? width, int? height) =>
      resolveSourceBounds(width, height)?.shortEdge;

  /// 返回当前屏幕物理分辨率 `(shortEdge, longEdge)`；桌面多屏优先取当前视图所在显示器。
  static ({int shortEdge, int longEdge})? resolveCurrentDisplayBounds({
    Iterable<ui.Size>? displaySizes,
  }) {
    Iterable<ui.Size> candidates;
    if (displaySizes != null) {
      candidates = displaySizes;
    } else {
      final dispatcher = ui.PlatformDispatcher.instance;
      ui.Size? activeSize;
      if (dispatcher.displays.isNotEmpty) {
        try {
          final view = dispatcher.implicitView ??
              (dispatcher.views.isNotEmpty ? dispatcher.views.first : null);
          activeSize = view?.display.size;
        } catch (_) {
          activeSize = null;
        }
      }
      if (activeSize != null && activeSize.width > 0 && activeSize.height > 0) {
        candidates = [activeSize];
      } else {
        candidates = dispatcher.displays.map((d) => d.size);
      }
    }

    var maxArea = 0.0;
    ({int shortEdge, int longEdge})? best;
    for (final size in candidates) {
      final w = size.width;
      final h = size.height;
      if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) continue;
      final area = w * h;
      if (area >= maxArea) {
        maxArea = area;
        final wi = w.round();
        final hi = h.round();
        best = (
          shortEdge: math.min(wi, hi),
          longEdge: math.max(wi, hi),
        );
      }
    }
    return best;
  }

  /// 片源分辨率超出上限（默认 `-1` 自适应当前显示器物理分辨率）时自动跳过超分。
  static bool shouldSkipSuperResolutionForResolution({
    int? sourceWidth,
    int? sourceHeight,
    int? maxShortEdgeOverride,
    Iterable<ui.Size>? displaySizes,
  }) {
    final maxEdge =
        maxShortEdgeOverride ?? Pref.superResolutionMaxSourceShortEdge;
    if (maxEdge == maxSourceEdgeUnlimited) {
      return false;
    }
    final srcBounds = resolveSourceBounds(sourceWidth, sourceHeight);
    if (srcBounds == null) {
      return false;
    }
    if (maxEdge < 0) {
      final displayBounds = resolveCurrentDisplayBounds(
        displaySizes: displaySizes,
      );
      if (displayBounds == null) {
        return false;
      }
      return srcBounds.shortEdge >
              displayBounds.shortEdge + _macroblockAlignmentTolerance ||
          srcBounds.longEdge >
              displayBounds.longEdge + _macroblockAlignmentTolerance;
    }
    return srcBounds.shortEdge > maxEdge;
  }

  /// Android (`SurfaceTexture` + `mpv` `context_android.c`) 无硬件 VSync 阻塞与
  /// 呈现时序反馈，`eglSwapBuffers` 可无节流突破千帧，导致 `display-resample`
  /// 出现严重递增音画不同步，因此安卓端禁用原生插帧（仅保留超分辨率）。
  static bool supportsFrameInterpolation({bool? isAndroidOverride}) =>
      !(isAndroidOverride ?? Platform.isAndroid);

  /// Linux GTK Flutter (`FlTextureGL`) 合成交换率上限为 60Hz。
  /// 若 mpv `display-fps-override` 高于此值会导致插帧与消费节奏失配而大量丢帧抖动。
  static const double linuxCompositorMaxFps = 60.0;

  static double resolveTargetFps({
    double? manualTargetFps,
    Iterable<double>? displayRefreshRates,
    bool? isLinuxOverride,
  }) {
    final configured = manualTargetFps ?? Pref.interpolationTargetFps;
    if (configured > 0) {
      return configured;
    }
    final rates =
        displayRefreshRates ??
        ui.PlatformDispatcher.instance.displays.map((d) => d.refreshRate);
    var best = 0.0;
    for (final rate in rates) {
      if (rate > best && rate.isFinite) {
        best = rate;
      }
    }
    if (best <= 0) {
      return 0;
    }
    final isLinux = isLinuxOverride ?? Platform.isLinux;
    if (isLinux && best > linuxCompositorMaxFps) {
      return linuxCompositorMaxFps;
    }
    return best;
  }

  static String formatTargetFps(double fps) {
    if (fps <= 0 || !fps.isFinite) return '0';
    final rounded = fps.roundToDouble();
    if ((fps - rounded).abs() < 0.05) {
      return rounded.toInt().toString();
    }
    return fps.toStringAsFixed(2);
  }

  static void applyInterpolationToPlayer(
    NativePlayer pp, {
    required FrameInterpolationType type,
    required String targetFpsOverride,
    required String fallbackVideoSync,
    bool? isAndroidOverride,
  }) {
    if (supportsFrameInterpolation(isAndroidOverride: isAndroidOverride) &&
        type != FrameInterpolationType.disable &&
        type.tscale != null) {
      pp
        ..setProperty('video-sync', 'display-resample')
        ..setProperty('tscale', type.tscale!)
        ..setProperty('display-fps-override', targetFpsOverride)
        ..setProperty('interpolation', 'yes');
    } else {
      pp
        ..setProperty('interpolation', 'no')
        ..setProperty('video-sync', fallbackVideoSync)
        ..setProperty('display-fps-override', '0');
    }
  }
}
