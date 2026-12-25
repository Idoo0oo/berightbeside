import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';
import 'package:material_ui/material_ui.dart';

class EditPresetsSheet extends ConsumerStatefulWidget {
  const EditPresetsSheet({super.key, this.maxPingPresets = 8});

  final int maxPingPresets;

  @override
  ConsumerState<EditPresetsSheet> createState() => _EditPresetsSheetState();
}

class _EditPresetsSheetState extends ConsumerState<EditPresetsSheet> {
  final TextEditingController _labelController = TextEditingController();
  String _selectedIconKey = 'spark';
  bool _isBusyTab = false;

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _addPreset() async {
    final state = ref.read(homeControllerProvider);
    final isFull = _isBusyTab
        ? state.headsUpPresets.length >= 6
        : state.pingPresets.length >= widget.maxPingPresets;
    if (isFull) return;

    final label = KabarIconMapper.cleanUiText(_labelController.text);
    if (label.isEmpty) return;

    final notifier = ref.read(homeControllerProvider.notifier);
    if (_isBusyTab) {
      await notifier.addHeadsUpPreset(
        iconKey: _selectedIconKey,
        label: label,
      );
    } else {
      await notifier.addPingPreset(
        iconKey: _selectedIconKey,
        label: label,
        maxCount: widget.maxPingPresets,
      );
    }
    _labelController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final state = ref.watch(homeControllerProvider);
    final isAtLimit = _isBusyTab
        ? state.headsUpPresets.length >= 6
        : state.pingPresets.length >= widget.maxPingPresets;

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
                'Atur Tombol Kabar',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Bikin kalimat santai versi kalian berdua.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ChunkyPaperButton(
                      tone: !_isBusyTab ? ChunkyTone.terracotta : ChunkyTone.paper,
                      minHeight: 46,
                      onPressed: () => setState(() => _isBusyTab = false),
                      child: Text(
                        'Cepat (${state.pingPresets.length}/${widget.maxPingPresets})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChunkyPaperButton(
                      tone: _isBusyTab ? ChunkyTone.terracotta : ChunkyTone.paper,
                      minHeight: 46,
                      onPressed: () => setState(() => _isBusyTab = true),
                      child: Text(
                        'Sibuk (${state.headsUpPresets.length}/6)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('PILIH IKON', style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: KabarIconMapper.curatedOptions.map((opt) {
                  final selected = _selectedIconKey == opt.key;
                  return Tooltip(
                    message: opt.label,
                    child: Semantics(
                      button: true,
                      selected: selected,
                      label: 'Ikon ${opt.label}',
                      child: Material(
                        color: selected
                            ? palette.accentTerracotta.withValues(alpha: 0.18)
                            : palette.bgPaper,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => setState(() => _selectedIconKey = opt.key),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? palette.accentTerracotta
                                    : palette.borderInk,
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              opt.icon,
                              size: 20,
                              color: selected
                                  ? palette.accentTerracotta
                                  : palette.inkPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _labelController,
                enabled: !isAtLimit,
                maxLength: 28,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addPreset(),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: _isBusyTab
                      ? 'Contoh: Lagi olahraga'
                      : 'Contoh: Baru bangun',
                ),
              ),
              const SizedBox(height: 10),
              ChunkyPaperButton(
                tone: ChunkyTone.sage,
                minHeight: 48,
                enabled: !isAtLimit,
                onPressed: isAtLimit ? null : _addPreset,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isAtLimit) ...[
                      const Icon(Icons.add_rounded, size: 18),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        isAtLimit
                            ? (_isBusyTab
                                ? 'Sudah penuh (6/6)'
                                : 'Sudah penuh (${widget.maxPingPresets}/${widget.maxPingPresets})')
                            : 'Tambah Pilihan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (!_isBusyTab)
                ...state.pingPresets.map(
                  (preset) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      KabarIconMapper.iconFor(preset.emoji),
                      size: 20,
                      color: palette.accentTerracotta,
                    ),
                    title: Text(KabarIconMapper.cleanUiText(preset.label)),
                    trailing: state.pingPresets.length > 2
                        ? IconButton(
                            tooltip: 'Hapus pilihan',
                            onPressed: () => ref
                                .read(homeControllerProvider.notifier)
                                .removePingPreset(preset.id),
                            icon: Icon(
                              Icons.close_rounded,
                              color: palette.inkMuted,
                            ),
                          )
                        : null,
                  ),
                )
              else
                ...state.headsUpPresets.map(
                  (preset) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      KabarIconMapper.iconFor(preset.emoji),
                      size: 20,
                      color: palette.accentSage,
                    ),
                    title: Text(KabarIconMapper.cleanUiText(preset.label)),
                    trailing: state.headsUpPresets.length > 2
                        ? IconButton(
                            tooltip: 'Hapus pilihan',
                            onPressed: () => ref
                                .read(homeControllerProvider.notifier)
                                .removeHeadsUpPreset(preset.id),
                            icon: Icon(
                              Icons.close_rounded,
                              color: palette.inkMuted,
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
