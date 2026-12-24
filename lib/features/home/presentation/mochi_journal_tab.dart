import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/features/home/domain/check_in_models.dart';
import 'package:kabar/features/home/presentation/home_controller.dart';
import 'package:kabar/features/photos/presentation/polaroid_gallery_section.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/dashed_divider.dart';
import 'package:kabar/shared/widgets/kabar_icon_mapper.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:material_ui/material_ui.dart';

class MochiJournalTab extends ConsumerStatefulWidget {
  const MochiJournalTab({
    super.key,
    required this.onOpenSettings,
    this.coupleId,
    this.uid,
    this.isLiveSession = false,
  });

  final VoidCallback onOpenSettings;
  final String? coupleId;
  final String? uid;
  final bool isLiveSession;

  @override
  ConsumerState<MochiJournalTab> createState() => _MochiJournalTabState();
}

class _MochiJournalTabState extends ConsumerState<MochiJournalTab> {
  final TextEditingController _petNameController = TextEditingController();
  bool _isEditingName = false;
  int _sectionIndex = 0; // 0 = Catatan Hari Ini, 1 = Galeri Foto Polaroid

  @override
  void dispose() {
    _petNameController.dispose();
    super.dispose();
  }

  void _startEditingName(String currentName) {
    _petNameController.text = currentName;
    setState(() => _isEditingName = true);
  }

  Future<void> _savePetName() async {
    final clean = _petNameController.text.trim();
    if (clean.isEmpty) return;
    await ref.read(homeControllerProvider.notifier).renamePet(clean);
    if (!mounted) return;
    setState(() => _isEditingName = false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final state = ref.watch(homeControllerProvider);
    final notifier = ref.read(homeControllerProvider.notifier);
    final stage = state.petStage;

    final stageLabel = switch (stage) {
      PetStage.kitten => 'Tahap 1 · ${state.petName} Kecil',
      PetStage.cozy => 'Tahap 2 · ${state.petName} Hangat',
      PetStage.bloom => 'Tahap 3 · ${state.petName} Mekar',
    };

    final nextMilestone = switch (stage) {
      PetStage.kitten => 15,
      PetStage.cozy => 50,
      PetStage.bloom => 50,
    };

    final stageProgress = stage == PetStage.bloom
        ? 1.0
        : (state.totalCheckIns / nextMilestone).clamp(0.0, 1.0);

    final visibleEvents = state.todayEvents.take(5).toList();

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pinned header matching Tab 1
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 10, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${state.petName} & Hari Ini',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Pengaturan',
                      onPressed: widget.onOpenSettings,
                      icon: Icon(
                        Icons.settings_outlined,
                        color: palette.inkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [

                // Open-canvas Mochi sanctuary (no heavy stat card box)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: MochiCatWidget(
                          mood: state.petMood,
                          stage: stage,
                          petName: state.petName,
                          pose: state.petPoseOverride,
                          size: 132,
                          animateIdle: true,
                          onTap: notifier.petMochiCat,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (_isEditingName)
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _petNameController,
                                autofocus: true,
                                maxLength: 18,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _savePetName(),
                                decoration: const InputDecoration(
                                  counterText: '',
                                  labelText: 'Nama kucing kalian',
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 84,
                              child: ChunkyPaperButton(
                                tone: ChunkyTone.sage,
                                minHeight: 48,
                                onPressed: _savePetName,
                                child: const Text('Simpan'),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Batal',
                              onPressed: () =>
                                  setState(() => _isEditingName = false),
                              icon: Icon(
                                Icons.close_rounded,
                                color: palette.inkMuted,
                              ),
                            ),
                          ],
                        )
                      else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                state.petName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.headlineSmall,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Ganti nama ${state.petName}',
                              onPressed: () => _startEditingName(state.petName),
                              icon: Icon(
                                Icons.edit_outlined,
                                size: 18,
                                color: palette.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      Text(
                        '"${KabarIconMapper.cleanUiText(state.petSpeech)}"',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: palette.inkPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$stageLabel · Ketuk ${state.petName} buat nyapa',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'MOOD MOCHI',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                          Text(
                            '${state.petVitality}%',
                            style: KabarTheme.monoStamp(context, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          value: (state.petVitality / 100).clamp(0.0, 1.0),
                          backgroundColor: palette.bgPaper,
                          color: palette.accentTerracotta,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'TOTAL KABAR',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                          Text(
                            stage == PetStage.bloom
                                ? '${state.totalCheckIns} kabar (Mekar)'
                                : '${state.totalCheckIns} / $nextMilestone kabar',
                            style: KabarTheme.monoStamp(context, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          value: stageProgress,
                          backgroundColor: palette.bgPaper,
                          color: palette.accentSage,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Segmented toggle: Catatan Hari Ini | Galeri Foto (keeps 2-tab calm navigation!)
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: palette.bgPaper,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.borderInk, width: 1.3),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SectionSegmentChip(
                          label: 'Catatan',
                          icon: Icons.menu_book_rounded,
                          selected: _sectionIndex == 0,
                          onTap: () => setState(() => _sectionIndex = 0),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _SectionSegmentChip(
                          label: 'Galeri Foto',
                          icon: Icons.photo_library_outlined,
                          selected: _sectionIndex == 1,
                          onTap: () => setState(() => _sectionIndex = 1),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                if (_sectionIndex == 0)
                  PaperCard(
                    isSecondary: true,
                    borderRadius: 18,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: visibleEvents.isEmpty
                        ? Text(
                            'Hari ini belum ada catatan. Kirim satu Kabar Cepat dari tab Utama ya.',
                            style: Theme.of(context).textTheme.bodySmall,
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < visibleEvents.length; i++) ...[
                                if (i > 0)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8),
                                    child: DashedDivider(),
                                  ),
                                _JournalTimelineRow(event: visibleEvents[i]),
                              ],
                            ],
                          ),
                  )
                else
                  PolaroidGallerySection(
                    coupleId: widget.coupleId,
                    myUid: widget.uid,
                    isLiveSession: widget.isLiveSession,
                  ),
                    ],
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

class _SectionSegmentChip extends StatelessWidget {
  const _SectionSegmentChip({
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
        color: selected ? palette.bgElevated : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: selected
                  ? Border.all(color: palette.borderInk, width: 1.2)
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? palette.accentTerracotta : palette.inkMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: selected ? palette.inkPrimary : palette.inkMuted,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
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

class _JournalTimelineRow extends StatelessWidget {
  const _JournalTimelineRow({required this.event});

  final JournalEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Text(
          event.timestampLabel,
          style: KabarTheme.monoStamp(
            context,
            fontSize: 12,
            color: palette.inkMuted,
          ),
        ),
        const SizedBox(width: 10),
        Icon(
          KabarIconMapper.iconFor(event.emoji),
          size: 16,
          color: palette.accentTerracotta,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${event.actorLabel} · ${KabarIconMapper.cleanUiText(event.text)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.inkPrimary,
                ),
          ),
        ),
      ],
    );
  }
}
