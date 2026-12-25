import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/config/app_release_info.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/core/utils/app_diagnostic_log.dart';
import 'package:kabar/core/utils/boot_metrics.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/features/auth/presentation/auth_screen.dart';
import 'package:kabar/features/home/data/couple_sync_repository.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/features/home/presentation/main_tab_shell.dart';
import 'package:kabar/features/home/presentation/widgets/quick_extend_sheet.dart';
import 'package:kabar/features/onboarding/presentation/notification_setup_screen.dart';
import 'package:kabar/features/onboarding/presentation/welcome_tour_screen.dart';
import 'package:kabar/features/pairing/presentation/pairing_screen.dart';
import 'package:kabar/features/photos/data/android_widget_sync.dart';
import 'package:kabar/features/photos/data/photo_repository.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/features/photos/presentation/polaroid_viewer_sheet.dart';
import 'package:kabar/features/settings/data/app_update_repository.dart';
import 'package:kabar/features/settings/presentation/update_changelog_sheet.dart';
import 'package:kabar/features/validation/presentation/validation_gate_screen.dart';
import 'package:kabar/shared/providers/theme_mode_provider.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _welcomeSeenKey = 'brb_welcome_seen_v1';
const String _notifStepSkippedKey = 'brb_notif_step_skipped_v1';

class KabarApp extends ConsumerWidget {
  const KabarApp({super.key, this.startInHome = false});

  final bool startInHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'brb! — BeRightBeside',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: KabarTheme.light(),
      darkTheme: KabarTheme.dark(),
      home: _KabarRootShell(startInHome: startInHome),
    );
  }
}

class _KabarRootShell extends ConsumerStatefulWidget {
  const _KabarRootShell({required this.startInHome});

  final bool startInHome;

  @override
  ConsumerState<_KabarRootShell> createState() => _KabarRootShellState();
}

class _KabarRootShellState extends ConsumerState<_KabarRootShell>
    with WidgetsBindingObserver {
  bool _showValidationGate = false;
  bool _previewHomeMode = false;
  bool _extendSheetOpened = false;
  bool _pendingExtendDeepLink = false;
  bool _pendingPhotoDeepLink = false;
  bool _pendingUpdateDeepLink = false;
  PolaroidPhoto? _pendingPhotoFromPush;
  bool _isDeepLinkSheetOpen = false;
  bool _homeIsReady = false;
  bool _prefsLoaded = false;
  bool _welcomeSeen = false;
  bool _notifStepSkipped = false;
  String? _syncedUserUid;
  String? _initialWebVersion;
  bool _updatePromptShown = false;
  bool _autoUpdateCheckScheduled = false;
  String _lastObservedDateKey = CoupleSyncRepository.todayDateKey();
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMsgSub;
  StreamSubscription<RemoteMessage>? _openedAppMsgSub;
  StreamSubscription<Uri?>? _widgetClickSub;
  void Function()? _disposeSwActionListener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _previewHomeMode = widget.startInHome;
    if (Firebase.apps.isEmpty && !widget.startInHome) {
      _showValidationGate = true;
    }
    _disposeSwActionListener = listenServiceWorkerActions((action) {
      AppDiagnosticLog.instance.record('PUSH', 'SW action diterima: $action');
      if (action == 'extend') {
        _triggerExtendSheet();
      } else if (action == 'photo') {
        _triggerLatestPhotoViewer();
      } else if (action == 'update') {
        _triggerUpdateSheet();
      }
    });
    _widgetClickSub = listenAndroidWidgetClicks((uri) {
      if (uri != null) {
        _triggerLatestPhotoViewer();
      }
    });
    unawaited(
      checkInitialAndroidWidgetUri().then((uri) {
        if (mounted && uri != null) {
          _triggerLatestPhotoViewer();
        }
      }),
    );
    _loadOnboardingFlags();
    _attachMessagingListeners();
    unawaited(_captureInitialWebVersion());
  }

  String? _extractVersionFromWebJson(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return null;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map && decoded['version'] != null) {
        return decoded['version'].toString().trim();
      }
    } catch (_) {}
    return null;
  }

  Future<void> _captureInitialWebVersion() async {
    if (!kIsWeb) return;
    _initialWebVersion = await fetchDeployedWebVersion();
    final deployedSemVer = _extractVersionFromWebJson(_initialWebVersion);
    if (deployedSemVer != null &&
        AppReleaseInfo.isNewerVersion(
          deployedSemVer,
          AppReleaseInfo.currentVersion,
        )) {
      AppDiagnosticLog.instance.record(
        'UPDATE',
        'PWA bundle lama terdeteksi: server=$deployedSemVer, lokal=${AppReleaseInfo.currentVersion}',
      );
      if (_homeIsReady && !_updatePromptShown) {
        _updatePromptShown = true;
        _openUpdateSheetModal(forceWebReloadAvailable: true, isAutoPrompt: true);
      }
    }
  }

  Future<void> _checkWebPwaUpdate() async {
    if (!kIsWeb || _updatePromptShown) return;
    final latest = await fetchDeployedWebVersion();
    if (!mounted || latest == null) return;
    final deployedSemVer = _extractVersionFromWebJson(latest);
    final versionChanged =
        (_initialWebVersion != null && latest != _initialWebVersion) ||
        (deployedSemVer != null &&
            AppReleaseInfo.isNewerVersion(
              deployedSemVer,
              AppReleaseInfo.currentVersion,
            ));
    if (!versionChanged) return;
    _updatePromptShown = true;
    AppDiagnosticLog.instance.record('UPDATE', 'Versi baru PWA tersedia.');
    _openUpdateSheetModal(forceWebReloadAvailable: true, isAutoPrompt: true);
  }

  Future<void> _loadOnboardingFlags() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _welcomeSeen = prefs.getBool(_welcomeSeenKey) ?? false;
        _notifStepSkipped = prefs.getBool(_notifStepSkippedKey) ?? false;
        _prefsLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _prefsLoaded = true);
    }
  }

  Future<void> _markWelcomeSeen() async {
    setState(() => _welcomeSeen = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_welcomeSeenKey, true);
    } catch (_) {}
  }

  Future<void> _markNotifStepSkipped() async {
    setState(() => _notifStepSkipped = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_notifStepSkippedKey, true);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final currentDateKey = CoupleSyncRepository.todayDateKey();
      if (currentDateKey != _lastObservedDateKey) {
        _lastObservedDateKey = currentDateKey;
        ref.invalidate(todayEventsProvider);
      }
      unawaited(_checkWebPwaUpdate());
    }
  }

  void _attachMessagingListeners() {
    if (Firebase.apps.isEmpty) return;

    // ignore: deprecated_member_use
    _tokenRefreshSub = FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      AppDiagnosticLog.instance.record('PUSH', 'FCM token diperbarui.');
      final uid = ref.read(authRepositoryProvider).currentUser?.uid;
      if (uid != null && token.isNotEmpty) {
        unawaited(
          ref.read(authRepositoryProvider).saveDeviceToken(uid: uid, token: token),
        );
      }
    });

    _foregroundMsgSub = FirebaseMessaging.onMessage.listen((message) {
      if (!mounted) return;
      final action = (message.data['action'] ?? 'home').toString();
      AppDiagnosticLog.instance.record('PUSH', 'Push masuk foreground (action=$action).');
      if (action == 'update') {
        _openUpdateSheetModal(
          forceWebReloadAvailable: kIsWeb,
          isAutoPrompt: true,
        );
        return;
      }
      final title = message.notification?.title ?? message.data['title'] ?? 'brb!';
      final body = message.notification?.body ?? message.data['body'] ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$title${body.isNotEmpty ? ' · $body' : ''}')),
      );
    });

    // Android background notification tap deep-link
    _openedAppMsgSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final action = message.data['action'];
      if (action == 'extend') {
        _triggerExtendSheet();
      } else if (action == 'photo') {
        _triggerLatestPhotoViewer(
          directPhoto: _parsePhotoFromMessage(message),
        );
      } else if (action == 'update') {
        _triggerUpdateSheet();
      }
    });

    // Android terminated (cold-start) notification tap deep-link
    unawaited(
      FirebaseMessaging.instance.getInitialMessage().then((message) {
        if (!mounted || message == null) return;
        final action = message.data['action'];
        if (action == 'extend') {
          _triggerExtendSheet();
        } else if (action == 'photo') {
          _triggerLatestPhotoViewer(
            directPhoto: _parsePhotoFromMessage(message),
          );
        } else if (action == 'update') {
          _triggerUpdateSheet();
        }
      }),
    );
  }

  PolaroidPhoto? _parsePhotoFromMessage(RemoteMessage message) {
    final coupleId = (message.data['coupleId'] ?? '').toString().trim();
    final photoId = (message.data['photoId'] ?? '').toString().trim();
    if (coupleId.isEmpty || photoId.isEmpty) return null;
    return PolaroidPhoto.fromMap(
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
  }

  void _triggerExtendSheet() {
    if (!_homeIsReady) {
      _pendingExtendDeepLink = true;
      return;
    }
    _openExtendSheetModal();
  }

  void _triggerLatestPhotoViewer({PolaroidPhoto? directPhoto}) {
    if (!_homeIsReady) {
      _pendingPhotoDeepLink = true;
      if (directPhoto != null) {
        _pendingPhotoFromPush = directPhoto;
      }
      return;
    }
    _openLatestPhotoViewerModal(directPhoto: directPhoto);
  }

  void _triggerUpdateSheet() {
    if (!_homeIsReady) {
      _pendingUpdateDeepLink = true;
      return;
    }
    _openUpdateSheetModal(
      forceWebReloadAvailable: kIsWeb,
      isAutoPrompt: true,
    );
  }

  void _openUpdateSheetModal({
    AppReleaseSnapshot? snapshot,
    bool forceWebReloadAvailable = false,
    bool isAutoPrompt = false,
  }) {
    if (_isDeepLinkSheetOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isDeepLinkSheetOpen) return;
      _isDeepLinkSheetOpen = true;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => UpdateChangelogSheet(
          initialSnapshot: snapshot,
          isAutoPrompt: isAutoPrompt,
          forceWebReloadAvailable: forceWebReloadAvailable,
        ),
      ).whenComplete(() {
        _isDeepLinkSheetOpen = false;
      });
    });
  }

  Future<void> _runAutoUpdateCheck() async {
    if (_autoUpdateCheckScheduled) return;
    _autoUpdateCheckScheduled = true;
    final snapshot =
        await ref.read(appUpdateRepositoryProvider).checkForAutoPrompt();
    if (!mounted || snapshot == null || _updatePromptShown) return;
    _updatePromptShown = true;
    _openUpdateSheetModal(snapshot: snapshot, isAutoPrompt: true);
  }

  void _openExtendSheetModal() {
    if (_isDeepLinkSheetOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isDeepLinkSheetOpen) return;
      _isDeepLinkSheetOpen = true;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const QuickExtendSheet(),
      ).whenComplete(() {
        _isDeepLinkSheetOpen = false;
      });
    });
  }

  void _openLatestPhotoViewerModal({PolaroidPhoto? directPhoto}) {
    if (_isDeepLinkSheetOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isDeepLinkSheetOpen) return;
      final latest = directPhoto ?? ref.read(homeControllerProvider).latestPhoto;
      if (latest == null) return;
      _isDeepLinkSheetOpen = true;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => PolaroidViewerSheet(
          photos: [latest],
          myUid: _syncedUserUid ?? '',
        ),
      ).whenComplete(() {
        _isDeepLinkSheetOpen = false;
      });
    });
  }

  void _onReadyHome() {
    _homeIsReady = true;
    AppDiagnosticLog.instance.record('APP', 'Masuk ruang utama.');
    unawaited(ref.read(coupleSyncRepositoryProvider).prewarmWorker());
    if (_pendingExtendDeepLink) {
      _pendingExtendDeepLink = false;
      _openExtendSheetModal();
      return;
    }
    if (_pendingPhotoDeepLink) {
      _pendingPhotoDeepLink = false;
      final direct = _pendingPhotoFromPush;
      _pendingPhotoFromPush = null;
      _openLatestPhotoViewerModal(directPhoto: direct);
      return;
    }
    if (_pendingUpdateDeepLink) {
      _pendingUpdateDeepLink = false;
      _openUpdateSheetModal(
        forceWebReloadAvailable: kIsWeb,
        isAutoPrompt: true,
      );
      return;
    }
    if (!_extendSheetOpened) {
      final env = detectBootEnvironment();
      if (env.initialAction == 'extend') {
        _extendSheetOpened = true;
        clearInitialActionFromUrl();
        _openExtendSheetModal();
        return;
      } else if (env.initialAction == 'photo') {
        _extendSheetOpened = true;
        clearInitialActionFromUrl();
        _openLatestPhotoViewerModal();
        return;
      } else if (env.initialAction == 'update') {
        _extendSheetOpened = true;
        clearInitialActionFromUrl();
        _openUpdateSheetModal(
          forceWebReloadAvailable: kIsWeb,
          isAutoPrompt: true,
        );
        return;
      }
    }
    unawaited(_runAutoUpdateCheck());
  }

  void _onLeaveHome() {
    _homeIsReady = false;
    _pendingExtendDeepLink = false;
    _pendingPhotoDeepLink = false;
    _pendingUpdateDeepLink = false;
    _pendingPhotoFromPush = null;
    ref.read(homeControllerProvider.notifier).bindLiveContext(null);
    ref.read(photoRepositoryProvider).clearMemoryCache();
    unawaited(clearAndroidWidgetPhoto());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeSwActionListener?.call();
    _tokenRefreshSub?.cancel();
    _foregroundMsgSub?.cancel();
    _openedAppMsgSub?.cancel();
    _widgetClickSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showValidationGate) {
      return ValidationGateScreen(
        onOpenHome: () => setState(() {
          _showValidationGate = false;
          if (Firebase.apps.isEmpty) {
            _previewHomeMode = true;
          }
        }),
      );
    }

    // Offline / unit-test preview mode when Firebase is not initialized
    if (Firebase.apps.isEmpty || _previewHomeMode) {
      return MainTabShell(
        onOpenValidationGate: () => setState(() => _showValidationGate = true),
      );
    }

    final authAsync = ref.watch(authStateProvider);
    return authAsync.when(
      loading: () => const _CozyLoadingScaffold(label: 'Bentar ya, lagi nyiapin...'),
      error: (_, _) => _CozyRetryScaffold(
        message: 'Belum bisa tersambung ke akunmu.',
        onRetry: () => ref.invalidate(authStateProvider),
      ),
      data: (user) {
        if (user == null) {
          if (_syncedUserUid != null) {
            _syncedUserUid = null;
            _homeIsReady = false;
            _pendingExtendDeepLink = false;
            _pendingPhotoDeepLink = false;
            _pendingPhotoFromPush = null;
            ref.read(photoRepositoryProvider).clearMemoryCache();
            unawaited(clearAndroidWidgetPhoto());
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ref.invalidate(homeControllerProvider);
            });
          } else {
            ref.read(homeControllerProvider.notifier).bindLiveContext(null);
          }

          if (!_prefsLoaded) {
            return const _CozyLoadingScaffold(label: 'Membuka brb!...');
          }
          if (!_welcomeSeen) {
            return WelcomeTourScreen(onFinish: _markWelcomeSeen);
          }
          return const AuthScreen();
        }

        // Ensure user document exists (covers Google Web redirect) & sync push token silently
        if (_syncedUserUid != user.uid) {
          _syncedUserUid = user.uid;
          final authRepo = ref.read(authRepositoryProvider);
          unawaited(
            authRepo.ensureUserDocument(user).then((_) {
              return authRepo.registerPushTokenForCurrentUser(
                requestPermissionIfNeeded: false,
              );
            }).catchError((_) => null),
          );
        }

        return _AuthenticatedCoupleGate(
          key: ValueKey(user.uid),
          uid: user.uid,
          notifStepSkipped: _notifStepSkipped,
          onSkipNotifStep: _markNotifStepSkipped,
          onOpenValidationGate: () =>
              setState(() => _showValidationGate = true),
          onReadyHome: _onReadyHome,
          onLeaveHome: _onLeaveHome,
        );
      },
    );
  }
}

class _AuthenticatedCoupleGate extends ConsumerStatefulWidget {
  const _AuthenticatedCoupleGate({
    super.key,
    required this.uid,
    required this.notifStepSkipped,
    required this.onSkipNotifStep,
    required this.onOpenValidationGate,
    required this.onReadyHome,
    required this.onLeaveHome,
  });

  final String uid;
  final bool notifStepSkipped;
  final VoidCallback onSkipNotifStep;
  final VoidCallback onOpenValidationGate;
  final VoidCallback onReadyHome;
  final VoidCallback onLeaveHome;

  @override
  ConsumerState<_AuthenticatedCoupleGate> createState() =>
      _AuthenticatedCoupleGateState();
}

class _AuthenticatedCoupleGateState
    extends ConsumerState<_AuthenticatedCoupleGate> {
  String? _hydratedCoupleId;
  String? _lastSyncedWidgetPhotoId;
  bool _clearedNullWidget = false;

  void _handleLeaveCouple() {
    if (_hydratedCoupleId == null && _lastSyncedWidgetPhotoId == null) return;
    _hydratedCoupleId = null;
    _lastSyncedWidgetPhotoId = null;
    _clearedNullWidget = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onLeaveHome();
    });
  }

  Future<void> _syncLatestPhotoToWidget(PolaroidPhoto? photo) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      if (photo == null) {
        if (_lastSyncedWidgetPhotoId != null || !_clearedNullWidget) {
          _lastSyncedWidgetPhotoId = null;
          _clearedNullWidget = true;
          await clearAndroidWidgetPhoto();
        }
        return;
      }
      if (_lastSyncedWidgetPhotoId == photo.id) return;
      final bytes = await ref.read(photoRepositoryProvider).fetchPhotoBytes(
            coupleId: photo.coupleId,
            photoId: photo.id,
          );
      if (!mounted || bytes == null || bytes.isEmpty) return;
      await syncPhotoToAndroidWidget(photo: photo, jpegBytes: bytes);
      if (mounted) {
        _lastSyncedWidgetPhotoId = photo.id;
        _clearedNullWidget = false;
      }
    } catch (_) {
      // Allow retry on next snapshot when network recovers
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = widget.uid;
    final profileAsync = ref.watch(userProfileProvider(uid));

    return profileAsync.when(
      loading: () => const _CozyLoadingScaffold(label: 'Membuka catatanmu...'),
      error: (_, _) => _CozyRetryScaffold(
        message: 'Koneksi lagi putus. Cek sinyal lalu coba lagi ya.',
        onRetry: () => ref.invalidate(userProfileProvider(uid)),
      ),
      data: (profile) {
        if (profile == null) {
          return _CozyRetryScaffold(
            message: 'Profilmu belum kebuka. Coba muat ulang ya.',
            onRetry: () => ref.invalidate(userProfileProvider(uid)),
            onSignOut: () => ref.read(authRepositoryProvider).signOut(),
          );
        }

        final coupleId = profile.coupleId;
        if (coupleId == null || coupleId.isEmpty) {
          _handleLeaveCouple();
          return PairingScreen(
            uid: uid,
            displayName: profile.displayName,
            existingInviteCode: profile.activeInviteCode,
          );
        }

        final coupleArgs = (coupleId: coupleId, uid: uid);
        final coupleAsync = ref.watch(liveCoupleProvider(coupleArgs));

        return coupleAsync.when(
          loading: () =>
              const _CozyLoadingScaffold(label: 'Menyambungkan berdua...'),
          error: (_, _) => _CozyRetryScaffold(
            message: 'Belum bisa buka halaman ini. Cek sinyalmu dulu ya.',
            onRetry: () => ref.invalidate(liveCoupleProvider(coupleArgs)),
          ),
          data: (couple) {
            if (couple == null || !couple.isPaired) {
              _handleLeaveCouple();
              return PairingScreen(
                uid: uid,
                displayName: profile.displayName,
                existingInviteCode: profile.activeInviteCode,
              );
            }

            // Step 3 of 3: One-time Notification Setup prompt if this device has no token yet
            if (!profile.hasPushTokenOnThisDevice && !widget.notifStepSkipped) {
              return NotificationSetupScreen(
                onCompleted: widget.onSkipNotifStep,
                onSkip: widget.onSkipNotifStep,
              );
            }

            final controller = ref.read(homeControllerProvider.notifier);
            controller.bindLiveContext(
              ActiveCoupleContext(
                coupleId: coupleId,
                uid: uid,
                displayName: profile.displayName,
              ),
            );

            ref.listen<AsyncValue<UserProfileData?>>(
              userProfileProvider(uid),
              (_, next) {
                final data = next.value;
                if (data != null) {
                  controller.applyCloudPresets(
                    pings: data.customPings,
                    headsUp: data.customHeadsUp,
                  );
                }
              },
            );

            ref.listen<AsyncValue<LiveCoupleSnapshot?>>(
              liveCoupleProvider(coupleArgs),
              (_, next) {
                final data = next.value;
                if (data != null) {
                  controller.applyLiveCoupleSnapshot(data);
                  unawaited(_syncLatestPhotoToWidget(data.latestPhoto));
                }
              },
            );

            ref.listen<AsyncValue<List<JournalEvent>>>(
              todayEventsProvider(coupleArgs),
              (_, next) {
                final data = next.value;
                if (data != null) {
                  controller.applyLiveTodayEvents(data);
                }
              },
            );

            // Hydrate once per active coupleId (live updates flow via ref.listen)
            if (_hydratedCoupleId != coupleId) {
              _hydratedCoupleId = coupleId;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                controller.applyCloudPresets(
                  pings: profile.customPings,
                  headsUp: profile.customHeadsUp,
                );
                controller.applyLiveCoupleSnapshot(couple);
                unawaited(_syncLatestPhotoToWidget(couple.latestPhoto));
                final existingEvents =
                    ref.read(todayEventsProvider(coupleArgs)).value;
                if (existingEvents != null) {
                  controller.applyLiveTodayEvents(existingEvents);
                }
                widget.onReadyHome();
              });
            }

            return MainTabShell(
              onOpenValidationGate: widget.onOpenValidationGate,
              isLiveSession: true,
              needsPushActivation: !profile.hasPushTokenOnThisDevice,
              hasExtraMenus: profile.hasExtraMenus,
              uid: uid,
              coupleId: coupleId,
              displayName: profile.displayName,
              nudgePrefs: profile.nudgePrefs,
            );
          },
        );
      },
    );
  }
}

class _CozyLoadingScaffold extends StatelessWidget {
  const _CozyLoadingScaffold({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StationeryBackdrop(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MochiCatWidget(
                mood: PetMood.calm,
                size: 80,
                animateIdle: true,
              ),
              const SizedBox(height: 12),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _CozyRetryScaffold extends StatelessWidget {
  const _CozyRetryScaffold({
    required this.message,
    required this.onRetry,
    this.onSignOut,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StationeryBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const MochiCatWidget(mood: PetMood.sleepy, size: 84),
                    const SizedBox(height: 14),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    ChunkyPaperButton(
                      tone: ChunkyTone.terracotta,
                      onPressed: onRetry,
                      child: const Text('Coba lagi'),
                    ),
                    if (onSignOut != null) ...[
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: onSignOut,
                        child: const Text('Keluar akun'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
