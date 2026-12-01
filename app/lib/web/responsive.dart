import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

// Which of the two web layouts to draw. Desktop browsers always get the
// desktop layout, whatever the window size; the mobile layout (bottom menu,
// one column) is only for phones and tablets.

/// Below this width a phone or tablet gets the mobile layout; a wider tablet
/// has room for the desktop layout (`WebShell.minWidth`).
const double mobileMaxWidth = 1200;

/// Below this width a mobile device is treated as a phone.
const double phoneMaxWidth = 600;

/// A phone or tablet too narrow for the desktop layout. On the web
/// [defaultTargetPlatform] is the visitor's operating system as the browser
/// reports it ("Request desktop site" reports a desktop).
bool isMobileLayout(BuildContext context) =>
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) &&
    MediaQuery.sizeOf(context).width < mobileMaxWidth;

/// A phone held upright: tightest spacing, full-screen dialogs.
bool isPhoneLayout(BuildContext context) =>
    isMobileLayout(context) && MediaQuery.sizeOf(context).width < phoneMaxWidth;

/// Padding around a page's content: [desktop] unless the layout is mobile.
EdgeInsets pagePadding(BuildContext context, EdgeInsets desktop) {
  if (!isMobileLayout(context)) return desktop;
  return isPhoneLayout(context)
      ? const EdgeInsets.fromLTRB(16, 16, 16, 28)
      : const EdgeInsets.fromLTRB(24, 20, 24, 32);
}

/// Space around a dialog: none on phones (the dialog fills the screen).
EdgeInsets dialogInset(BuildContext context) {
  if (!isMobileLayout(context)) return const EdgeInsets.all(40);
  return isPhoneLayout(context) ? EdgeInsets.zero : const EdgeInsets.all(16);
}

/// Dialog outline: [desktop] unless the dialog fills a phone's screen.
ShapeBorder dialogShape(BuildContext context, ShapeBorder desktop) =>
    isPhoneLayout(context) ? const RoundedRectangleBorder() : desktop;

/// Largest dialog size: [desktop] unless the dialog fills a phone's screen.
BoxConstraints dialogConstraints(
  BuildContext context,
  BoxConstraints desktop,
) => isPhoneLayout(context) ? const BoxConstraints.expand() : desktop;

/// Padding inside a dialog: [desktop] unless it fills a phone's screen.
EdgeInsets dialogPadding(BuildContext context, EdgeInsets desktop) =>
    isPhoneLayout(context)
    ? const EdgeInsets.fromLTRB(16, 12, 16, 28) +
          EdgeInsets.only(top: MediaQuery.paddingOf(context).top)
    : desktop;

/// A row of chips that scrolls sideways (mobile).
class ChipStrip extends StatelessWidget {
  const ChipStrip({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
  });

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: padding,
      child: Row(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            child,
          ],
        ],
      ),
    );
  }
}

/// Panel that slides up from the bottom (mobile).
Future<void> showMobileSheet(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: builder,
    );
