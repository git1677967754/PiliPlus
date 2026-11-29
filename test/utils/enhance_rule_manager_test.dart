import 'dart:io';

import 'dart:ui' as ui;

import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/frame_interpolation_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/enhance_rule_manager.dart';
import 'package:PiliPlus/plugin/pl_player/utils/player_enhance_mixin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final manager = EnhanceRuleManager.instance;

  setUpAll(() {
    final jsonContent = File('assets/config/enhance_rules.json')
        .readAsStringSync();
    manager.loadFromJsonString(jsonContent);
  });

  test('loads bundled enhance_rules.json categories', () {
    expect(manager.isLoaded, isTrue);
    expect(manager.categories.length, 8);
    expect(
      manager.categories.map((c) => c.id),
      containsAll([
        'bangumi',
        'anime_ugc',
        'cinema',
        'game',
        'knowledge',
        'life_ent',
        'live_vtuber',
        'live_other',
      ]),
    );
  });

  test('matches PGC, UGC tid/tname, and Live categories accurately', () {
    final bangumi = manager.resolve(
      media: const EnhanceMediaMetadata(isLive: false, pgcType: 1),
      enableSuperResolution: true,
      enableFrameInterpolation: true,
      superResolutionZoneMap: const {},
      frameInterpolationZoneMap: const {},
      superResolutionFallback: SuperResolutionType.disable,
      frameInterpolationFallback: FrameInterpolationType.oversample,
    );
    expect(bangumi.categoryId, 'bangumi');
    expect(bangumi.superResolution, SuperResolutionType.efficiency);
    expect(bangumi.interpolation, FrameInterpolationType.oversample);

    final cinema = manager.resolve(
      media: const EnhanceMediaMetadata(isLive: false, pgcType: 2),
      enableSuperResolution: true,
      enableFrameInterpolation: true,
      superResolutionZoneMap: const {},
      frameInterpolationZoneMap: const {},
      superResolutionFallback: SuperResolutionType.disable,
      frameInterpolationFallback: FrameInterpolationType.oversample,
    );
    expect(cinema.categoryId, 'cinema');
    expect(cinema.superResolution, SuperResolutionType.fsrcnnx);
    expect(cinema.interpolation, FrameInterpolationType.mitchell);

    final animeUgc = manager.resolve(
      media: const EnhanceMediaMetadata(
        isLive: false,
        tid: 24,
        tname: 'MAD·AMV',
      ),
      enableSuperResolution: true,
      enableFrameInterpolation: true,
      superResolutionZoneMap: const {},
      frameInterpolationZoneMap: const {},
      superResolutionFallback: SuperResolutionType.disable,
      frameInterpolationFallback: FrameInterpolationType.oversample,
    );
    expect(animeUgc.categoryId, 'anime_ugc');
    expect(animeUgc.superResolution, SuperResolutionType.efficiency);

    final keywordTech = manager.resolve(
      media: const EnhanceMediaMetadata(
        isLive: false,
        tid: 999999,
        tname: '硬核编程教程',
      ),
      enableSuperResolution: true,
      enableFrameInterpolation: true,
      superResolutionZoneMap: const {},
      frameInterpolationZoneMap: const {},
      superResolutionFallback: SuperResolutionType.disable,
      frameInterpolationFallback: FrameInterpolationType.oversample,
    );
    expect(keywordTech.categoryId, 'knowledge');
    expect(keywordTech.superResolution, SuperResolutionType.cas);
    expect(keywordTech.interpolation, FrameInterpolationType.oversample);

    final liveVtuber = manager.resolve(
      media: const EnhanceMediaMetadata(isLive: true, liveParentAreaId: 9),
      enableSuperResolution: true,
      enableFrameInterpolation: true,
      superResolutionZoneMap: const {},
      frameInterpolationZoneMap: const {},
      superResolutionFallback: SuperResolutionType.disable,
      frameInterpolationFallback: FrameInterpolationType.oversample,
    );
    expect(liveVtuber.categoryId, 'live_vtuber');
    expect(liveVtuber.superResolution, SuperResolutionType.disable);
    expect(liveVtuber.interpolation, FrameInterpolationType.disable);
  });

  test('applies fallback rules and user overrides cleanly', () {
    final fallbackDefault = manager.resolve(
      media: const EnhanceMediaMetadata(
        isLive: false,
        tid: 888888,
        tname: '未知分区',
      ),
      enableSuperResolution: true,
      enableFrameInterpolation: true,
      superResolutionZoneMap: const {},
      frameInterpolationZoneMap: const {},
      superResolutionFallback: SuperResolutionType.disable,
      frameInterpolationFallback: FrameInterpolationType.oversample,
    );
    expect(fallbackDefault.isFallback, isTrue);
    expect(fallbackDefault.superResolution, SuperResolutionType.disable);
    expect(fallbackDefault.interpolation, FrameInterpolationType.oversample);

    final customOverride = manager.resolve(
      media: const EnhanceMediaMetadata(
        isLive: true,
        liveParentAreaId: 9,
      ),
      enableSuperResolution: true,
      enableFrameInterpolation: true,
      superResolutionZoneMap: const {
        'live_vtuber': SuperResolutionType.efficiency,
      },
      frameInterpolationZoneMap: const {
        'live_vtuber': FrameInterpolationType.catmullRom,
      },
      superResolutionFallback: SuperResolutionType.cas,
      frameInterpolationFallback: FrameInterpolationType.mitchell,
    );
    expect(customOverride.superResolution, SuperResolutionType.efficiency);
    expect(customOverride.interpolation, FrameInterpolationType.catmullRom);

    final disabledAll = manager.resolve(
      media: const EnhanceMediaMetadata(isLive: false, pgcType: 1),
      enableSuperResolution: false,
      enableFrameInterpolation: false,
      superResolutionZoneMap: const {'bangumi': SuperResolutionType.quality},
      frameInterpolationZoneMap: const {
        'bangumi': FrameInterpolationType.mitchell,
      },
      superResolutionFallback: SuperResolutionType.fsrcnnx,
      frameInterpolationFallback: FrameInterpolationType.linear,
    );
    expect(disabledAll.superResolution, SuperResolutionType.disable);
    expect(disabledAll.interpolation, FrameInterpolationType.disable);
  });

  test('defers pending live metadata instead of hitting VOD fallback', () {
    final pendingLive = manager.resolve(
      media: const EnhanceMediaMetadata(isLive: true),
      enableSuperResolution: true,
      enableFrameInterpolation: true,
      superResolutionZoneMap: const {},
      frameInterpolationZoneMap: const {},
      superResolutionFallback: SuperResolutionType.fsrcnnx,
      frameInterpolationFallback: FrameInterpolationType.oversample,
    );
    expect(pendingLive.superResolution, SuperResolutionType.disable);
    expect(pendingLive.interpolation, FrameInterpolationType.disable);
  });

  test('resolves and formats display refresh rate for target fps', () {
    expect(
      PlayerEnhanceMixin.resolveTargetFps(
        manualTargetFps: 0,
        displayRefreshRates: [60.0, 144.0],
        isLinuxOverride: false,
      ),
      144.0,
    );
    expect(
      PlayerEnhanceMixin.resolveTargetFps(
        manualTargetFps: 0,
        displayRefreshRates: [60.0, 200.0],
        isLinuxOverride: true,
      ),
      60.0,
    );
    expect(
      PlayerEnhanceMixin.resolveTargetFps(
        manualTargetFps: 0,
        displayRefreshRates: [50.0],
        isLinuxOverride: true,
      ),
      50.0,
    );
    expect(
      PlayerEnhanceMixin.resolveTargetFps(
        manualTargetFps: 90.0,
        displayRefreshRates: [144.0],
        isLinuxOverride: true,
      ),
      90.0,
    );
    expect(PlayerEnhanceMixin.formatTargetFps(120.0), '120');
    expect(PlayerEnhanceMixin.formatTargetFps(59.94), '59.94');
    expect(PlayerEnhanceMixin.formatTargetFps(0.0), '0');
    expect(
      PlayerEnhanceMixin.supportsFrameInterpolation(isAndroidOverride: false),
      isTrue,
    );
    expect(
      PlayerEnhanceMixin.supportsFrameInterpolation(isAndroidOverride: true),
      isFalse,
    );
    expect(PlayerEnhanceMixin.resolveSourceShortEdge(3840, 2160), 2160);
    expect(PlayerEnhanceMixin.resolveSourceShortEdge(1080, 1920), 1080);
    expect(PlayerEnhanceMixin.resolveSourceShortEdge(0, 1080), isNull);
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 1920,
        sourceHeight: 1080,
        maxShortEdgeOverride: 1200,
      ),
      isFalse,
    );
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 2560,
        sourceHeight: 1440,
        maxShortEdgeOverride: 1200,
      ),
      isTrue,
    );
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 3840,
        sourceHeight: 2160,
        maxShortEdgeOverride: 1600,
      ),
      isTrue,
    );
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 3840,
        sourceHeight: 2160,
        maxShortEdgeOverride: 0,
      ),
      isFalse,
    );
    // 自适应屏幕：1.5K 手机 (1280x2800) 放行 1080p，跳过 2K/4K
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 1920,
        sourceHeight: 1080,
        maxShortEdgeOverride: PlayerEnhanceMixin.maxSourceEdgeScreenAdaptive,
        displaySizes: const [ui.Size(1280, 2800)],
      ),
      isFalse,
    );
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 2560,
        sourceHeight: 1440,
        maxShortEdgeOverride: PlayerEnhanceMixin.maxSourceEdgeScreenAdaptive,
        displaySizes: const [ui.Size(1280, 2800)],
      ),
      isTrue,
    );
    // 自适应屏幕：2K 桌面 (2560x1440) 放行 1080p/2K 与 1088p 对齐视频，跳过 4K
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 1920,
        sourceHeight: 1088,
        maxShortEdgeOverride: PlayerEnhanceMixin.maxSourceEdgeScreenAdaptive,
        displaySizes: const [ui.Size(1920, 1080)],
      ),
      isFalse,
    );
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 2560,
        sourceHeight: 1440,
        maxShortEdgeOverride: PlayerEnhanceMixin.maxSourceEdgeScreenAdaptive,
        displaySizes: const [ui.Size(2560, 1440)],
      ),
      isFalse,
    );
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 3840,
        sourceHeight: 2160,
        maxShortEdgeOverride: PlayerEnhanceMixin.maxSourceEdgeScreenAdaptive,
        displaySizes: const [ui.Size(2560, 1440)],
      ),
      isTrue,
    );
    // 自适应屏幕：4K 桌面 (3840x2160) 放行 4K
    expect(
      PlayerEnhanceMixin.shouldSkipSuperResolutionForResolution(
        sourceWidth: 3840,
        sourceHeight: 2160,
        maxShortEdgeOverride: PlayerEnhanceMixin.maxSourceEdgeScreenAdaptive,
        displaySizes: const [ui.Size(3840, 2160)],
      ),
      isFalse,
    );
    expect(
      PlayerEnhanceMixin.anime4kLiteShaders(isMobileOverride: true)
          .contains('Anime4K_Restore_CNN_S.glsl'),
      isFalse,
    );
    expect(
      PlayerEnhanceMixin.anime4kLiteShaders(isMobileOverride: false)
          .contains('Anime4K_Restore_CNN_S.glsl'),
      isTrue,
    );
  });
}
