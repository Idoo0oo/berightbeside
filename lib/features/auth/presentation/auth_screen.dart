import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/features/auth/data/auth_repository.dart';
import 'package:kabar/shared/providers/theme_mode_provider.dart';
import 'package:kabar/shared/widgets/brb_brand_mark.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/dashed_divider.dart';
import 'package:kabar/shared/widgets/google_g_logo.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:kabar/shared/widgets/step_progress_pill.dart';
import 'package:material_ui/material_ui.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  bool _isBusy = false;
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitEmail() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final name = _nameController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      setState(() => _errorText = 'Isi email dan kata sandi dulu ya.');
      return;
    }
    if (_isRegisterMode && name.isEmpty) {
      setState(() => _errorText = 'Tulis nama panggilanmu dulu ya.');
      return;
    }

    setState(() {
      _isBusy = true;
      _errorText = null;
    });

    try {
      final repo = ref.read(authRepositoryProvider);
      if (_isRegisterMode) {
        await repo.registerWithEmail(
          displayName: name,
          email: email,
          password: password,
        );
      } else {
        await repo.signInWithEmail(email: email, password: password);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = AuthRepository.friendlyError(e));
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _signInGoogle() async {
    setState(() {
      _isBusy = true;
      _errorText = null;
    });

    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = AuthRepository.friendlyError(e));
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  void _openForgotPasswordSheet() {
    final resetEmailController = TextEditingController(
      text: _emailController.text.trim(),
    );
    var sending = false;
    String? sheetError;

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
                    'Reset Kata Sandi',
                    style: Theme.of(sheetCtx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tulis email akunmu, nanti tautan buat bikin kata sandi baru dikirim ke sana.',
                    style: Theme.of(sheetCtx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: resetEmailController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email akun',
                      hintText: 'kamu@email.com',
                    ),
                  ),
                  if (sheetError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      sheetError!,
                      style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                            color: Theme.of(sheetCtx).colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ChunkyPaperButton(
                    tone: ChunkyTone.terracotta,
                    enabled: !sending,
                    onPressed: () async {
                      final email = resetEmailController.text.trim();
                      if (email.isEmpty) {
                        setSheetState(
                          () => sheetError = 'Isi alamat emailmu dulu ya.',
                        );
                        return;
                      }
                      setSheetState(() {
                        sending = true;
                        sheetError = null;
                      });
                      try {
                        await ref
                            .read(authRepositoryProvider)
                            .sendPasswordResetEmail(email);
                        if (!sheetCtx.mounted) return;
                        Navigator.of(sheetCtx).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Tautan reset udah dikirim ke $email. Cek kotak masuk atau spam ya.',
                            ),
                          ),
                        );
                      } catch (e) {
                        if (!sheetCtx.mounted) return;
                        setSheetState(() {
                          sending = false;
                          sheetError = AuthRepository.friendlyError(e);
                        });
                      }
                    },
                    child: Text(
                      sending ? 'Mengirim...' : 'Kirim Tautan Reset',
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        },
      ),
    ).whenComplete(resetEmailController.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      body: StationeryBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Pinned top header (always stays anchored at top)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                    child: Row(
                      children: [
                        const BrbBrandMark(logoHeight: 24, showSubtitle: true),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Ganti tema (Siang/Malam)',
                          onPressed: () =>
                              ref.read(themeModeProvider.notifier).cycleTheme(),
                          icon: Icon(
                            switch (themeMode) {
                              ThemeMode.dark => Icons.dark_mode_rounded,
                              ThemeMode.light => Icons.light_mode_rounded,
                              ThemeMode.system => Icons.brightness_auto_rounded,
                            },
                            color: palette.inkPrimary,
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
                            child: StepProgressPill(currentStep: 1, totalSteps: 3),
                          ),
                          const SizedBox(height: 18),
                          const Center(
                            child: BrbBrandMark(
                              logoHeight: 46,
                              showSubtitle: true,
                              alignment: CrossAxisAlignment.center,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Masuk ke brb!',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sekali masuk, langsung bisa saling ngabarin sama pasanganmu.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 20),
                          PaperCard(
                            child: AutofillGroup(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ChunkyPaperButton(
                                          tone: !_isRegisterMode
                                              ? ChunkyTone.terracotta
                                              : ChunkyTone.paper,
                                          minHeight: 46,
                                          onPressed: _isBusy
                                              ? null
                                              : () => setState(() {
                                                    _isRegisterMode = false;
                                                    _errorText = null;
                                                  }),
                                          child: const Text('Masuk'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: ChunkyPaperButton(
                                          tone: _isRegisterMode
                                              ? ChunkyTone.terracotta
                                              : ChunkyTone.paper,
                                          minHeight: 46,
                                          onPressed: _isBusy
                                              ? null
                                              : () => setState(() {
                                                    _isRegisterMode = true;
                                                    _errorText = null;
                                                  }),
                                          child: const Text('Daftar Baru'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  if (_isRegisterMode) ...[
                                    TextField(
                                      controller: _nameController,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [AutofillHints.name],
                                      decoration: const InputDecoration(
                                        labelText: 'Nama panggilan',
                                        hintText: 'Contoh: Ditto / Bella',
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  TextField(
                                    controller: _emailController,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.email],
                                    decoration: const InputDecoration(
                                      labelText: 'Email',
                                      hintText: 'kamu@email.com',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _passwordController,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: _isRegisterMode
                                        ? const [AutofillHints.newPassword]
                                        : const [AutofillHints.password],
                                    onSubmitted: (_) => _submitEmail(),
                                    decoration: InputDecoration(
                                      labelText: 'Kata sandi',
                                      hintText: 'Minimal 6 karakter',
                                      suffixIcon: IconButton(
                                        tooltip: _obscurePassword
                                            ? 'Tampilkan kata sandi'
                                            : 'Sembunyikan kata sandi',
                                        onPressed: () => setState(
                                          () =>
                                              _obscurePassword = !_obscurePassword,
                                        ),
                                        icon: Icon(
                                          _obscurePassword
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                          size: 20,
                                          color: palette.inkMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!_isRegisterMode)
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                        onPressed: _isBusy
                                            ? null
                                            : _openForgotPasswordSheet,
                                        child: Text(
                                          'Lupa kata sandi?',
                                          style: TextStyle(
                                            color: palette.accentTerracotta,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (_errorText != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      _errorText!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ],
                                  SizedBox(height: _isRegisterMode ? 18 : 10),
                                  ChunkyPaperButton(
                                    tone: ChunkyTone.terracotta,
                                    isMediumHaptic: true,
                                    enabled: !_isBusy,
                                    semanticsLabel: _isRegisterMode
                                        ? 'Daftar akun brb!'
                                        : 'Masuk ke brb!',
                                    onPressed: _submitEmail,
                                    child: Text(
                                      _isBusy
                                          ? 'Sebentar ya...'
                                          : _isRegisterMode
                                          ? 'Buat Akun brb!'
                                          : 'Lanjut',
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const DashedDivider(),
                                  const SizedBox(height: 14),
                                  ChunkyPaperButton(
                                    tone: ChunkyTone.paper,
                                    enabled: !_isBusy,
                                    semanticsLabel: 'Masuk dengan Google',
                                    onPressed: _signInGoogle,
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        GoogleGLogo(size: 18),
                                        SizedBox(width: 10),
                                        Flexible(
                                          child: Text(
                                            'Lanjut dengan Google',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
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
}
