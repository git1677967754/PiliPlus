import 'dart:io';

import 'package:PiliPlus/models/common/enum_with_label.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/frame_interpolation_type.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/plugin/pl_player/utils/enhance_rule_manager.dart';
import 'package:PiliPlus/plugin/pl_player/utils/player_enhance_mixin.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class EnhanceSettingsCard<T extends EnumWithLabel> extends StatefulWidget {
  const EnhanceSettingsCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.enableKey,
    required this.zoneMapKey,
    required this.fallbackKey,
    required this.values,
    required this.readEnabled,
    required this.readZoneMap,
    required this.readFallback,
    required this.defaultFallback,
    required this.categoryDefaultSelector,
    this.showTargetFps = false,
    this.showMaxSourceResolution = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String enableKey;
  final String zoneMapKey;
  final String fallbackKey;
  final List<T> values;
  final bool Function() readEnabled;
  final Map<String, T> Function() readZoneMap;
  final T Function() readFallback;
  final T defaultFallback;
  final T Function(EnhanceRuleCategory category) categoryDefaultSelector;
  final bool showTargetFps;
  final bool showMaxSourceResolution;

  @override
  State<EnhanceSettingsCard<T>> createState() => _EnhanceSettingsCardState<T>();
}

class _EnhanceSettingsCardState<T extends EnumWithLabel>
    extends State<EnhanceSettingsCard<T>> {
  final _ruleManager = EnhanceRuleManager.instance;

  @override
  void initState() {
    super.initState();
    if (!_ruleManager.isLoaded) {
      _ruleManager.ensureLoaded().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _setEnabled(bool val) async {
    await GStorage.setting.put(widget.enableKey, val);
    if (mounted) setState(() {});
  }

  Future<void> _pickCategoryValue(
    EnhanceRuleCategory category,
    Map<String, T> zoneMap,
  ) async {
    final defaultVal = widget.categoryDefaultSelector(category);
    final current = zoneMap[category.id] ?? defaultVal;
    final res = await showDialog<T>(
      context: context,
      builder: (context) => SelectDialog<T>(
        title: '${category.label}（默认: ${defaultVal.label}）',
        value: current,
        values: widget.values
            .map(
              (e) => (
                e,
                e == defaultVal ? '${e.label}（默认）' : e.label,
              ),
            )
            .toList(),
      ),
    );
    if (res == null) return;
    final updated = Map<String, String>.fromEntries(
      zoneMap.entries.map((e) => MapEntry(e.key, e.value.name)),
    );
    if (res == defaultVal) {
      updated.remove(category.id);
    } else {
      updated[category.id] = res.name;
    }
    await GStorage.setting.put(widget.zoneMapKey, updated);
    if (mounted) setState(() {});
  }

  Future<void> _pickFallback(T current) async {
    final res = await showDialog<T>(
      context: context,
      builder: (context) => SelectDialog<T>(
        title: '全局兜底（未命中分区时）',
        value: current,
        values: widget.values
            .map(
              (e) => (
                e,
                e == widget.defaultFallback ? '${e.label}（默认）' : e.label,
              ),
            )
            .toList(),
      ),
    );
    if (res == null) return;
    await GStorage.setting.put(widget.fallbackKey, res.name);
    if (mounted) setState(() {});
  }

  Future<void> _pickTargetFps() async {
    final current = Pref.interpolationTargetFps;
    final presets = <double>[0, 60, 90, 120, 144, 165, 240];
    if (current > 0 && !presets.contains(current)) {
      presets
        ..add(current)
        ..sort();
    }
    final res = await showDialog<double>(
      context: context,
      builder: (context) => SelectDialog<double>(
        title: '插帧目标帧率',
        value: current,
        values: [
          for (final fps in presets)
            (
              fps,
              fps <= 0
                  ? (Platform.isLinux
                        ? '自动（跟随刷新率，Linux 上限 60 fps）'
                        : '自动（跟随系统显示器刷新率）')
                  : '${_formatFps(fps)} fps',
            ),
          (-1.0, '自定义帧率'),
        ],
      ),
    );
    if (res == null || !mounted) return;
    if (res < 0) {
      var input = current > 0 ? _formatFps(current) : '';
      final custom = await showDialog<double>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('自定义目标帧率'),
          content: TextFormField(
            autofocus: true,
            initialValue: input,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              hintText: '输入大于 0 的帧率，0 表示自动',
              suffixText: 'fps',
            ),
            onChanged: (v) => input = v,
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                '取消',
                style: TextStyle(color: ColorScheme.of(context).outline),
              ),
            ),
            TextButton(
              onPressed: () {
                final parsed = double.tryParse(input.trim());
                if (parsed == null || parsed < 0 || parsed > 1000) {
                  SmartDialog.showToast('请输入 0 ~ 1000 的有效帧率');
                  return;
                }
                Get.back(result: parsed);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      );
      if (custom == null) return;
      await GStorage.setting.put(SettingBoxKey.interpolationTargetFps, custom);
    } else {
      await GStorage.setting.put(SettingBoxKey.interpolationTargetFps, res);
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickMaxSourceResolution() async {
    final current = Pref.superResolutionMaxSourceShortEdge;
    final bounds = PlayerEnhanceMixin.resolveCurrentDisplayBounds();
    final screenHint = bounds == null
        ? '自适应屏幕（超出当前显示器物理分辨率时跳过，推荐）'
        : '自适应屏幕（当前 ${bounds.longEdge}×${bounds.shortEdge}，推荐）';
    final options = <(int, String)>[
      (PlayerEnhanceMixin.maxSourceEdgeScreenAdaptive, screenHint),
      (1200, '跳过 2K / 4K（片源短边 > 1200px）'),
      (1600, '仅跳过 4K（片源短边 > 1600px）'),
      (PlayerEnhanceMixin.maxSourceEdgeUnlimited, '不限制（全分辨率开启）'),
    ];
    final res = await showDialog<int>(
      context: context,
      builder: (context) => SelectDialog<int>(
        title: '高分辨率自动跳过超分',
        value: current,
        values: options,
      ),
    );
    if (res == null) return;
    await GStorage.setting.put(
      SettingBoxKey.superResolutionMaxSourceShortEdge,
      res,
    );
    if (mounted) setState(() {});
  }

  static String _maxSourceResolutionLabel(int maxEdge) => switch (maxEdge) {
    < 0 => '自适应屏幕',
    0 => '不限制',
    1200 => '跳过 2K/4K',
    1600 => '仅跳过 4K',
    _ => '> ${maxEdge}px 跳过',
  };

  Future<void> _resetDefaults() async {
    await GStorage.setting.delete(widget.zoneMapKey);
    await GStorage.setting.delete(widget.fallbackKey);
    if (widget.showTargetFps) {
      await GStorage.setting.delete(SettingBoxKey.interpolationTargetFps);
    }
    if (widget.showMaxSourceResolution) {
      await GStorage.setting.delete(
        SettingBoxKey.superResolutionMaxSourceShortEdge,
      );
    }
    SmartDialog.showToast('已恢复默认分区与兜底配置');
    if (mounted) setState(() {});
  }

  Future<void> _reloadRules() async {
    await _ruleManager.reload();
    SmartDialog.showToast(
      _ruleManager.isUsingCustomFile ? '已重新加载自定义规则文件' : '已重新加载内置规则',
    );
    if (mounted) setState(() {});
  }

  static String _formatFps(double fps) {
    final rounded = fps.roundToDouble();
    if ((fps - rounded).abs() < 0.05) {
      return rounded.toInt().toString();
    }
    return fps.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = widget.readEnabled();
    final zoneMap = widget.readZoneMap();
    final fallback = widget.readFallback();
    final categories = _ruleManager.categories;
    final targetFps = widget.showTargetFps ? Pref.interpolationTargetFps : 0.0;
    final maxSourceEdge = widget.showMaxSourceResolution
        ? Pref.superResolutionMaxSourceShortEdge
        : 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: Icon(widget.icon),
          title: Text(widget.title, style: theme.textTheme.titleMedium),
          subtitle: Text(
            '${enabled ? "已开启 · 按分区自动匹配" : "已关闭"}\n${widget.subtitle}',
            style: theme.textTheme.labelMedium!.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          trailing: Transform.scale(
            scale: 0.8,
            alignment: Alignment.centerRight,
            child: Switch(
              value: enabled,
              onChanged: _setEnabled,
            ),
          ),
          onTap: () => _setEnabled(!enabled),
        ),
        ExpansionTile(
          initiallyExpanded: false,
          tilePadding: const EdgeInsets.only(left: 56, right: 20),
          childrenPadding: const EdgeInsets.only(
            left: 56,
            right: 16,
            bottom: 8,
          ),
          title: Text(
            '分区策略与兜底配置',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          subtitle: Text(
            '兜底：${fallback.label}'
            '${widget.showMaxSourceResolution ? ' · 高分策略：${_maxSourceResolutionLabel(maxSourceEdge)}' : ''}'
            '${widget.showTargetFps ? ' · 目标帧率：${targetFps <= 0 ? "自动" : "${_formatFps(targetFps)} fps"}' : ''}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          children: [
            if (widget.showMaxSourceResolution)
              ListTile(
                dense: true,
                title: const Text('高分辨率自动跳过'),
                subtitle: Text(() {
                  if (maxSourceEdge < 0) {
                    final bounds =
                        PlayerEnhanceMixin.resolveCurrentDisplayBounds();
                    return bounds == null
                        ? '当前：自适应屏幕（超出当前显示器物理分辨率时跳过）'
                        : '当前：自适应屏幕（${bounds.longEdge}×${bounds.shortEdge}，超出即跳过）';
                  }
                  if (maxSourceEdge == 0) {
                    return '当前：不限制（所有分辨率均按规则开启）';
                  }
                  return '当前：${_maxSourceResolutionLabel(maxSourceEdge)}（短边 > ${maxSourceEdge}px 自动关闭，防发热）';
                }()),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: _pickMaxSourceResolution,
              ),
            if (widget.showTargetFps)
              ListTile(
                dense: true,
                title: const Text('目标帧率'),
                subtitle: Text(
                  targetFps <= 0
                      ? (Platform.isLinux
                            ? '当前：自动（Linux Flutter 合成上限 60 fps）'
                            : '当前：自动（跟随显示器刷新率）')
                      : '当前：${_formatFps(targetFps)} fps',
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: _pickTargetFps,
              ),
            for (final category in categories)
              ListTile(
                dense: true,
                title: Text(category.label),
                subtitle: Text(
                  zoneMap.containsKey(category.id)
                      ? '自定义：${zoneMap[category.id]!.label}'
                      : '默认：${widget.categoryDefaultSelector(category).label}',
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => _pickCategoryValue(category, zoneMap),
              ),
            ListTile(
              dense: true,
              title: const Text('全局兜底（未命中分区）'),
              subtitle: Text(
                fallback == widget.defaultFallback
                    ? '默认：${fallback.label}'
                    : '自定义：${fallback.label}',
              ),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () => _pickFallback(fallback),
            ),
            ListTile(
              dense: true,
              title: Text(
                _ruleManager.isUsingCustomFile
                    ? '规则文件：自定义覆写生效中'
                    : '规则文件：内置默认规则',
              ),
              subtitle: Text(
                '覆写路径：${EnhanceRuleManager.customRulesFilePath}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Wrap(
                spacing: 4,
                children: [
                  TextButton(
                    onPressed: _reloadRules,
                    child: const Text('重载'),
                  ),
                  TextButton(
                    onPressed: _resetDefaults,
                    child: const Text('重置'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Widget buildSuperResolutionSettingsCard() =>
    EnhanceSettingsCard<SuperResolutionType>(
      title: '智能超分辨率',
      subtitle: PlatformUtils.isMobile
          ? '按分区自动选择超分；移动端效率档单层轻量化并默认自适应屏幕跳过高分源'
          : '按分区自动选择超分；默认自适应屏幕跳过超分辨率片源（可调为固定阈值或不限制）',
      icon: Icons.stay_current_landscape_outlined,
      enableKey: SettingBoxKey.enableSuperResolution,
      zoneMapKey: SettingBoxKey.superResolutionZoneMap,
      fallbackKey: SettingBoxKey.superResolutionFallback,
      values: SuperResolutionType.values,
      readEnabled: () => Pref.enableSuperResolution,
      readZoneMap: () => Pref.superResolutionZoneMap,
      readFallback: () => Pref.superResolutionFallback,
      defaultFallback: SuperResolutionType.disable,
      categoryDefaultSelector: (c) => c.defaultSuperResolution,
      showMaxSourceResolution: true,
    );

Widget buildFrameInterpolationSettingsCard() =>
    EnhanceSettingsCard<FrameInterpolationType>(
      title: '原生平滑插帧',
      subtitle: '开启后按分区自动设置 mpv interpolation/tscale；关闭时回退原视频同步设置',
      icon: Icons.slow_motion_video_outlined,
      enableKey: SettingBoxKey.enableFrameInterpolation,
      zoneMapKey: SettingBoxKey.frameInterpolationZoneMap,
      fallbackKey: SettingBoxKey.frameInterpolationFallback,
      values: FrameInterpolationType.values,
      readEnabled: () => Pref.enableFrameInterpolation,
      readZoneMap: () => Pref.frameInterpolationZoneMap,
      readFallback: () => Pref.frameInterpolationFallback,
      defaultFallback: FrameInterpolationType.oversample,
      categoryDefaultSelector: (c) => c.defaultInterpolation,
      showTargetFps: true,
    );
