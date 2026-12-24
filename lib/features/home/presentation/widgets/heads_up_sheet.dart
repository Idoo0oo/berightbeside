import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';
import 'package:material_ui/material_ui.dart';

class HeadsUpSheet extends ConsumerStatefulWidget {
  const HeadsUpSheet({super.key});

  @override
  ConsumerState<HeadsUpSheet> createState() => _HeadsUpSheetState();
}

class _HeadsUpSheetState extends ConsumerState<HeadsUpSheet> {
  final TextEditingController _noteController = TextEditingController();
  late HeadsUpPreset _selectedPreset;
  DateTime _selectedEta = DateTime.now().add(const Duration(hours: 2));
  String _selectedChipKey = '+2h';

  @override
  void initState() {
    super.initState();
    final presets = ref.read(homeControllerProvider).headsUpPresets;
    _selectedPreset = presets.first;
    _applyDefaultMinutes(_selectedPreset.defaultMinutes);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _applyDefaultMinutes(int minutes) {
    _selectedEta = DateTime.now().add(Duration(minutes: minutes));
    _selectedChipKey = switch (minutes) {
      30 => '+30m',
      60 => '+1h',
      120 => '+2h',
      _ => 'preset',
    };
  }

  void _selectDuration(String key, Duration duration) {
    setState(() {
      _selectedChipKey = key;
      _selectedEta = DateTime.now().add(duration);
    });
  }

  void _selectFixedHour(String key, int hour) {
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, hour, 0);
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    setState(() {
      _selectedChipKey = key;
      _selectedEta = target;
    });
  }

  Future<void> _pickCustomTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedEta),
    );
    if (picked == null || !mounted) return;
    final now = DateTime.now();
    var target = DateTime(
      now.year,
      now.month,
      now.day,
      picked.hour,
      picked.minute,
    );
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    setState(() {
      _selectedChipKey = 'custom';
      _selectedEta = target;
    });
  }

  bool get _isTomorrow {
    final now = DateTime.now();
    return _selectedEta.year != now.year ||
        _selectedEta.month != now.month ||
        _selectedEta.day != now.day;
  }

  String get _etaFormatted {
    final h = _selectedEta.hour.toString().padLeft(2, '0');
    final m = _selectedEta.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String get _etaStamp =>
      _isTomorrow ? 'besok · s/d $_etaFormatted' : 's/d $_etaFormatted';

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final presets = ref.watch(
      homeControllerProvider.select((s) => s.headsUpPresets),
    );
    final selectedLabel = KabarIconMapper.cleanUiText(_selectedPreset.label);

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
                'Lagi sibuk dulu',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Kasih tahu sampai jam berapa biar dia nggak nebak-nebak.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Text('LAGI APA', style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: presets.map((preset) {
                  final isSelected = preset.id == _selectedPreset.id;
                  return ChoiceChip(
                    avatar: Icon(
                      KabarIconMapper.iconFor(preset.emoji),
                      size: 16,
                      color: isSelected ? palette.accentSage : palette.inkMuted,
                    ),
                    label: Text(KabarIconMapper.cleanUiText(preset.label)),
                    selected: isSelected,
                    showCheckmark: false,
                    backgroundColor: palette.bgPaper,
                    selectedColor: palette.accentSage.withValues(alpha: 0.24),
                    side: BorderSide(
                      color: isSelected ? palette.accentSage : palette.borderInk,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    onSelected: (_) {
                      setState(() {
                        _selectedPreset = preset;
                        _applyDefaultMinutes(preset.defaultMinutes);
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'KABAR LAGI SEKITAR',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _etaStamp,
                    style: KabarTheme.monoStamp(
                      context,
                      fontSize: 13,
                      color: palette.accentTerracotta,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _EtaChip(
                    label: '+30 mnt',
                    selected: _selectedChipKey == '+30m',
                    onTap: () =>
                        _selectDuration('+30m', const Duration(minutes: 30)),
                  ),
                  _EtaChip(
                    label: '+1 jam',
                    selected: _selectedChipKey == '+1h',
                    onTap: () => _selectDuration('+1h', const Duration(hours: 1)),
                  ),
                  _EtaChip(
                    label: '+2 jam',
                    selected: _selectedChipKey == '+2h',
                    onTap: () => _selectDuration('+2h', const Duration(hours: 2)),
                  ),
                  _EtaChip(
                    label: 's/d 17:00',
                    selected: _selectedChipKey == '17',
                    onTap: () => _selectFixedHour('17', 17),
                  ),
                  _EtaChip(
                    label: 's/d 21:00',
                    selected: _selectedChipKey == '21',
                    onTap: () => _selectFixedHour('21', 21),
                  ),
                  _EtaChip(
                    label: 'Pilih jam...',
                    selected: _selectedChipKey == 'custom',
                    onTap: _pickCustomTime,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _noteController,
                maxLength: 60,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  counterText: '',
                  labelText: 'Catatan singkat (opsional)',
                  hintText: 'Contoh: Baterai tinggal 10%, lagi di bengkel',
                ),
              ),
              const SizedBox(height: 18),
              ChunkyPaperButton(
                tone: ChunkyTone.terracotta,
                isMediumHaptic: true,
                semanticsLabel: 'Kirim kabar lagi sibuk ke pasangan',
                onPressed: () {
                  final cleanNote =
                      KabarIconMapper.cleanUiText(_noteController.text);
                  ref.read(homeControllerProvider.notifier).startHeadsUp(
                        emoji: _selectedPreset.emoji,
                        label: selectedLabel,
                        eta: _selectedEta,
                        note: cleanNote.isEmpty ? null : cleanNote,
                      );
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Udah dikabarin: $selectedLabel $_etaStamp.',
                      ),
                    ),
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      KabarIconMapper.iconFor(_selectedPreset.emoji),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Kabarin: $selectedLabel $_etaStamp',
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

class _EtaChip extends StatelessWidget {
  const _EtaChip({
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
      label: Text(
        label,
        style: KabarTheme.monoStamp(
          context,
          fontSize: 12,
          color: palette.inkPrimary,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: palette.bgPaper,
      selectedColor: palette.accentHoney.withValues(alpha: 0.35),
      side: BorderSide(
        color: selected ? palette.accentHoneyLip : palette.borderInk,
        width: 1.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (_) => onTap(),
    );
  }
}
