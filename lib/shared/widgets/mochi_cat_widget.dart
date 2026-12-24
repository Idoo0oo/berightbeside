import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

enum PetMood { happy, calm, sleepy, lonely }

enum PetStage { kitten, cozy, bloom }

enum MochiPose {
  wave,
  love,
  loaf,
  jump,
  peek,
  sleep,
  boba,
  music,
  think,
  grumpy,
}

PetStage petStageFromCheckIns(int totalCheckIns) {
  if (totalCheckIns >= 50) return PetStage.bloom;
  if (totalCheckIns >= 15) return PetStage.cozy;
  return PetStage.kitten;
}

MochiPose defaultPoseForMood(PetMood mood) {
  return switch (mood) {
    PetMood.happy => MochiPose.jump,
    PetMood.calm => MochiPose.loaf,
    PetMood.sleepy => MochiPose.sleep,
    PetMood.lonely => MochiPose.peek,
  };
}

/// Hand-drawn Mochi Cat sprite widget with 10 poses and high-contrast variants
/// (Espresso cat in Light Mode, Cream cat in Dark Mode).
class MochiCatWidget extends StatefulWidget {
  const MochiCatWidget({
    super.key,
    required this.mood,
    this.stage = PetStage.kitten,
    this.petName = 'Mochi',
    this.pose,
    this.size = 64,
    this.animateIdle = false,
    this.onTap,
  });

  final PetMood mood;
  final PetStage stage;
  final String petName;
  final MochiPose? pose;
  final double size;
  final bool animateIdle;
  final VoidCallback? onTap;

  @override
  State<MochiCatWidget> createState() => _MochiCatWidgetState();
}

class _MochiCatWidgetState extends State<MochiCatWidget>
    with TickerProviderStateMixin {
  late final AnimationController _tapController;
  late final Animation<double> _bounce;
  AnimationController? _idleController;

  @override
  void initState() {
    super.initState();
    _tapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _bounce = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.10), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.10, end: 0.96), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.96, end: 1.0), weight: 30),
    ]).animate(CurvedAnimation(parent: _tapController, curve: Curves.easeOut));

    if (widget.animateIdle) {
      _idleController = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2800),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = _idleController;
    if (controller == null) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
    } else if (!controller.isAnimating) {
      controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _idleController?.dispose();
    _tapController.dispose();
    super.dispose();
  }

  void _handleTap() {
    HapticFeedback.selectionClick();
    _tapController.forward(from: 0);
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activePose = widget.pose ?? defaultPoseForMood(widget.mood);
    // High-contrast pairing: Cream cat on Dark Mode, Espresso cat on Light Mode
    final colorVariant = isDark ? 'cream' : 'espresso';
    final assetPath = 'assets/images/mochi/${colorVariant}_${activePose.name}.svg';

    Widget art = RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: SvgPicture.asset(
          assetPath,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
        ),
      ),
    );

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_idleController != null && !reduceMotion) {
      art = AnimatedBuilder(
        animation: _idleController!,
        builder: (context, child) {
          final dy = math.sin(_idleController!.value * math.pi) * -3.0;
          return Transform.translate(offset: Offset(0, dy), child: child);
        },
        child: art,
      );
    }

    final stageIndo = switch (widget.stage) {
      PetStage.kitten => 'tahap kecil',
      PetStage.cozy => 'tahap hangat',
      PetStage.bloom => 'tahap mekar',
    };
    final moodIndo = switch (widget.mood) {
      PetMood.happy => 'senang',
      PetMood.calm => 'tenang',
      PetMood.sleepy => 'mengantuk',
      PetMood.lonely => 'menunggu kabar',
    };
    final tapHint = widget.onTap != null ? ' Ketuk untuk menyapa.' : '';

    return Semantics(
      button: widget.onTap != null,
      label: '${widget.petName} $stageIndo sedang $moodIndo.$tapHint',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap != null ? _handleTap : null,
        child: ScaleTransition(scale: _bounce, child: art),
      ),
    );
  }
}
