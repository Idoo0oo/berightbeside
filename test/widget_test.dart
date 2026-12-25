import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:kabar/app.dart';
import 'package:kabar/core/config/app_release_info.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/core/utils/app_diagnostic_log.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/features/auth/presentation/auth_screen.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/features/home/presentation/home_screen.dart';
import 'package:kabar/features/home/presentation/widgets/edit_presets_sheet.dart';
import 'package:kabar/features/onboarding/presentation/device_onboarding_sheet.dart';
import 'package:kabar/features/onboarding/presentation/notification_setup_screen.dart';
import 'package:kabar/features/onboarding/presentation/welcome_tour_screen.dart';
import 'package:kabar/features/pairing/data/pairing_repository.dart';
import 'package:kabar/features/pairing/presentation/pairing_screen.dart';
import 'package:kabar/features/photos/data/photo_processor.dart';
import 'package:kabar/features/photos/domain/photo_models.dart';
import 'package:kabar/features/settings/data/feedback_repository.dart';
import 'package:kabar/features/settings/presentation/about_support_screen.dart';
import 'package:kabar/features/settings/presentation/feedback_sheet.dart';
import 'package:kabar/features/settings/presentation/privacy_terms_sheet.dart';
import 'package:kabar/features/settings/presentation/settings_screen.dart';
import 'package:kabar/features/settings/presentation/update_changelog_sheet.dart';
import 'package:kabar/features/validation/data/push_validation_service.dart';
import 'package:kabar/shared/widgets/brb_brand_mark.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/google_g_logo.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> pumpAnim(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('PushValidationService masks FCM tokens safely', () {
    const raw = 'fcm_abcdefghijklmnopqrstuvwxyz_123456';
    final masked = PushValidationService.maskToken(raw);
    expect(masked, 'fcm_abcd...123456');
    expect(masked.contains('ghijkl'), isFalse);
  });

  test('KabarIconMapper strips hard emojis from UI text and restores emojis for push',
      () {
    expect(KabarIconMapper.cleanUiText('👋 Masih idup 🤍'), 'Masih idup');
    expect(KabarIconMapper.iconFor('wave'), Icons.waving_hand_rounded);
    expect(KabarIconMapper.iconFor('👋'), Icons.waving_hand_rounded);
    expect(KabarIconMapper.pushEmojiFor('wave'), '👋');
    expect(KabarIconMapper.pushEmojiFor('heart'), '❤️');
  });

  test('Mochi pet stage evolves cleanly without punishing streaks', () {
    expect(petStageFromCheckIns(0), PetStage.kitten);
    expect(petStageFromCheckIns(14), PetStage.kitten);
    expect(petStageFromCheckIns(15), PetStage.cozy);
    expect(petStageFromCheckIns(49), PetStage.cozy);
    expect(petStageFromCheckIns(50), PetStage.bloom);
  });

  test('PairingRepository generates unambiguous 6-char invite codes', () {
    for (var i = 0; i < 30; i++) {
      final code = PairingRepository.generateSixCharCode();
      expect(code.length, 6);
      expect(code.contains(RegExp(r'[0O1I]')), isFalse);
    }
  });

  testWidgets('Welcome Tour (3 cards) flows smoothly to finish at 375x812',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var finished = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: KabarTheme.light(),
        home: WelcomeTourScreen(onFinish: () => finished = true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Biar sibuk nggak bikin cemas'), findsOneWidget);
    await tester.tap(find.text('Lanjut'));
    await pumpAnim(tester);

    expect(find.text('Cuma 2 cara ngabarin'), findsOneWidget);
    await tester.tap(find.text('Lanjut'));
    await pumpAnim(tester);

    expect(find.text('Ditemani Mochi'), findsOneWidget);
    await tester.tap(find.text('Mulai Sekarang'));
    await tester.pump();
    expect(finished, isTrue);
  });

  testWidgets(
      'Step 1-2-3 Onboarding (Auth, Pairing toggle, NotificationSetup) & Settings render cleanly at 375x812',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // Step 1: Auth (no diagnostic bell icon, clean header + Lupa kata sandi + Google)
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: KabarTheme.light(),
          home: const AuthScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('LANGKAH 1 DARI 3'), findsOneWidget);
    expect(find.text('Masuk ke brb!'), findsOneWidget);
    expect(find.text('Lupa kata sandi?'), findsOneWidget);
    expect(find.text('Lanjut dengan Google'), findsOneWidget);
    expect(find.byType(GoogleGLogo), findsOneWidget);
    expect(find.byType(BrbBrandMark), findsNWidgets(2));
    expect(find.text('BeRightBeside!'), findsNWidgets(2));
    expect(find.byTooltip('Uji Push & Cold-Start'), findsNothing);

    await tester.tap(find.text('Lupa kata sandi?'));
    await pumpAnim(tester);
    expect(find.text('Reset Kata Sandi'), findsOneWidget);
    Navigator.of(tester.element(find.text('Reset Kata Sandi'))).pop();
    await pumpAnim(tester);

    // Step 2: Pairing (2-way segmented toggle)
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: KabarTheme.light(),
          home: const PairingScreen(
            uid: 'u1',
            displayName: 'Dito',
            existingInviteCode: 'BRB72M',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('LANGKAH 2 DARI 3'), findsOneWidget);
    expect(find.text('B R B 7 2 M'), findsOneWidget);
    expect(find.text('Hubungkan Berdua'), findsNothing);

    await tester.tap(find.text('Masukkan Kode'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Hubungkan Berdua'), findsOneWidget);

    // Step 3: Notification Setup
    var skipped = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: KabarTheme.dark(),
          home: NotificationSetupScreen(
            onCompleted: () {},
            onSkip: () => skipped = true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('LANGKAH 3 DARI 3'), findsOneWidget);
    expect(find.text('Aktifkan Notifikasi'), findsNWidgets(2));
    await tester.tap(find.text('Nanti saja'));
    await tester.pump();
    expect(skipped, isTrue);

    // Settings: everyday Indonesian & hidden 5x tap diagnostic
    var diagOpened = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: KabarTheme.light(),
          home: SettingsScreen(
            onOpenValidationGate: () => diagOpened = true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('ISTIRAHAT SEBENTAR'), findsOneWidget);
    expect(find.text('JAM TIDUR'), findsOneWidget);
    expect(find.text('PENGINGAT OTOMATIS'), findsOneWidget);
    expect(find.text('INTENSITAS PENGINGAT'), findsOneWidget);
    expect(find.text('Santai'), findsOneWidget);
    expect(find.text('Tegas'), findsOneWidget);
    expect(find.text('Sistem'), findsOneWidget);
    expect(find.text('Tentang & Dukung brb!'), findsOneWidget);
    expect(find.text('Update & Riwayat Versi'), findsOneWidget);
    expect(find.text('Kirim Masukan'), findsOneWidget);
    expect(find.text('Privasi & Ketentuan'), findsOneWidget);
    expect(find.textContaining('QUIET HOURS'), findsNothing);
    expect(find.textContaining('Diagnostik Push'), findsNothing);

    final versionFinder =
        find.text('${AppReleaseInfo.displayVersion} · BeRightBeside');
    await tester.ensureVisible(versionFinder);
    for (var i = 0; i < 5; i++) {
      await tester.tap(versionFinder);
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(diagOpened, isTrue);

    // Device onboarding sheet
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: KabarTheme.light(),
          home: const Scaffold(body: DeviceOnboardingSheet()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Biar Notifikasi Langsung Masuk'), findsOneWidget);
  });

  testWidgets('2-Tab Utama & Mochi shell renders calmly with zero technical jargon',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const ProviderScope(child: KabarApp(startInHome: true)),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(KabarPalette.light.bgCanvas, const Color(0xFFFAF6EE));
    expect(find.byType(BrbBrandMark), findsOneWidget);
    expect(find.text('BeRightBeside!'), findsOneWidget);
    expect(find.text('KABAR CEPAT'), findsOneWidget);
    expect(find.text('Balas cepat'), findsOneWidget);
    expect(find.text('Sapa dia'), findsOneWidget);
    expect(find.text('Lagi sibuk dulu'), findsOneWidget);
    expect(find.textContaining('Heads-up'), findsNothing);
    expect(find.text('Utama'), findsOneWidget);
    expect(find.text('Mochi'), findsOneWidget);

    // Switch to Tab 2: Mochi & Hari Ini
    await tester.tap(find.text('Mochi'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Mochi & Hari Ini'), findsOneWidget);
    expect(find.text('MOOD MOCHI'), findsOneWidget);
    expect(find.text('Catatan'), findsOneWidget);
    expect(find.text('Galeri Foto'), findsOneWidget);
  });

  testWidgets('Balas cepat & Sapa dia (confirmation) and 1-tap ping work cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const ProviderScope(child: KabarApp(startInHome: true)),
    );
    await tester.pump(const Duration(milliseconds: 250));

    // Balas cepat opens choices sheet
    await tester.tap(find.text('Balas cepat'));
    await pumpAnim(tester);
    expect(find.text('Balas cepat ke Dia'), findsOneWidget);
    await tester.tap(find.text('Semangat'));
    await pumpAnim(tester);
    expect(find.text('Balasan terakhirmu: Semangat'), findsOneWidget);

    // Sapa dia opens confirmation sheet first (anti accidental tap)
    await tester.tap(find.text('Sapa dia'));
    await pumpAnim(tester);
    expect(find.text('Kirim Sapaan'), findsOneWidget);
    await tester.tap(find.text('Kirim Sapaan'));
    await pumpAnim(tester);

    // One-tap ping updates Mochi journal tab
    await tester.ensureVisible(find.text('Masih idup'));
    await tester.tap(find.text('Masih idup'));
    await tester.pump();
    expect(find.text('Terkirim'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('Masih idup'), findsOneWidget);
  });

  test('PartnerStatus computes overdue ETA, remaining subtext, and Kemarin stamp', () {
    final now = DateTime(2026, 12, 14, 18, 30);
    final overdueStatus = PartnerStatus(
      partnerName: 'Dia',
      emoji: 'code',
      statusLabel: 'Fokus ngoding',
      updatedAgoLabel: '14:00',
      etaAt: DateTime(2026, 12, 14, 17, 0),
      updatedAt: DateTime(2026, 12, 13, 21, 15),
    );
    expect(overdueStatus.isEtaOverdue(now), isTrue);
    expect(overdueStatus.formattedEtaBadge(now), 'lewat 1 jam 30 mnt');
    expect(overdueStatus.formattedEtaSubtext(now), 'Janji awal s/d 17:00');
    expect(overdueStatus.formattedUpdatedStamp(now), 'Kemarin · 21:15');

    final activeStatus = PartnerStatus(
      partnerName: 'Dia',
      emoji: 'code',
      statusLabel: 'Fokus ngoding',
      updatedAgoLabel: '18:00',
      etaAt: DateTime(2026, 12, 14, 19, 5),
      updatedAt: DateTime(2026, 12, 14, 18, 0),
    );
    expect(activeStatus.isEtaOverdue(now), isFalse);
    expect(activeStatus.formattedEtaBadge(now), 's/d 19:05');
    expect(activeStatus.formattedEtaSubtext(now), '±35 mnt lagi');
    expect(activeStatus.formattedUpdatedStamp(now), '18:00');
  });

  testWidgets('Lagi sibuk dulu sheet activates busy status with optional note',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const ProviderScope(child: KabarApp(startInHome: true)),
    );
    await tester.pump(const Duration(milliseconds: 250));

    await tester.ensureVisible(find.text('Lagi sibuk dulu'));
    await tester.tap(find.text('Lagi sibuk dulu'));
    await pumpAnim(tester);

    expect(find.text('Catatan singkat (opsional)'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'Baterai tinggal 10%',
    );

    final ctaFinder = find.textContaining('Kabarin: Fokus ngoding');
    await tester.ensureVisible(ctaFinder);
    await tester.tap(ctaFinder);
    await pumpAnim(tester);

    expect(find.text('Ubah →'), findsOneWidget);
  });

  testWidgets('ChunkyPaperButton resets pressed visual state if disabled mid-press',
      (tester) async {
    var enabled = true;
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        theme: KabarTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Center(
                child: ChunkyPaperButton(
                  enabled: enabled,
                  onPressed: () {},
                  child: const Text('Tekan'),
                ),
              );
            },
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Tekan')),
    );
    await tester.pump();

    rebuild(() => enabled = false);
    await tester.pump(const Duration(milliseconds: 100));

    await gesture.up();
    await tester.pump();
    expect(find.text('Tekan'), findsOneWidget);
  });

  test('SupporterDonation formats Indonesian Rupiah cleanly', () {
    expect(SupporterDonation.formatRupiah(15000), 'Rp 15.000');
    expect(SupporterDonation.formatRupiah(1250000), 'Rp 1.250.000');
  });

  testWidgets('AboutSupportScreen, FeedbackSheet, and PrivacyTermsSheet render cleanly at 375x812',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supportersProvider.overrideWith(
            (_) => Stream.value([
              SupporterDonation(
                id: 'tx-1',
                name: 'Raka',
                message: 'Mantap buat ngabarin pacar!',
                amount: 25000,
                createdAt: DateTime(2026, 12, 14),
              ),
            ]),
          ),
        ],
        child: MaterialApp(
          theme: KabarTheme.light(),
          home: const AboutSupportScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('KENAPA brb! DIBUAT'), findsOneWidget);
    expect(find.text('Dukung lewat BagiBagi'), findsOneWidget);
    expect(find.text('Raka'), findsOneWidget);
    expect(find.text('Rp 25.000'), findsOneWidget);
    expect(find.text('mhmmdittoo._'), findsOneWidget);
    expect(find.text('anssdfzh'), findsOneWidget);
    expect(find.textContaining('Bellskie a.k.a Bella'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('feedback-scope'),
        child: MaterialApp(
          theme: KabarTheme.dark(),
          home: const Scaffold(body: FeedbackSheet(displayName: 'Ditto')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Ide'), findsOneWidget);
    expect(find.text('Bug'), findsOneWidget);
    expect(find.text('Lainnya'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: KabarTheme.light(),
        home: const Scaffold(body: PrivacyTermsSheet()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Privasi & Ketentuan'), findsOneWidget);
  });

  test('PolaroidPhoto formats timestamps, 24h recency, and strips UI emojis', () {
    final now = DateTime(2026, 12, 16, 18, 30);
    final recent = PolaroidPhoto.fromMap(
      id: 'p_1',
      coupleId: 'cpl_1',
      map: {
        'senderUid': 'u1',
        'senderName': 'Bella 📸',
        'caption': 'Lagi ngopi ☕',
        'format': 'jpg',
        'createdAt': DateTime(2026, 12, 16, 17, 45).toIso8601String(),
      },
    );
    expect(recent.senderName, 'Bella');
    expect(recent.caption, 'Lagi ngopi');
    expect(recent.isRecentWithin24h(now), isTrue);
    expect(recent.formattedStamp(now), '17:45');

    final older = PolaroidPhoto(
      id: 'p_2',
      coupleId: 'cpl_1',
      senderUid: 'u2',
      senderName: 'Ditto',
      caption: '',
      format: 'jpg',
      createdAt: DateTime(2026, 12, 15, 10, 5),
    );
    expect(older.isRecentWithin24h(now), isFalse);
    expect(older.formattedStamp(now), 'Kemarin · 10:05');

    // Newly arrived Polaroids with slight future skew vs stale _now timer still show immediately
    final slightFuture = PolaroidPhoto(
      id: 'p_3',
      coupleId: 'cpl_1',
      senderUid: 'u1',
      senderName: 'Bella',
      caption: '',
      format: 'jpg',
      createdAt: now.add(const Duration(seconds: 45)),
    );
    expect(slightFuture.isRecentWithin24h(now), isTrue);
  });

  testWidgets('8 ping presets ExtraPingsSheet and EditPresetsSheet limit render with 0 overflow at 375x812',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(homeControllerProvider.notifier);
    await notifier.addPingPreset(iconKey: 'coffee', label: 'Ngopi dulu');
    await notifier.addPingPreset(iconKey: 'work', label: 'Lagi meeting');
    await notifier.addPingPreset(iconKey: 'game', label: 'Main sebentar');
    expect(container.read(homeControllerProvider).pingPresets.length, 8);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const KabarApp(startInHome: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Lainnya (+4)'), findsOneWidget);
    await tester.ensureVisible(find.text('Lainnya (+4)'));
    await tester.tap(find.text('Lainnya (+4)'));
    await pumpAnim(tester);

    expect(find.text('Kabar Cepat Lainnya'), findsOneWidget);
    expect(find.text('Main sebentar'), findsOneWidget);
    await tester.tap(find.text('Main sebentar'));
    await pumpAnim(tester);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: KabarTheme.dark(),
          home: const Scaffold(body: EditPresetsSheet()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Cepat (8/8)'), findsOneWidget);
    expect(find.text('Sudah penuh (8/8)'), findsOneWidget);
  });

  test('preparePolaroidJpeg crops to 1:1 square JPEG with valid magic bytes under cap',
      () async {
    final rect = img.Image(width: 960, height: 600);
    img.fill(rect, color: img.ColorRgb8(214, 107, 79));
    final rawPng = Uint8List.fromList(img.encodePng(rect));

    final out = await preparePolaroidJpeg(rawPng, flipHorizontal: true);
    expect(out.lengthInBytes, lessThanOrEqualTo(polaroidMaxUploadBytes));
    // Valid JPEG magic bytes: FF D8 FF
    expect(out[0], 0xFF);
    expect(out[1], 0xD8);
    expect(out[2], 0xFF);

    final decoded = img.decodeImage(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, decoded.height);
    expect(decoded.width, 600);
  });

  testWidgets('Home Kirim Foto button and Mochi Galeri Foto toggle render cleanly at 375x812',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const ProviderScope(child: KabarApp(startInHome: true)),
    );
    await tester.pump(const Duration(milliseconds: 250));

    // Optional Kirim Foto button sits beside Lagi sibuk dulu without crowding 1-tap pings
    expect(find.text('Kirim Foto'), findsOneWidget);
    expect(find.text('Lagi sibuk dulu'), findsOneWidget);

    // Switch to Mochi tab and toggle to Galeri Foto
    await tester.tap(find.text('Mochi'));
    await pumpAnim(tester);

    expect(find.text('Catatan'), findsOneWidget);
    expect(find.text('Galeri Foto'), findsOneWidget);

    await tester.tap(find.text('Galeri Foto'));
    await pumpAnim(tester);
    expect(find.textContaining('Belum ada foto.'), findsOneWidget);
  });

  test('AuthRepository.friendlyError never leaks raw error codes or stiff jargon', () {
    final unknownMsg = AuthRepository.friendlyError(
      FirebaseAuthException(code: 'internal-error', message: 'RAW_FIREBASE_MSG'),
    );
    expect(unknownMsg.contains('internal-error'), isFalse);
    expect(unknownMsg.contains('RAW_FIREBASE_MSG'), isFalse);
    expect(unknownMsg.contains('Gagal'), isFalse);
    expect(unknownMsg, 'Belum berhasil masuk. Coba lagi sebentar ya.');

    final existingMsg = AuthRepository.friendlyError(
      FirebaseAuthException(code: 'email-already-in-use'),
    );
    expect(existingMsg.contains('—'), isFalse);
  });

  testWidgets('MochiCatWidget uses high-contrast sprite variant (espresso on light, cream on dark) and cycles poses on tap',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: KabarTheme.light(),
          home: const Scaffold(
            body: MochiCatWidget(mood: PetMood.happy, size: 120),
          ),
        ),
      ),
    );
    final lightSvg = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(
      (lightSvg.bytesLoader as SvgAssetLoader).assetName,
      'assets/images/mochi/espresso_jump.svg',
    );

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('mochi-dark-test'),
        child: MaterialApp(
          themeMode: ThemeMode.dark,
          theme: KabarTheme.light(),
          darkTheme: KabarTheme.dark(),
          home: const Scaffold(
            body: MochiCatWidget(mood: PetMood.sleepy, size: 120),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    final darkSvg = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(
      (darkSvg.bytesLoader as SvgAssetLoader).assetName,
      'assets/images/mochi/cream_sleep.svg',
    );

    // Tapping Mochi in HomeController cycles through all 10 poses
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final seenPoses = <MochiPose>{};
    for (var i = 0; i < MochiPose.values.length; i++) {
      container.read(homeControllerProvider.notifier).petMochiCat();
      final pose = container.read(homeControllerProvider).petPoseOverride;
      if (pose != null) seenPoses.add(pose);
    }
    expect(seenPoses.length, MochiPose.values.length);
  });

  test('AppReleaseInfo.isNewerVersion compares SemVer numerically', () {
    expect(AppReleaseInfo.isNewerVersion('1.1.0', '1.0.0'), isTrue);
    expect(AppReleaseInfo.isNewerVersion('v1.10.0', '1.2.0'), isTrue);
    expect(AppReleaseInfo.isNewerVersion('1.0.1', '1.0.0'), isTrue);
    expect(AppReleaseInfo.isNewerVersion('1.0.0', '1.0.0'), isFalse);
    expect(AppReleaseInfo.isNewerVersion('0.9.9', '1.0.0'), isFalse);
  });

  test('AppDiagnosticLog masks sensitive tokens/emails and caps at 50 entries', () {
    final log = AppDiagnosticLog.instance;
    log.clear();
    log.record(
      'AUTH',
      'User user@example.com with Bearer eyJhbGciOiJIUzI1NiJ9.abcdef12345678901234567890',
    );
    expect(log.entries, hasLength(1));
    expect(log.entries.first.message.contains('user@example.com'), isFalse);
    expect(log.entries.first.message.contains('eyJhbGci'), isFalse);
    expect(log.entries.first.message, contains('[email]'));

    for (var i = 0; i < 60; i++) {
      log.record('SYNC', 'Tick $i');
    }
    expect(log.entries.length, AppDiagnosticLog.maxEntries);
    log.clear();
  });

  testWidgets('UpdateChangelogSheet renders update guide & release history with 0 overflow at 375x812',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const snapshot = AppReleaseSnapshot(
      latestVersion: '9.9.0',
      latestTag: 'v9.9.0',
      publishedAt: '2026-12-25T12:00:00Z',
      apkUrl:
          'https://github.com/Idoo0oo/berightbeside/releases/download/v9.9.0/brb-v9.9.0.apk',
      releaseUrl:
          'https://github.com/Idoo0oo/berightbeside/releases/tag/v9.9.0',
      releaseNotes: '- Kirim foto jauh lebih cepat\n- Cache lokal di Android',
      releases: [
        ReleaseNoteEntry(
          version: '9.9.0',
          tag: 'v9.9.0',
          name: 'brb! v9.9.0',
          publishedAt: '2026-12-25T12:00:00Z',
          notes: '- Kirim foto jauh lebih cepat\n- Cache lokal di Android',
          apkUrl:
              'https://github.com/Idoo0oo/berightbeside/releases/download/v9.9.0/brb-v9.9.0.apk',
          releaseUrl:
              'https://github.com/Idoo0oo/berightbeside/releases/tag/v9.9.0',
        ),
        ReleaseNoteEntry(
          version: '1.0.0',
          tag: 'v1.0.0',
          name: 'brb! v1.0.0',
          publishedAt: '2026-12-24',
          notes: '- Rilis perdana brb!',
          releaseUrl: AppReleaseInfo.githubReleasesUrl,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: KabarTheme.light(),
          home: const Scaffold(
            body: UpdateChangelogSheet(
              initialSnapshot: snapshot,
              isAutoPrompt: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('brb! v9.9.0 udah keluar'), findsOneWidget);
    expect(find.text('Download update (v9.9.0)'), findsOneWidget);
    expect(find.textContaining('Nggak perlu uninstall versi lama'), findsOneWidget);
    expect(find.text('RIWAYAT VERSI'), findsOneWidget);
    expect(find.text('Nanti aja'), findsOneWidget);
  });

  testWidgets('Extra mood menu stays hidden by default and renders cleanly when enabled at 375x812',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // Hidden for normal users (hasExtraMenus == false)
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: KabarTheme.light(),
          home: HomeScreen(onOpenValidationGate: () {}),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Lagi sedih / butuh ditemenin'), findsNothing);

    // Shown for flagged accounts (hasExtraMenus == true)
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('extra-menus-enabled'),
        child: MaterialApp(
          theme: KabarTheme.dark(),
          home: HomeScreen(
            onOpenValidationGate: () {},
            hasExtraMenus: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final moodBtn = find.text('Lagi sedih / butuh ditemenin');
    expect(moodBtn, findsOneWidget);

    await tester.ensureVisible(moodBtn);
    await tester.tap(moodBtn);
    await pumpAnim(tester);

    expect(find.text('Lagi gimana rasanya?'), findsOneWidget);
    expect(find.text('Lagi sedih'), findsOneWidget);
    expect(find.text('Lagi kecewa'), findsOneWidget);
    await tester.tap(find.text('Lagi kecewa'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(
      find.byType(TextField),
      'Udah prepare ketemu tapi batal hari ini',
    );
    await tester.tap(find.textContaining('Kirim ke'));
    await pumpAnim(tester);
    expect(find.textContaining('Sudah dikabari ke'), findsOneWidget);
  });
}
