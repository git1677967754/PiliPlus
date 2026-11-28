import 'dart:io';
import 'dart:ui' as ui;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/frame_interpolation_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/enhance_rule_manager.dart';
import 'package:PiliPlus/utils/path_utils.dart';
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
  final RxString enhanceCategoryLabel = '全局兜底'.obs;

  SuperResolutionType? _lastAppliedSr;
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
  }) {
    final isNewMedia = _enhanceMediaKey != mediaKey;
    _enhanceMediaKey = mediaKey;
    if (isNewMedia) {
      manualSuperResolution.value = null;
      manualInterpolation.value = null;
      _enhanceTid = tid;
      _enhanceTname = tname;
      _enhanceTidV2 = tidV2;
      _enhanceTnameV2 = tnameV2;
      _enhanceLiveParentAreaId = liveParentAreaId;
      _enhanceLiveAreaId = liveAreaId;
    } else {
      if (tid != null) _enhanceTid = tid;
      if (tname != null) _enhanceTname = tname;
      if (tidV2 != null) _enhanceTidV2 = tidV2;
      if (tnameV2 != null) _enhanceTnameV2 = tnameV2;
      if (liveParentAreaId != null) {
        _enhanceLiveParentAreaId = liveParentAreaId;
      }
      if (liveAreaId != null) _enhanceLiveAreaId = liveAreaId;
    }
  }

  void resetAppliedEnhanceCache() {
    _lastAppliedSr = null;
    _lastAppliedInterp = null;
    _lastAppliedTscale = null;
    _lastAppliedDisplayFps = null;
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

    final effectiveSr = manualSuperResolution.value ?? resolved.superResolution;
    final effectiveInterp = interpSupported
        ? (manualInterpolation.value ?? resolved.interpolation)
        : FrameInterpolationType.disable;

    superResolutionType.value = effectiveSr;
    interpolationType.value = effectiveInterp;

    final pp = player ?? videoPlayerController;
    if (pp == null) return;

    // 先加载 GLSL 着色器管线，再下发插帧参数，避免渲染上下文多次重建。
    if (force || forceShader || effectiveSr != _lastAppliedSr) {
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
    switch (type) {
      case SuperResolutionType.disable:
        await pp.command(const ['change-list', 'glsl-shaders', 'clr', '']);
      case SuperResolutionType.efficiency:
        await pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShadersLite,
          ),
        ]);
      case SuperResolutionType.quality:
        await pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShaders,
          ),
        ]);
      case SuperResolutionType.fsrcnnx:
        await pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvFsrcnnxShaders,
          ),
        ]);
      case SuperResolutionType.cas:
        await pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvCasShaders,
          ),
        ]);
    }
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
