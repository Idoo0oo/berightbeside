import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';

class PolaroidPhoto {
  const PolaroidPhoto({
    required this.id,
    required this.coupleId,
    required this.senderUid,
    required this.senderName,
    required this.caption,
    required this.format,
    required this.createdAt,
  });

  final String id;
  final String coupleId;
  final String senderUid;
  final String senderName;
  final String caption;
  final String format;
  final DateTime createdAt;

  bool isRecentWithin24h(DateTime now) {
    final diff = now.difference(createdAt);
    // Allow minor clock skew / stale 60s Home timer so new Polaroids appear immediately
    return diff > const Duration(minutes: -10) &&
        diff < const Duration(hours: 24);
  }

  String formattedStamp(DateTime now) {
    final h = createdAt.hour.toString().padLeft(2, '0');
    final m = createdAt.minute.toString().padLeft(2, '0');
    final clock = '$h:$m';

    final sameDay = createdAt.year == now.year &&
        createdAt.month == now.month &&
        createdAt.day == now.day;
    if (sameDay) return clock;

    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final isYesterday = createdAt.year == yesterday.year &&
        createdAt.month == yesterday.month &&
        createdAt.day == yesterday.day;
    if (isYesterday) return 'Kemarin · $clock';

    return '${createdAt.day}/${createdAt.month} · $clock';
  }

  factory PolaroidPhoto.fromMap({
    required String id,
    required String coupleId,
    required Map<String, dynamic> map,
  }) {
    final rawCreated = map['createdAt'];
    DateTime createdAt;
    if (rawCreated is Timestamp) {
      createdAt = rawCreated.toDate();
    } else if (rawCreated is String) {
      createdAt = DateTime.tryParse(rawCreated) ?? DateTime.now();
    } else {
      createdAt = DateTime.now();
    }

    final rawName = (map['senderName'] as String?)?.trim() ?? '';
    final rawCaption = (map['caption'] as String?)?.trim() ?? '';

    return PolaroidPhoto(
      id: id,
      coupleId: coupleId,
      senderUid: (map['senderUid'] as String?)?.trim() ?? '',
      senderName: rawName.isEmpty ? 'Pasangan' : KabarIconMapper.cleanUiText(rawName),
      caption: KabarIconMapper.cleanUiText(rawCaption),
      format: (map['format'] as String?) == 'webp' ? 'webp' : 'jpg',
      createdAt: createdAt,
    );
  }
}
