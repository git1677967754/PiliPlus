import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/frame_interpolation_type.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/utils/player_enhance_mixin.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

const int kEnhanceAutoValue = -1;

Future<void> showSuperResolutionPickerDialog(
  BuildContext context,
  PlPlayerController controller,
) async {
  final manual = controller.manualSuperResolution.value;
  final autoVal = controller.autoResolvedSuperResolution.value;
  final skipped = controller.superResolutionSkippedByResolution.value;
  final category = controller.enhanceCategoryLabel.value;
  final current = manual?.index ?? kEnhanceAutoValue;
  final autoLabel = skipped
      ? '自动（高分已跳过，原：${autoVal.label}）'
      : '自动（${autoVal.label}）';

  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '超分辨率（$category）',
      value: current,
      values: [
        (kEnhanceAutoValue, autoLabel),
        for (final item in SuperResolutionType.values) (item.index, item.label),
      ],
    ),
  );
  if (res == null) return;
  if (res == kEnhanceAutoValue) {
    await controller.resetSuperResolutionToAuto();
  } else {
    await controller.setShader(SuperResolutionType.values[res]);
  }
}

Future<void> showInterpolationPickerDialog(
  BuildContext context,
  PlPlayerController controller,
) async {
  if (!PlayerEnhanceMixin.supportsFrameInterpolation()) {
    SmartDialog.showToast('Android 端暂不支持原生平滑插帧');
    return;
  }
  final manual = controller.manualInterpolation.value;
  final autoVal = controller.autoResolvedInterpolation.value;
  final category = controller.enhanceCategoryLabel.value;
  final current = manual?.index ?? kEnhanceAutoValue;

  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '平滑插帧（$category）',
      value: current,
      values: [
        (kEnhanceAutoValue, '自动（${autoVal.label}）'),
        for (final item in FrameInterpolationType.values)
          (item.index, item.label),
      ],
    ),
  );
  if (res == null) return;
  if (res == kEnhanceAutoValue) {
    await controller.setInterpolation(null);
  } else {
    await controller.setInterpolation(FrameInterpolationType.values[res]);
  }
}

List<PopupMenuEntry<int>> buildSuperResolutionPopupItems(
  PlPlayerController controller, {
  TextStyle? textStyle,
  EdgeInsets? padding,
}) {
  final autoVal = controller.autoResolvedSuperResolution.value;
  final skipped = controller.superResolutionSkippedByResolution.value;
  return [
    PopupMenuItem<int>(
      height: 35,
      padding: padding,
      value: kEnhanceAutoValue,
      onTap: controller.resetSuperResolutionToAuto,
      child: Text(
        skipped ? '自动 (高分跳过，原:${autoVal.label})' : '自动 (${autoVal.label})',
        style: textStyle,
      ),
    ),
    for (final item in SuperResolutionType.values)
      PopupMenuItem<int>(
        height: 35,
        padding: padding,
        value: item.index,
        onTap: () => controller.setShader(item),
        child: Text(item.label, style: textStyle),
      ),
  ];
}
