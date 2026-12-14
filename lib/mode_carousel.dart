import 'package:flutter/material.dart';

import 'game.dart';

/// The three arcade worlds, in their permanent order.
const arcadeModes = [GameMode.infinite, GameMode.classic, GameMode.merge2048];

/// Holds one world per arcade mode and shows the selected one. The menu picks
/// worlds with buttons, so the pager never scrolls under a finger.
class ModeCarousel extends StatefulWidget {
  const ModeCarousel({
    super.key,
    required this.selected,
    required this.worldBuilder,
    required this.builder,
    this.controlInset = 0,
    this.expansion = 0,
  });

  final int selected;
  final double controlInset;
  final double expansion;
  final Widget Function(BuildContext, int) worldBuilder;
  final Widget Function(BuildContext, Widget worlds, double page) builder;

  @override
  State<ModeCarousel> createState() => ModeCarouselState();
}

class ModeCarouselState extends State<ModeCarousel> {
  late final PageController controller = PageController(
    initialPage: widget.selected,
    viewportFraction: .88,
  );
  double get page =>
      controller.hasClients && controller.position.hasContentDimensions
      ? controller.page ?? widget.selected.toDouble()
      : widget.selected.toDouble();

  @override
  void didUpdateWidget(covariant ModeCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && controller.hasClients) {
          controller.jumpToPage(widget.selected);
        }
      });
    }
  }

  /// Centers a world before the next frame paints.
  void jumpTo(int index) {
    if (controller.hasClients) controller.jumpToPage(index);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => widget.builder(
      context,
      LayoutBuilder(
        builder: (context, bounds) => OverflowBox(
          minWidth: bounds.maxWidth * (1 + widget.expansion * (1 / .88 - 1)),
          maxWidth: bounds.maxWidth * (1 + widget.expansion * (1 / .88 - 1)),
          child: PageView.builder(
            key: const ValueKey('mode-worlds'),
            controller: controller,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: arcadeModes.length,
            itemBuilder: (context, index) {
              final distance = (page - index).clamp(-1.0, 1.0);
              final reduced = MediaQuery.disableAnimationsOf(context);
              return LayoutBuilder(
                builder: (context, bounds) {
                  final boardWidth =
                      ((bounds.maxHeight - widget.controlInset) *
                              BalanceGame.width /
                              BalanceGame.height)
                          .clamp(0.0, bounds.maxWidth);
                  final inset = (bounds.maxWidth - boardWidth) / 2 + 24;
                  return ClipRect(
                    child: Transform.translate(
                      offset: Offset(distance * inset, 0),
                      child: Transform.scale(
                        scale: reduced ? 1 : 1 - distance.abs() * .055,
                        child: Opacity(
                          opacity: 1 - distance.abs() * .35,
                          child: ExcludeSemantics(
                            excluding: index != widget.selected,
                            child: widget.worldBuilder(context, index),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
      page,
    ),
  );
}
