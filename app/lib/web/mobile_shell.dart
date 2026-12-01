import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../widgets/common.dart';
import 'responsive.dart';
import 'web_shell.dart';
import 'widgets/tavily_terminal.dart';
import 'widgets/web_ui.dart';

/// Skeleton of the web UI on phones and tablets: bar on top, page in the
/// middle, menu at the bottom (the desktop's left menu). The pages are the
/// same ones [WebShell] shows on desktop, in their mobile layout.
class MobileShell extends StatelessWidget {
  const MobileShell({
    super.key,
    required this.bannersBuilder,
    required this.actions,
    required this.pageBuilder,
  });

  /// Notices under the top bar (server offline, debug mode).
  final List<Widget> Function() bannersBuilder;

  /// Buttons at the right end of the top bar.
  final List<Widget> actions;

  final Widget Function(int index) pageBuilder;

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final terminal = TavilyTerminal.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([state, terminal]),
      builder: (context, _) {
        final index = state.navIndex;
        // An open chat needs the height; its own header replaces the bar.
        final inChat =
            index == AppState.navChat &&
            state.isLive &&
            state.activeThreadId != null;
        // The browser's back button closes the terminal, then goes home.
        return PopScope(
          canPop: index == AppState.navHome && !terminal.open,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            terminal.open ? terminal.toggle() : state.goTo(AppState.navHome);
          },
          child: Scaffold(
            backgroundColor: AppColors.background,
            bottomNavigationBar: _BottomNav(currentIndex: index),
            body: SafeArea(
              bottom: false,
              child: Stack(
                children: [
                  Column(
                    children: [
                      if (!inChat)
                        _TopBar(
                          page: WebShell.pages[index],
                          home: index == AppState.navHome,
                          actions: [
                            if (index != AppState.navDiscover)
                              CircleIconButton(
                                icon: Icons.search_rounded,
                                size: 40,
                                onTap: () => state.goTo(AppState.navDiscover),
                              ),
                            const TavilyTerminalButton(compact: true),
                            ...actions,
                          ],
                        ),
                      ...bannersBuilder(),
                      if (index == AppState.navFeed) const _CategoryTabs(),
                      Expanded(
                        // Reading text follows the text size in Settings.
                        child: MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            textScaler: TextScaler.linear(state.fontScale),
                          ),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            // A short page starts at the top, not in the middle.
                            layoutBuilder: (current, previous) => Stack(
                              fit: StackFit.expand,
                              children: [...previous, ?current],
                            ),
                            child: KeyedSubtree(
                              key: ValueKey(index),
                              child: pageBuilder(index),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Positioned.fill(child: TavilyOverlay()),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Logo on the home page, the page's title elsewhere.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.page,
    required this.home,
    required this.actions,
  });

  final WebPage page;
  final bool home;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: home
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const WofLogo(fontSize: 22),
                      Text(
                        greetingLine(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          color: AppColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  )
                : Text(
                    // "Profile & Settings" does not fit next to the buttons.
                    page.title.split(' & ').first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.playfairDisplay(
                      color: AppColors.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
          ),
          for (final action in actions) ...[const SizedBox(width: 8), action],
        ],
      ),
    );
  }
}

/// WOF Feed's category tabs (under "WOF Feed" in the desktop menu).
class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs();

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    if (state.interests.isEmpty) return const SizedBox.shrink();
    String label(String name, String? category) {
      final n = state.feed.isEmpty ? 0 : state.unreadCount(category);
      return n == 0 ? name : '$name  ${n > 99 ? '99+' : n}';
    }

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: ChipStrip(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          PillButton(
            label: label('All', null),
            selected: state.feedCategory == null,
            dense: true,
            onTap: () => state.openFeed(null),
          ),
          for (final category in state.interests)
            PillButton(
              label: label(category, category),
              selected: state.feedCategory == category,
              dense: true,
              onTap: () => state.openFeed(category),
            ),
        ],
      ),
    );
  }
}

/// The desktop's left menu as a bottom bar. Offline sessions have five pages
/// and all of them fit; live sessions have seven, so the last ones are under
/// "More".
class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.currentIndex});

  final int currentIndex;

  static const _offlineTabs = [
    AppState.navHome,
    AppState.navFeed,
    AppState.navDiscover,
    AppState.navResearch,
    AppState.navProfile,
  ];
  static const _liveTabs = [
    AppState.navHome,
    AppState.navFeed,
    AppState.navChat,
    AppState.navDiscover,
  ];
  static const _liveMore = [
    AppState.navResearch,
    AppState.navSites,
    AppState.navProfile,
  ];

  static String _label(int index) => switch (index) {
    AppState.navFeed => 'Feed',
    AppState.navChat => 'WAI',
    AppState.navProfile => 'Profile',
    _ => WebShell.pages[index].label,
  };

  static int _badge(int index) {
    final state = AppState.instance;
    return switch (index) {
      AppState.navFeed => state.feed.isEmpty ? 0 : state.unreadCount(null),
      AppState.navResearch => state.researchingCount,
      _ => 0,
    };
  }

  void _open(int index) {
    final state = AppState.instance;
    if (TavilyTerminal.instance.open) TavilyTerminal.instance.toggle();
    // Like the desktop menu, "Feed" opens all categories.
    index == AppState.navFeed ? state.openFeed(null) : state.goTo(index);
  }

  @override
  Widget build(BuildContext context) {
    final live = AppState.instance.isLive;
    final inMore = live && _liveMore.contains(currentIndex);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 4),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SizedBox(
              height: 58,
              child: Row(
                children: [
                  for (final i in live ? _liveTabs : _offlineTabs)
                    Expanded(
                      child: _NavItem(
                        icon: i == currentIndex
                            ? WebShell.pages[i].activeIcon
                            : WebShell.pages[i].icon,
                        label: _label(i),
                        selected: i == currentIndex,
                        badge: _badge(i),
                        onTap: () => _open(i),
                      ),
                    ),
                  if (live)
                    Expanded(
                      child: _NavItem(
                        icon: inMore
                            ? WebShell.pages[currentIndex].activeIcon
                            : Icons.menu_rounded,
                        label: 'More',
                        selected: inMore,
                        badge: _badge(AppState.navResearch),
                        onTap: () => _showMore(context),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showMore(BuildContext context) {
    showMobileSheet(
      context,
      (context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SheetHandle(),
            for (final i in _liveMore)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  selected: i == currentIndex,
                  selectedTileColor: AppColors.surfaceAlt,
                  leading: Icon(
                    i == currentIndex
                        ? WebShell.pages[i].activeIcon
                        : WebShell.pages[i].icon,
                    color: i == currentIndex
                        ? AppColors.accentLight
                        : AppColors.iconMuted,
                  ),
                  title: Text(
                    WebShell.pages[i].label,
                    style: GoogleFonts.inter(
                      color: i == currentIndex
                          ? AppColors.accentLight
                          : AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: _badge(i) > 0 ? _Badge(_badge(i)) : null,
                  onTap: () {
                    Navigator.of(context).pop();
                    _open(i);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.accentLight : AppColors.iconMuted;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkResponse(
          onTap: onTap,
          radius: 36,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, size: 24, color: color),
                  if (badge > 0)
                    Positioned(left: 14, top: -5, child: _Badge(badge)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                style: GoogleFonts.inter(
                  color: color,
                  fontSize: 11,
                  height: 1.1,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 17),
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.surface, width: 1.5),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: GoogleFonts.inter(
          color: AppColors.onAccent,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }
}

/// The small bar at the top of a bottom sheet.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 4,
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
      color: AppColors.barInactive,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}
