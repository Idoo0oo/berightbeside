import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/features/settings/data/feedback_repository.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:material_ui/material_ui.dart';

class FeedbackSheet extends ConsumerStatefulWidget {
  const FeedbackSheet({
    super.key,
    required this.displayName,
  });

  final String displayName;

  @override
  ConsumerState<FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends ConsumerState<FeedbackSheet> {
  final TextEditingController _messageController = TextEditingController();
  String _category = 'ide';
  bool _isSending = false;
  String? _errorText;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _messageController.text.trim();
    if (text.length < 3) {
      setState(() => _errorText = 'Tulis masukan minimal 3 karakter dulu ya.');
      return;
    }

    setState(() {
      _isSending = true;
      _errorText = null;
    });

    try {
      await ref.read(feedbackRepositoryProvider).sendFeedback(
            category: _category,
            message: text,
            displayName: widget.displayName,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Makasih masukannya, udah kecatat ya.'),
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorText = 'Masukan belum terkirim. Cek sinyal lalu coba lagi ya.',
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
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
                'Kirim Masukan',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Ada bug, ide fitur, atau hal yang kurang nyaman? Tulis aja di sini.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _CategoryChip(
                    label: 'Ide',
                    selected: _category == 'ide',
                    onTap: () => setState(() => _category = 'ide'),
                  ),
                  _CategoryChip(
                    label: 'Bug',
                    selected: _category == 'bug',
                    onTap: () => setState(() => _category = 'bug'),
                  ),
                  _CategoryChip(
                    label: 'Lainnya',
                    selected: _category == 'lainnya',
                    onTap: () => setState(() => _category = 'lainnya'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _messageController,
                maxLines: 4,
                maxLength: 500,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  hintText: 'Tulis masukanmu di sini...',
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 6),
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
                enabled: !_isSending,
                onPressed: _submit,
                child: Text(_isSending ? 'Mengirim...' : 'Kirim Masukan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      backgroundColor: palette.bgPaper,
      selectedColor: palette.accentSage.withValues(alpha: 0.24),
      side: BorderSide(
        color: selected ? palette.accentSage : palette.borderInk,
        width: 1.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (_) => onTap(),
    );
  }
}
