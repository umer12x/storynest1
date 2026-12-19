import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// True only when running on Flutter Web in a desktop/laptop-width viewport.
/// Mobile apps (Android/iOS) and narrow mobile web viewports return false so
/// their layout stays completely unchanged.
bool isDesktopWebLayout(BuildContext context, {double breakpoint = 840}) {
  return kIsWeb && MediaQuery.of(context).size.width >= breakpoint;
}

/// Centers and constrains [child] cleanly on desktop Web viewports while
/// returning [child] untouched on mobile/Android or narrow viewports.
class WebCenteredContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? desktopPadding;

  const WebCenteredContainer({
    super.key,
    required this.child,
    this.maxWidth = 1160,
    this.desktopPadding,
  });

  @override
  Widget build(BuildContext context) {
    if (!isDesktopWebLayout(context)) return child;
    Widget content = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
    if (desktopPadding != null) {
      content = Padding(padding: desktopPadding!, child: content);
    }
    return content;
  }
}
