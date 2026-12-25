import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/features/photos/data/android_widget_sync.dart';
import 'package:kabar/features/photos/data/photo_repository.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:material_ui/material_ui.dart';
import 'app.dart';
import 'firebase_options.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kIsWeb) return;
  if (message.data['type'] != 'photo') return;

  final coupleId = (message.data['coupleId'] ?? '').toString().trim();
  final photoId = (message.data['photoId'] ?? '').toString().trim();
  if (coupleId.isEmpty || photoId.isEmpty) return;

  try {
    WidgetsFlutterBinding.ensureInitialized();
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }

    final repo = PhotoRepository();
    try {
      final bytes = await repo.fetchPhotoBytes(
        coupleId: coupleId,
        photoId: photoId,
      );
      if (bytes == null || bytes.isEmpty) return;
      final photo = PolaroidPhoto.fromMap(
        id: photoId,
        coupleId: coupleId,
        map: {
          'senderUid': message.data['senderUid'] ?? '',
          'senderName': message.data['senderName'] ?? 'Pasangan',
          'caption': message.data['caption'] ?? '',
          'format': 'jpg',
          'createdAt': message.data['createdAtIso'] ?? '',
        },
      );
      await syncPhotoToAndroidWidget(photo: photo, jpegBytes: bytes);
    } finally {
      repo.dispose();
    }
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Background widget photo sync skipped: $e');
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (Firebase.apps.isNotEmpty) {
      try {
        // Enables fast local cache hydration on repeat opens (both Mobile & Web PWA)
        FirebaseFirestore.instance.settings = const Settings(
          persistenceEnabled: true,
        );
      } catch (_) {
        // Safely ignored in restricted browser contexts (e.g. Safari Private Mode)
      }
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      }
    }
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Firebase.initializeApp failed: $e');
    }
  }
  runApp(const ProviderScope(child: KabarApp()));
}
