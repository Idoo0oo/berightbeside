import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/config/app_release_info.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/features/home/data/couple_sync_repository.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/features/onboarding/presentation/device_onboarding_sheet.dart';
import 'package:kabar/features/pairing/data/pairing_repository.dart';
import 'package:kabar/features/settings/data/app_update_repository.dart';
import 'package:kabar/features/settings/presentation/about_support_screen.dart';
import 'package:kabar/features/settings/presentation/feedback_sheet.dart';
import 'package:kabar/features/settings/presentation/privacy_terms_sheet.dart';
import 'package:kabar/features/settings/presentation/update_changelog_sheet.dart';
import 'package:kabar/shared/providers/theme_mode_provider.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/dashed_divider.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:material_ui/material_ui.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({
    super.key,
    required this.onOpenValidationGate,
    this.uid,
    this.coupleId,
    this.initialDisplayName = 'Kamu',
    this.initialNudgePrefs = const UserNudgePreferences(),
    this.isLiveSession = false,
  });

  final VoidCallback onOpenValidationGate;
  final String? uid;
  final String? coupleId;
  final String initialDisplayName;
  final UserNudgePreferences initialNudgePrefs;
  final bool isLiveSession;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late UserNudgePreferences _prefs;
  late final TextEditingController _nameController;
  bool _isSaving = false;
  bool _isSigningOut = false;
  bool _isUnpairing = false;
  bool _isDeletingAccount = false;
  int _versionTapCount = 0;
  DateTime? _lastVersionTapAt;

  @override
  void initState() {
    super.initState();
    _prefs = widget.initialNudgePrefs;
    _nameController = TextEditingController(text: widget.initialDisplayName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveNudgePrefs(UserNudgePreferences next) async {
    final previous = _prefs;
    setState(() {
      _prefs = next;
      _isSaving = true;
    });
    try {
      final uid = widget.uid;
      if (widget.isLiveSession && uid != null) {
        await ref.read(coupleSyncRepositoryProvider).saveNudgePreferences(
              uid: uid,
              prefs: next,
              coupleId: widget.coupleId,
            );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _prefs = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum berhasil nyimpen pengaturan. Cek sinyal lalu coba lagi ya.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _pickClock({required bool isStart}) async {
    final current = isStart ? _prefs.quietStart : _prefs.quietEnd;
    final parts = current.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.first) ?? (isStart ? 23 : 7),
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );

    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';

    await _saveNudgePrefs(
      isStart
          ? _prefs.copyWith(quietStart: formatted)
          : _prefs.copyWith(quietEnd: formatted),
    );
  }

  Future<void> _saveDisplayName() async {
    final clean = _nameController.text.trim();
    if (clean.isEmpty) return;
    setState(() => _isSaving = true);
    try {
      final uid = widget.uid;
      final coupleId = widget.coupleId;
      if (widget.isLiveSession && uid != null && coupleId != null) {
        await ref.read(coupleSyncRepositoryProvider).updateDisplayName(
              uid: uid,
              coupleId: coupleId,
              displayName: clean,
            );
        ref.read(homeControllerProvider.notifier).bindLiveContext(
              ActiveCoupleContext(
                coupleId: coupleId,
                uid: uid,
                displayName: clean,
              ),
            );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama panggilan diperbarui.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum berhasil ganti nama. Coba lagi ya.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _confirmUnpair() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sheetCtx.palette.borderStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Lepas Koneksi Pasangan?',
                style: Theme.of(sheetCtx).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Kamu dan pasanganmu akan kembali ke layar sambungkan kode. Akun kalian tetap aman dan bisa disambungkan lagi kapan saja.',
                style: Theme.of(sheetCtx).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              ChunkyPaperButton(
                tone: ChunkyTone.terracotta,
                onPressed: () {
                  Navigator.of(sheetCtx).pop();
                  _performUnpair();
                },
                child: const Text('Ya, Lepas Koneksi'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(sheetCtx).pop(),
                child: Text(
                  'Batal',
                  style: TextStyle(
                    color: sheetCtx.palette.inkMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _performUnpair() async {
    if (_isUnpairing) return;
    setState(() => _isUnpairing = true);
    final pairingRepo = ref.read(pairingRepositoryProvider);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await pairingRepo.unpairCouple();
      ref.invalidate(homeControllerProvider);
      if (mounted && navigator.canPop()) {
        navigator.pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isUnpairing = false);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Belum bisa melepas koneksi. Cek sinyal lalu coba lagi.'),
          ),
        );
      }
    }
  }

  void _confirmDeleteAccount() {
    final confirmController = TextEditingController();
    String? errorMsg;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final palette = sheetCtx.palette;
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.borderStrong,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Hapus Akun Permanen?',
                    style: Theme.of(sheetCtx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Koneksi pasangan bakal dilepas, profil dan akunmu dihapus permanen dan nggak bisa dibalikin. Ketik HAPUS di bawah buat konfirmasi.',
                    style: Theme.of(sheetCtx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: confirmController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Ketik HAPUS',
                      hintText: 'HAPUS',
                    ),
                  ),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorMsg!,
                      style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                            color: Theme.of(sheetCtx).colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ChunkyPaperButton(
                    tone: ChunkyTone.terracotta,
                    onPressed: () {
                      if (confirmController.text.trim().toUpperCase() !=
                          'HAPUS') {
                        setSheetState(
                          () => errorMsg = 'Ketik kata HAPUS dulu ya.',
                        );
                        return;
                      }
                      Navigator.of(sheetCtx).pop();
                      _performDeleteAccount();
                    },
                    child: const Text('Hapus Akun Sekarang'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    child: Text(
                      'Batal',
                      style: TextStyle(
                        color: palette.inkMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        },
      ),
    ).whenComplete(confirmController.dispose);
  }

  Future<void> _performDeleteAccount() async {
    if (_isDeletingAccount) return;
    setState(() => _isDeletingAccount = true);
    final authRepo = ref.read(authRepositoryProvider);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await authRepo.deleteAccountPermanently();
      ref.invalidate(homeControllerProvider);
      if (mounted && navigator.canPop()) {
        navigator.pop();
      }
      messenger.showSnackBar(
        const SnackBar(content: Text('Akunmu sudah dihapus permanen.')),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _isDeletingAccount = false);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Belum berhasil hapus akun. Cek sinyal lalu coba lagi ya.'),
          ),
        );
      }
    }
  }

  Future<void> _signOut() async {
    if (_isSigningOut) return;
    setState(() => _isSigningOut = true);
    final authRepo = ref.read(authRepositoryProvider);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await authRepo.signOut();
      ref.invalidate(homeControllerProvider);
      if (mounted && navigator.canPop()) {
        navigator.pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSigningOut = false);
        messenger.showSnackBar(
          const SnackBar(content: Text('Belum bisa keluar akun. Coba lagi sebentar ya.')),
        );
      }
    }
  }

  void _handleVersionTap() {
    final now = DateTime.now();
    if (_lastVersionTapAt == null ||
        now.difference(_lastVersionTapAt!) > const Duration(seconds: 3)) {
      _versionTapCount = 1;
    } else {
      _versionTapCount += 1;
    }
    _lastVersionTapAt = now;

    if (_versionTapCount >= 5) {
      _versionTapCount = 0;
      Navigator.of(context).pop();
      widget.onOpenValidationGate();
    }
  }

  DateTime _tomorrowAtEight() {
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, 8, 0);
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    return target;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final themeMode = ref.watch(themeModeProvider);
    final isPaused = _prefs.isPausedNow;

    final intensityDesc = switch (_prefs.intensity) {
      NudgeIntensity.gentle => 'Cuma 1 kali pengingat, habis itu diam.',
      NudgeIntensity.normal => 'Maksimal 3 pengingat dengan jeda santai.',
      NudgeIntensity.firm => 'Pengingat bertahap dengan jeda lebih rapat.',
    };

    return Scaffold(
      appBar: AppBar(
        title: Text('Pengaturan', style: Theme.of(context).textTheme.titleLarge),
        actions: [
          if (_isSaving)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  'Menyimpan...',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
        ],
      ),
      body: StationeryBackdrop(
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // BLOCK 1: Pengingat, Istirahat Sebentar, Jam Tidur & Intensitas
                    PaperCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.pause_circle_outline_rounded,
                                size: 18,
                                color: palette.accentTerracotta,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'ISTIRAHAT SEBENTAR',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isPaused
                                ? 'Semua notifikasi sedang dijeda sampai ${CoupleSyncRepository.formatClock(_prefs.pausedUntil!)}.'
                                : 'Lagi pengen tenang? Jeda semua notifikasi sementara tanpa hapus statusmu.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                          if (isPaused)
                            ChunkyPaperButton(
                              tone: ChunkyTone.sage,
                              minHeight: 48,
                              onPressed: () => _saveNudgePrefs(
                                _prefs.copyWith(clearPause: true),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.play_arrow_rounded, size: 18),
                                  SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Aktifkan Pengingat Lagi',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  child: ChunkyPaperButton(
                                    tone: ChunkyTone.honey,
                                    minHeight: 48,
                                    enabled: !_isSaving,
                                    onPressed: () => _saveNudgePrefs(
                                      _prefs.copyWith(
                                        pausedUntil: DateTime.now()
                                            .add(const Duration(hours: 2)),
                                      ),
                                    ),
                                    child: const Text('Jeda 2 jam'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ChunkyPaperButton(
                                    tone: ChunkyTone.paper,
                                    minHeight: 48,
                                    enabled: !_isSaving,
                                    onPressed: () => _saveNudgePrefs(
                                      _prefs.copyWith(
                                        pausedUntil: _tomorrowAtEight(),
                                      ),
                                    ),
                                    child: const Text('Sampai besok'),
                                  ),
                                ),
                              ],
                            ),

                          const SizedBox(height: 18),
                          const DashedDivider(),
                          const SizedBox(height: 14),

                          Row(
                            children: [
                              Icon(
                                Icons.bedtime_outlined,
                                size: 18,
                                color: palette.accentSage,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'JAM TIDUR',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                              Switch(
                                value: _prefs.quietHoursEnabled,
                                onChanged: _isSaving
                                    ? null
                                    : (val) => _saveNudgePrefs(
                                          _prefs.copyWith(
                                            quietHoursEnabled: val,
                                          ),
                                        ),
                              ),
                            ],
                          ),
                          Text(
                            'Pengingat otomatis diam saat jam istirahat.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (_prefs.quietHoursEnabled) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _TimeBox(
                                    label: 'Mulai',
                                    value: _prefs.quietStart,
                                    onTap: () => _pickClock(isStart: true),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _TimeBox(
                                    label: 'Selesai',
                                    value: _prefs.quietEnd,
                                    onTap: () => _pickClock(isStart: false),
                                  ),
                                ),
                              ],
                            ),
                          ],

                          const SizedBox(height: 18),
                          const DashedDivider(),
                          const SizedBox(height: 14),

                          Row(
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 18,
                                color: palette.accentHoneyLip,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'PENGINGAT OTOMATIS',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ),
                              Switch(
                                value: _prefs.idleNudgeEnabled,
                                onChanged: _isSaving
                                    ? null
                                    : (val) => _saveNudgePrefs(
                                          _prefs.copyWith(
                                            idleNudgeEnabled: val,
                                          ),
                                        ),
                              ),
                            ],
                          ),
                          Text(
                            'Ingatkan kalau lama belum ngabarin di luar jam tidur.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (_prefs.idleNudgeEnabled) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [2, 3, 4, 6, 8].map((hours) {
                                final selected = _prefs.idleNudgeHours == hours;
                                return ChoiceChip(
                                  label: Text(
                                    '$hours jam',
                                    style: KabarTheme.monoStamp(
                                      context,
                                      fontSize: 12,
                                    ),
                                  ),
                                  selected: selected,
                                  showCheckmark: false,
                                  backgroundColor: palette.bgPaper,
                                  selectedColor: palette.accentHoney
                                      .withValues(alpha: 0.35),
                                  side: BorderSide(
                                    color: selected
                                        ? palette.accentHoneyLip
                                        : palette.borderInk,
                                    width: 1.5,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  onSelected: (_) => _saveNudgePrefs(
                                    _prefs.copyWith(idleNudgeHours: hours),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],

                          const SizedBox(height: 18),
                          const DashedDivider(),
                          const SizedBox(height: 14),

                          Text(
                            'INTENSITAS PENGINGAT',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            intensityDesc,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _ThemeOptionChip(
                                  label: 'Santai',
                                  icon: Icons.spa_outlined,
                                  selected:
                                      _prefs.intensity == NudgeIntensity.gentle,
                                  onTap: () => _saveNudgePrefs(
                                    _prefs.copyWith(
                                      intensity: NudgeIntensity.gentle,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ThemeOptionChip(
                                  label: 'Normal',
                                  icon: Icons.notifications_none_rounded,
                                  selected:
                                      _prefs.intensity == NudgeIntensity.normal,
                                  onTap: () => _saveNudgePrefs(
                                    _prefs.copyWith(
                                      intensity: NudgeIntensity.normal,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ThemeOptionChip(
                                  label: 'Tegas',
                                  icon: Icons.notifications_active_outlined,
                                  selected:
                                      _prefs.intensity == NudgeIntensity.firm,
                                  onTap: () => _saveNudgePrefs(
                                    _prefs.copyWith(
                                      intensity: NudgeIntensity.firm,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // BLOCK 2: Tampilan & Profil
                    PaperCard(
                      isSecondary: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TAMPILAN & PROFIL',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _ThemeOptionChip(
                                  label: 'Sistem',
                                  icon: Icons.brightness_auto_rounded,
                                  selected: themeMode == ThemeMode.system,
                                  onTap: () => ref
                                      .read(themeModeProvider.notifier)
                                      .setTheme(ThemeMode.system),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ThemeOptionChip(
                                  label: 'Siang',
                                  icon: Icons.light_mode_rounded,
                                  selected: themeMode == ThemeMode.light,
                                  onTap: () => ref
                                      .read(themeModeProvider.notifier)
                                      .setTheme(ThemeMode.light),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _ThemeOptionChip(
                                  label: 'Malam',
                                  icon: Icons.dark_mode_rounded,
                                  selected: themeMode == ThemeMode.dark,
                                  onTap: () => ref
                                      .read(themeModeProvider.notifier)
                                      .setTheme(ThemeMode.dark),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _nameController,
                                  maxLength: 32,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) {
                                    if (!_isSaving) _saveDisplayName();
                                  },
                                  decoration: const InputDecoration(
                                    counterText: '',
                                    labelText: 'Nama panggilanmu',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 96,
                                child: ChunkyPaperButton(
                                  tone: ChunkyTone.sage,
                                  minHeight: 50,
                                  enabled: !_isSaving,
                                  onPressed: _saveDisplayName,
                                  child: const Text('Simpan'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // BLOCK 3: Bantuan & Akun (Clean hairline list rows, no stacked chunky buttons)
                    PaperCard(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'BANTUAN & AKUN',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 6),
                          _SettingsListRow(
                            icon: Icons.menu_book_outlined,
                            label: 'Tentang & Dukung brb!',
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const AboutSupportScreen(),
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, color: palette.borderInk),
                          Builder(
                            builder: (ctx) {
                              final releaseAsync =
                                  ref.watch(latestReleaseProvider);
                              final snap = releaseAsync.asData?.value;
                              final hasUpdate = snap?.hasUpdate ?? false;
                              return _SettingsListRow(
                                icon: Icons.system_update_alt_rounded,
                                label: 'Update & Riwayat Versi',
                                trailingBadge: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: hasUpdate
                                        ? palette.accentTerracotta
                                            .withValues(alpha: 0.16)
                                        : palette.bgElevated,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: hasUpdate
                                          ? palette.accentTerracotta
                                          : palette.borderInk,
                                    ),
                                  ),
                                  child: Text(
                                    hasUpdate
                                        ? 'v${snap!.latestVersion}'
                                        : 'v${AppReleaseInfo.currentVersion}',
                                    style: KabarTheme.monoStamp(
                                      ctx,
                                      fontSize: 10,
                                      color: hasUpdate
                                          ? palette.accentTerracotta
                                          : palette.inkMuted,
                                    ),
                                  ),
                                ),
                                onTap: () {
                                  showModalBottomSheet<void>(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => UpdateChangelogSheet(
                                      initialSnapshot: snap,
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                          Divider(height: 1, color: palette.borderInk),
                          _SettingsListRow(
                            icon: Icons.chat_bubble_outline_rounded,
                            label: 'Kirim Masukan',
                            onTap: () {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                builder: (_) => FeedbackSheet(
                                  displayName: _nameController.text.trim().isNotEmpty
                                      ? _nameController.text.trim()
                                      : widget.initialDisplayName,
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, color: palette.borderInk),
                          _SettingsListRow(
                            icon: Icons.shield_outlined,
                            label: 'Privasi & Ketentuan',
                            onTap: () {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                builder: (_) => const PrivacyTermsSheet(),
                              );
                            },
                          ),
                          Divider(height: 1, color: palette.borderInk),
                          _SettingsListRow(
                            icon: Icons.phone_iphone_rounded,
                            label: 'Panduan Notifikasi HP',
                            onTap: () {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                builder: (_) => const DeviceOnboardingSheet(),
                              );
                            },
                          ),
                          if (widget.isLiveSession &&
                              widget.coupleId != null) ...[
                            Divider(height: 1, color: palette.borderInk),
                            _SettingsListRow(
                              icon: Icons.link_off_rounded,
                              label: _isUnpairing
                                  ? 'Melepas koneksi...'
                                  : 'Lepas Koneksi Pasangan',
                              onTap: _isUnpairing ? null : _confirmUnpair,
                            ),
                          ],
                          if (widget.isLiveSession) ...[
                            const SizedBox(height: 10),
                            ChunkyPaperButton(
                              tone: ChunkyTone.blush,
                              minHeight: 48,
                              enabled: !_isSigningOut,
                              onPressed: _signOut,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.logout_rounded, size: 18),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      _isSigningOut
                                          ? 'Keluar...'
                                          : 'Keluar Akun',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _isDeletingAccount
                                  ? null
                                  : _confirmDeleteAccount,
                              child: Text(
                                _isDeletingAccount
                                    ? 'Menghapus akun...'
                                    : 'Hapus Akun Permanen',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Hidden 5x tap version trigger for developer push diagnostics
                    Center(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _handleVersionTap,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          child: Text(
                            '${AppReleaseInfo.displayVersion} · BeRightBeside',
                            style: KabarTheme.monoStamp(
                              context,
                              fontSize: 11,
                              color: palette.inkMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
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

class _SettingsListRow extends StatelessWidget {
  const _SettingsListRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailingBadge,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailingBadge;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 19, color: palette.inkMuted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            if (trailingBadge != null) ...[
              const SizedBox(width: 8),
              trailingBadge!,
              const SizedBox(width: 4),
            ],
            Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: palette.inkMuted,
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.bgPaper,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.borderInk, width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(value, style: KabarTheme.monoStamp(context, fontSize: 16)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeOptionChip extends StatelessWidget {
  const _ThemeOptionChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? palette.accentTerracotta.withValues(alpha: 0.16)
            : palette.bgElevated,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? palette.accentTerracotta : palette.borderInk,
                width: 1.4,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? palette.accentTerracotta : palette.inkMuted,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.inkPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
