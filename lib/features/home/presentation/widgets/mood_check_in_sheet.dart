import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:material_ui/material_ui.dart';

class _MoodOption {
  const _MoodOption({
    required this.label,
    required this.defaultPushBody,
    required this.icon,
  });

  final String label;
  final String defaultPushBody;
  final IconData icon;
}

const List<_MoodOption> _moodOptions = [
  _MoodOption(
    label: 'Lagi sedih',
    defaultPushBody: 'Butuh ditemenin sebentar ya.',
    icon: Icons.favorite_border_rounded,
  ),
  _MoodOption(
    label: 'Lagi kecewa',
    defaultPushBody: 'Lagi kepikiran, pengen ngobrol bentar.',
    icon: Icons.cloud_outlined,
  ),
  _MoodOption(
    label: 'Capek banget',
    defaultPushBody: 'Hari ini agak berat, butuh semangat.',
    icon: Icons.nights_stay_outlined,
  ),
  _MoodOption(
    label: 'Butuh didengerin',
    defaultPushBody: 'Kalau lagi senggang, temenin aku bentar ya.',
    icon: Icons.chat_bubble_outline_rounded,
  ),
];

class MoodCheckInSheet extends ConsumerStatefulWidget {
  const MoodCheckInSheet({
    super.key,
    required this.partnerName,
  });

  final String partnerName;

  @override
  ConsumerState<MoodCheckInSheet> createState() => _MoodCheckInSheetState();
}

class _MoodCheckInSheetState extends ConsumerState<MoodCheckInSheet> {
  final TextEditingController _noteController = TextEditingController();
  int _selectedIndex = 0;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    final picked = _moodOptions[_selectedIndex];
    final note = _noteController.text.trim();
    ref.read(homeControllerProvider.notifier).sendMoodCheckIn(
          moodLabel: picked.label,
          defaultPushBody: picked.defaultPushBody,
          note: note.isEmpty ? null : note,
        );
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Sudah dikabari ke ${widget.partnerName}.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final picked = _moodOptions[_selectedIndex];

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
                'Lagi gimana rasanya?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Biar ${widget.partnerName} langsung ngeh dan bisa nemenin kamu.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < _moodOptions.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _MoodOptionChip(
                        option: _moodOptions[i],
                        selected: _selectedIndex == i,
                        onTap: () => setState(() => _selectedIndex = i),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MoodOptionChip(
                        option: _moodOptions[i + 1],
                        selected: _selectedIndex == i + 1,
                        onTap: () => setState(() => _selectedIndex = i + 1),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _noteController,
                maxLength: 120,
                maxLines: 2,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  counterText: '',
                  labelText: 'Catatan singkat (opsional)',
                  hintText: picked.defaultPushBody,
                ),
              ),
              const SizedBox(height: 16),
              ChunkyPaperButton(
                tone: ChunkyTone.blush,
                isMediumHaptic: true,
                onPressed: _submit,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.favorite_border_rounded, size: 18),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Kirim ke ${widget.partnerName}',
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
    );
  }
}

class _MoodOptionChip extends StatelessWidget {
  const _MoodOptionChip({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _MoodOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: selected
          ? palette.accentBlush.withValues(alpha: 0.35)
          : palette.bgElevated,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? palette.accentTerracotta : palette.borderInk,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Icon(
                option.icon,
                size: 18,
                color: selected ? palette.accentTerracotta : palette.inkMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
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
}
