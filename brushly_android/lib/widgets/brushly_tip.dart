import 'package:material_ui/material_ui.dart';

/// Reusable long-press explanation wrapper: holding any tool or control
/// displays a clear title + description without interfering with normal taps.
class BrushlyTip extends StatelessWidget {
  const BrushlyTip({
    super.key,
    required this.title,
    required this.description,
    required this.child,
    this.preferBelow = false,
  });

  final String title;
  final String description;
  final Widget child;
  final bool preferBelow;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '$title — $description',
      triggerMode: TooltipTriggerMode.longPress,
      preferBelow: preferBelow,
      waitDuration: const Duration(milliseconds: 300),
      showDuration: const Duration(seconds: 4),
      enableFeedback: true,
      child: child,
    );
  }
}
