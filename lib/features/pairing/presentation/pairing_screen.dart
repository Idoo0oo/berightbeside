import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/features/pairing/data/pairing_repository.dart';
import 'package:kabar/shared/widgets/brb_brand_mark.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:kabar/shared/widgets/step_progress_pill.dart';
import 'package:material_ui/material_ui.dart';

enum _PairingTab { invite, join }

class PairingScreen extends ConsumerStatefulWidget {
  const PairingScreen({
    super.key,
    required this.uid,
    required this.displayName,
    this.existingInviteCode,
  });

  final String uid;
  final String displayName;
  final String? existingInviteCode;

  @override
  ConsumerState<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends ConsumerState<PairingScreen> {
  final TextEditingController _codeController = TextEditingController();
  _PairingTab _activeTab = _PairingTab.invite;
  String? _generatedCode;
  bool _isBusy = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _generatedCode = widget.existingInviteCode;
  }

  @override
  void didUpdateWidget(covariant PairingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.existingInviteCode != null && _generatedCode == null) {
      _generatedCode = widget.existingInviteCode;
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _createInvite() async {
    setState(() {
      _isBusy = true;
      _errorText = null;
    });
    try {
      final code = await ref
          .read(pairingRepositoryProvider)
          .createCoupleAndInvite(
            uid: widget.uid,
            displayName: widget.displayName,
          );
      if (!mounted) return;
      setState(() => _generatedCode = code);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorText = 'Belum bisa membuat kode. Cek koneksi lalu coba lagi.',
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _joinCouple() async {
    setState(() {
      _isBusy = true;
      _errorText = null;
    });
    try {
      await ref.read(pairingRepositoryProvider).joinWithInviteCode(
            rawCode: _codeController.text,
            uid: widget.uid,
            displayName: widget.displayName,
          );
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorText =
            'Kodenya belum bisa dipakai. Cek lagi hurufnya atau koneksi internetmu ya.',
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _copyCode() async {
    final code = _generatedCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Kode undangan disalin. Kirim ke pasanganmu ya.'),
      ),
    );
  }

  Future<void> _signOut() async {
    setState(() => _isBusy = true);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum bisa keluar akun. Coba lagi sebentar ya.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Scaffold(
      body: StationeryBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Pinned top header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                    child: Row(
                      children: [
                        const BrbBrandMark(logoHeight: 24, showSubtitle: true),
                        const Spacer(),
                        TextButton(
                          onPressed: _isBusy ? null : _signOut,
                          child: Text(
                            'Keluar',
                            style: TextStyle(color: palette.inkMuted),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Scrollable body
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(
                            child: StepProgressPill(currentStep: 2, totalSteps: 3),
                          ),
                          const SizedBox(height: 16),
                          const Center(
                            child: MochiCatWidget(
                              mood: PetMood.lonely,
                              size: 84,
                              animateIdle: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Hai ${widget.displayName}! Sambungkan Berdua',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Cukup sekali pakai kode 6 karakter. Begitu pasanganmu masukin kodenya, kalian langsung tersambung.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 20),

                          // Clean 2-way segmented toggle
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: palette.bgPaper,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: palette.borderInk,
                                width: 1.4,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _SegmentButton(
                                    label: 'Undang Pasangan',
                                    isSelected: _activeTab == _PairingTab.invite,
                                    onTap: _isBusy
                                        ? null
                                        : () => setState(() {
                                              _activeTab = _PairingTab.invite;
                                              _errorText = null;
                                            }),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: _SegmentButton(
                                    label: 'Masukkan Kode',
                                    isSelected: _activeTab == _PairingTab.join,
                                    onTap: _isBusy
                                        ? null
                                        : () => setState(() {
                                              _activeTab = _PairingTab.join;
                                              _errorText = null;
                                            }),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (_activeTab == _PairingTab.invite)
                            _buildInviteCard(context, palette)
                          else
                            _buildJoinCard(context),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInviteCard(BuildContext context, KabarPalette palette) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'UNDANG PASANGANMU',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 10),
          if (_generatedCode != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                color: palette.bgPaper,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.borderStrong, width: 1.5),
              ),
              child: Column(
                children: [
                  Text(
                    _generatedCode!.split('').join(' '),
                    style: KabarTheme.monoStamp(
                      context,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: palette.accentTerracotta,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Menunggu pasanganmu memasukkan kode ini...',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ChunkyPaperButton(
              tone: ChunkyTone.sage,
              onPressed: _copyCode,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.copy_rounded, size: 17),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Salin Kode Undangan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: _isBusy ? null : _createInvite,
              child: Text(
                _isBusy ? 'Menyiapkan kode baru...' : 'Kode kedaluwarsa? Buat kode baru',
                style: TextStyle(
                  color: palette.inkMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ] else ...[
            Text(
              'Bikin kode 6 karakter, lalu kirim ke pasanganmu.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
            const SizedBox(height: 14),
            ChunkyPaperButton(
              tone: ChunkyTone.terracotta,
              isMediumHaptic: true,
              enabled: !_isBusy,
              onPressed: _createInvite,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.auto_awesome_rounded, size: 17),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _isBusy ? 'Menyiapkan kode...' : 'Buat Kode Undangan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJoinCard(BuildContext context) {
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'PUNYA KODE DARI PASANGAN?',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            maxLength: 12,
            onSubmitted: (_) {
              if (!_isBusy) _joinCouple();
            },
            style: KabarTheme.monoStamp(context, fontSize: 22),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              counterText: '',
              hintText: 'K B R 4 9 X',
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
          const SizedBox(height: 16),
          ChunkyPaperButton(
            tone: ChunkyTone.terracotta,
            isMediumHaptic: true,
            enabled: !_isBusy,
            onPressed: _joinCouple,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.favorite_rounded, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _isBusy ? 'Menyambungkan...' : 'Hubungkan Berdua',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? palette.bgElevated : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: isSelected ? palette.borderStrong : Colors.transparent,
                width: 1.2,
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: isSelected ? palette.inkPrimary : palette.inkMuted,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}
