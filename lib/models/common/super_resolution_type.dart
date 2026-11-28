import 'package:PiliPlus/models/common/enum_with_label.dart';

enum SuperResolutionType with EnumWithLabel {
  disable('关闭'),
  efficiency('Anime4K 效率'),
  quality('Anime4K 画质'),
  fsrcnnx('通用超分 (FSRCNNX)'),
  cas('轻量锐化 (CAS)'),
  ;

  @override
  final String label;
  const SuperResolutionType(this.label);

  static SuperResolutionType? tryFromName(String? name) {
    if (name == null) return null;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}
