import 'package:kabar/core/theme/kabar_palette.dart';
import 'package:kabar/core/theme/kabar_theme.dart';
import 'package:kabar/shared/widgets/brb_brand_mark.dart';
import 'package:kabar/shared/widgets/chunky_paper_button.dart';
import 'package:kabar/shared/widgets/mochi_cat_widget.dart';
import 'package:kabar/shared/widgets/paper_card.dart';
import 'package:kabar/shared/widgets/stationery_backdrop.dart';
import 'package:material_ui/material_ui.dart';

class WelcomeTourScreen extends StatefulWidget {
  const WelcomeTourScreen({
    super.key,
    required this.onFinish,
  });

  final VoidCallback onFinish;

  @override
  State<WelcomeTourScreen> createState() => _WelcomeTourScreenState();
}

class _WelcomeTourScreenState extends State<WelcomeTourScreen> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextOrFinish() {
    if (_pageIndex < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } else {
      widget.onFinish();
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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Pinned top header
                    Row(
                      children: [
                        const BrbBrandMark(logoHeight: 24, showSubtitle: true),
                        const Spacer(),
                        TextButton(
                          onPressed: widget.onFinish,
                          child: Text(
                            'Lewati',
                            style: TextStyle(
                              color: palette.inkMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: PageView(
                        controller: _pageController,
                        onPageChanged: (index) {
                          setState(() => _pageIndex = index);
                        },
                        children: const [
                          _WelcomeSlideCard(
                            stepLabel: '1 / 3',
                            title: 'Biar sibuk nggak bikin cemas',
                            description:
                                'brb! itu singkatan dari BeRightBeside. Kirim kabar ke pasanganmu sekali ketuk, nggak perlu ngetik panjang.',
                            visual: _SlideOneVisual(),
                          ),
                          _WelcomeSlideCard(
                            stepLabel: '2 / 3',
                            title: 'Cuma 2 cara ngabarin',
                            description:
                                'Pakai Kabar Cepat buat ngabarin sekali ketuk, atau Lagi Sibuk biar dia tahu sampai jam berapa kamu fokus.',
                            visual: _SlideTwoVisual(),
                          ),
                          _WelcomeSlideCard(
                            stepLabel: '3 / 3',
                            title: 'Ditemani Mochi',
                            description:
                                'Mochi nemenin kalian saling ngabarin. Nggak ada streak, nggak ada hukuman kalau lagi sibuk.',
                            visual: _SlideThreeVisual(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(3, (index) {
                        final isActive = index == _pageIndex;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: isActive ? 24 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isActive
                                ? palette.accentTerracotta
                                : palette.borderStrong,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 18),
                    ChunkyPaperButton(
                      tone: ChunkyTone.terracotta,
                      isMediumHaptic: true,
                      semanticsLabel: _pageIndex == 2
                          ? 'Mulai gunakan brb!'
                          : 'Lanjut ke kartu berikutnya',
                      onPressed: _nextOrFinish,
                      child: Text(
                        _pageIndex == 2 ? 'Mulai Sekarang' : 'Lanjut',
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

class _WelcomeSlideCard extends StatelessWidget {
  const _WelcomeSlideCard({
    required this.stepLabel,
    required this.title,
    required this.description,
    required this.visual,
  });

  final String stepLabel;
  final String title;
  final String description;
  final Widget visual;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: PaperCard(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.bgPaper,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: palette.borderInk, width: 1.2),
                ),
                child: Text(
                  stepLabel,
                  style: KabarTheme.monoStamp(
                    context,
                    fontSize: 11,
                    color: palette.inkMuted,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              visual,
              const SizedBox(height: 24),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 10),
              Text(
                description,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: palette.inkMuted,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlideOneVisual extends StatelessWidget {
  const _SlideOneVisual();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 10),
      child: BrbBrandMark(
        logoHeight: 54,
        showSubtitle: true,
        alignment: CrossAxisAlignment.center,
      ),
    );
  }
}

class _SlideTwoVisual extends StatelessWidget {
  const _SlideTwoVisual();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: palette.bgPaper,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.borderInk, width: 1.4),
          ),
          child: Row(
            children: [
              Icon(
                Icons.waving_hand_rounded,
                size: 20,
                color: palette.accentSage,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Kabar Cepat · Masih idup',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              Text(
                '1 tap',
                style: KabarTheme.monoStamp(
                  context,
                  fontSize: 11,
                  color: palette.inkMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: palette.accentTerracotta.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.accentTerracotta, width: 1.4),
          ),
          child: Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 20,
                color: palette.accentTerracotta,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Lagi Sibuk · Fokus kerja',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              Text(
                's/d 17:00',
                style: KabarTheme.monoStamp(
                  context,
                  fontSize: 11,
                  color: palette.accentTerracotta,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SlideThreeVisual extends StatelessWidget {
  const _SlideThreeVisual();

  @override
  Widget build(BuildContext context) {
    return const MochiCatWidget(
      mood: PetMood.happy,
      stage: PetStage.cozy,
      size: 118,
      animateIdle: true,
    );
  }
}
