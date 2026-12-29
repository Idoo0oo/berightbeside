import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/config/app_release_info.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/core/utils/boot_metrics.dart';
import 'package:kabar/features/settings/data/app_update_repository.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/dashed_divider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class UpdateChangelogSheet extends ConsumerStatefulWidget {
  const UpdateChangelogSheet({
    super.key,
    this.initialSnapshot,
    this.isAutoPrompt = false,
    this.forceWebReloadAvailable = false,
  });

  final AppReleaseSnapshot? initialSnapshot;
  final bool isAutoPrompt;
  final bool forceWebReloadAvailable;

  @override
  ConsumerState<UpdateChangelogSheet> createState() =>
      _UpdateChangelogSheetState();
}

class _UpdateChangelogSheetState extends ConsumerState<UpdateChangelogSheet> {
  late AppReleaseSnapshot _snapshot;
  bool _isChecking = false;
  String? _statusHint;

  @override
  void initState() {
    super.initState();
    _snapshot = widget.initialSnapshot ??
        ref.read(appUpdateRepositoryProvider).cachedSnapshot ??
        AppReleaseSnapshot.fallback();
    if (widget.initialSnapshot == null) {
      _refreshRelease(silent: true);
    }
  }

  Future<void> _refreshRelease({bool silent = false}) async {
    if (_isChecking) return;
    setState(() {
      _isChecking = true;
      if (!silent) _statusHint = null;
    });
    final next = await ref
        .read(appUpdateRepositoryProvider)
        .fetchLatestRelease(forceRefresh: !silent);
    if (!mounted) return;
    ref.invalidate(latestReleaseProvider);
    setState(() {
      _snapshot = next;
      _isChecking = false;
      if (!silent) {
        _statusHint = next.hasUpdate
            ? 'Ada versi baru v${next.latestVersion}.'
            : next.isFromFallback
                ? 'Belum bisa cek server. Menampilkan riwayat lokal.'
                : 'Sudah pakai versi paling baru.';
      }
    });
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum bisa buka tautan update. Coba lagi ya.'),
        ),
      );
    }
  }

  Future<void> _dismissForLater() async {
    await ref
        .read(appUpdateRepositoryProvider)
        .dismissPromptForTag(_snapshot.latestTag);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final showUpdate = _snapshot.hasUpdate || widget.forceWebReloadAvailable;
    final platformText = kIsWeb
        ? 'Web PWA'
        : defaultTargetPlatform == TargetPlatform.iOS
            ? 'iOS'
            : 'Android APK';

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        showUpdate
                            ? 'brb! v${_snapshot.latestVersion} udah keluar'
                            : 'Update & Riwayat Versi',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: showUpdate
                            ? palette.accentTerracotta.withValues(alpha: 0.16)
                            : palette.accentSage.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: showUpdate
                              ? palette.accentTerracotta
                              : palette.accentSage,
                        ),
                      ),
                      child: Text(
                        showUpdate ? 'Ada update' : 'Terbaru',
                        style: KabarTheme.monoStamp(
                          context,
                          fontSize: 11,
                          color: showUpdate
                              ? palette.accentTerracotta
                              : palette.accentSage,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Terpasang: v${AppReleaseInfo.currentVersion} · $platformText',
                  style: KabarTheme.monoStamp(
                    context,
                    fontSize: 12,
                    color: palette.inkMuted,
                  ),
                ),
                if (_statusHint != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _statusHint!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
                const SizedBox(height: 14),
                if (showUpdate) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.bgElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.borderInk, width: 1.4),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              size: 18,
                              color: palette.accentSage,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                kIsWeb
                                    ? 'Nggak perlu hapus shortcut di layar utama. Login dan pasanganmu tetap aman.'
                                    : 'Nggak perlu uninstall versi lama. Login dan pasanganmu tetap aman.',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: palette.inkPrimary,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        if (!kIsWeb) ...[
                          const SizedBox(height: 10),
                          const _InstallStepLine(
                            number: '1',
                            text: 'Ketuk tombol Download update di bawah.',
                          ),
                          const SizedBox(height: 6),
                          const _InstallStepLine(
                            number: '2',
                            text:
                                'Buka file .apk yang selesai diunduh di bar notifikasi.',
                          ),
                          const SizedBox(height: 6),
                          const _InstallStepLine(
                            number: '3',
                            text:
                                'Pilih Update untuk menimpa versi lama tanpa hapus data.',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ChunkyPaperButton(
                    tone: ChunkyTone.terracotta,
                    isMediumHaptic: true,
                    onPressed: kIsWeb
                        ? reloadWebApp
                        : () => _openExternalUrl(_snapshot.downloadTargetUrl),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          kIsWeb
                              ? Icons.refresh_rounded
                              : Icons.download_rounded,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            kIsWeb
                                ? 'Muat ulang sekarang'
                                : 'Download update (v${_snapshot.latestVersion})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.isAutoPrompt) ...[
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _dismissForLater,
                      child: Text(
                        'Nanti aja',
                        style: TextStyle(
                          color: palette.inkMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ] else ...[
                  ChunkyPaperButton(
                    tone: ChunkyTone.paper,
                    minHeight: 46,
                    enabled: !_isChecking,
                    onPressed: () => _refreshRelease(silent: false),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sync_rounded, size: 18),
                        const SizedBox(width: 8),
                        Text(_isChecking ? 'Lagi ngecek...' : 'Cek update'),
                      ],
                    ),
                  ),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: DashedDivider(),
                ),
                Text(
                  'RIWAYAT VERSI',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 10),
                ..._snapshot.releases.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ReleaseHistoryCard(
                      entry: entry,
                      isInstalled:
                          entry.version == AppReleaseInfo.currentVersion,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () =>
                      _openExternalUrl(AppReleaseInfo.githubReleasesUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('Lihat semua rilis di GitHub'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InstallStepLine extends StatelessWidget {
  const _InstallStepLine({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: palette.bgPaper,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: palette.borderInk, width: 1.2),
          ),
          child: Text(
            number,
            style: KabarTheme.monoStamp(context, fontSize: 11),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _ReleaseHistoryCard extends StatelessWidget {
  const _ReleaseHistoryCard({
    required this.entry,
    required this.isInstalled,
  });

  final ReleaseNoteEntry entry;
  final bool isInstalled;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final dateText = AppReleaseInfo.formatReleaseDate(entry.publishedAt);
    final notesText = entry.notes.isNotEmpty
        ? entry.notes
        : 'Perbaikan performa dan stabilitas aplikasi.';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.bgPaper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.borderInk, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'v${entry.version}',
                      style: KabarTheme.monoStamp(
                        context,
                        fontSize: 13,
                        color: palette.inkPrimary,
                      ),
                    ),
                    if (isInstalled)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: palette.accentSage.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Terpasang',
                          style: KabarTheme.monoStamp(
                            context,
                            fontSize: 10,
                            color: palette.accentSage,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (dateText.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  dateText,
                  style: KabarTheme.monoStamp(
                    context,
                    fontSize: 11,
                    color: palette.inkMuted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            notesText,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.45),
          ),
        ],
      ),
    );
  }
}
