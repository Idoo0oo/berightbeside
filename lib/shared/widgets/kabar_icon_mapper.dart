import 'package:material_ui/material_ui.dart';

class PresetIconOption {
  const PresetIconOption({
    required this.key,
    required this.label,
    required this.icon,
    required this.pushEmoji,
  });

  final String key;
  final String label;
  final IconData icon;
  final String pushEmoji;
}

class KabarIconMapper {
  const KabarIconMapper._();

  static const List<PresetIconOption> curatedOptions = [
    PresetIconOption(
      key: 'wave',
      label: 'Sapa',
      icon: Icons.waving_hand_rounded,
      pushEmoji: '👋',
    ),
    PresetIconOption(
      key: 'food',
      label: 'Makan',
      icon: Icons.ramen_dining_rounded,
      pushEmoji: '🍜',
    ),
    PresetIconOption(
      key: 'road',
      label: 'Jalan',
      icon: Icons.directions_car_rounded,
      pushEmoji: '🚗',
    ),
    PresetIconOption(
      key: 'tired',
      label: 'Lelah',
      icon: Icons.cloud_outlined,
      pushEmoji: '😮‍💨',
    ),
    PresetIconOption(
      key: 'heart',
      label: 'Sayang',
      icon: Icons.favorite_rounded,
      pushEmoji: '❤️',
    ),
    PresetIconOption(
      key: 'code',
      label: 'Fokus',
      icon: Icons.code_rounded,
      pushEmoji: '💻',
    ),
    PresetIconOption(
      key: 'work',
      label: 'Kerja',
      icon: Icons.work_outline_rounded,
      pushEmoji: '💼',
    ),
    PresetIconOption(
      key: 'coffee',
      label: 'Nongkrong',
      icon: Icons.local_cafe_rounded,
      pushEmoji: '☕',
    ),
    PresetIconOption(
      key: 'game',
      label: 'Main',
      icon: Icons.sports_esports_rounded,
      pushEmoji: '🎮',
    ),
    PresetIconOption(
      key: 'rest',
      label: 'Istirahat',
      icon: Icons.bedtime_rounded,
      pushEmoji: '😴',
    ),
    PresetIconOption(
      key: 'reply',
      label: 'Balas',
      icon: Icons.chat_bubble_outline_rounded,
      pushEmoji: '💬',
    ),
    PresetIconOption(
      key: 'spark',
      label: 'Momen',
      icon: Icons.auto_awesome_rounded,
      pushEmoji: '✨',
    ),
    PresetIconOption(
      key: 'camera',
      label: 'Foto',
      icon: Icons.photo_camera_rounded,
      pushEmoji: '📸',
    ),
  ];

  static final RegExp _emojiStripper = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]',
    unicode: true,
  );

  /// Strips raw OS emoji characters so UI text remains clean typography.
  static String cleanUiText(String raw) {
    return raw.replaceAll(_emojiStripper, '').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Resolves either a semantic icon key ('wave') or a legacy emoji ('👋') to a crisp rounded icon.
  static IconData iconFor(String? keyOrEmoji) {
    final normalized = (keyOrEmoji ?? '').trim().toLowerCase();
    for (final opt in curatedOptions) {
      if (opt.key == normalized || opt.pushEmoji == (keyOrEmoji ?? '').trim()) {
        return opt.icon;
      }
    }
    if (normalized.contains('🤍') || normalized.contains('🫶') || normalized.contains('need')) {
      return Icons.favorite_border_rounded;
    }
    if (normalized.contains('👍') || normalized.contains('ok')) {
      return Icons.thumb_up_alt_rounded;
    }
    if (normalized.contains('💪') || normalized.contains('cheer')) {
      return Icons.bolt_rounded;
    }
    if (normalized.contains('⏳') || normalized.contains('extend')) {
      return Icons.schedule_rounded;
    }
    return Icons.auto_awesome_rounded;
  }

  /// Converts an icon key back into a friendly emoji ONLY for OS push notification payloads.
  static String pushEmojiFor(String? keyOrEmoji) {
    final raw = (keyOrEmoji ?? '').trim();
    if (raw.isEmpty) return '✨';
    for (final opt in curatedOptions) {
      if (opt.key == raw.toLowerCase()) {
        return opt.pushEmoji;
      }
    }
    // If already an emoji string (legacy preset), preserve it for push notifications
    if (_emojiStripper.hasMatch(raw)) {
      return raw;
    }
    return '✨';
  }
}
