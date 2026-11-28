import 'package:PiliPlus/models/common/enum_with_label.dart';

/// mpv `--tscale` temporal interpolation presets.
enum FrameInterpolationType with EnumWithLabel {
  disable('关闭', tscale: null),
  oversample('锐利通用 (oversample)', tscale: 'oversample'),
  linear('均衡混合 (linear)', tscale: 'linear'),
  catmullRom('过渡兼顾 (catmull_rom)', tscale: 'catmull_rom'),
  mitchell('柔滑电影 (mitchell)', tscale: 'mitchell'),
  ;

  @override
  final String label;
  final String? tscale;

  const FrameInterpolationType(this.label, {required this.tscale});

  static FrameInterpolationType? tryFromName(String? name) {
    if (name == null) return null;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}
