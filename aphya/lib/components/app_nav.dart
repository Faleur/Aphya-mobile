import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import 'pressable.dart';

/// Comme un IndexedStack (chaque onglet garde son état et sa position),
/// mais l'onglet choisi apparaît en fondu avec un léger glissement vers le haut.
class FadeIndexedStack extends StatelessWidget {
  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (final (i, child) in children.indexed)
        _FadePage(active: i == index, child: child),
    ],
  );
}

class _FadePage extends StatelessWidget {
  const _FadePage({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !active,
    child: ExcludeFocus(
      excluding: !active,
      child: ExcludeSemantics(
        excluding: !active,
        // Le fondu tourne ici ; les animations de l'onglet masqué sont, elles, en pause.
        child: AnimatedOpacity(
          opacity: active ? 1 : 0,
          duration: Duration(milliseconds: active ? 260 : 120),
          curve: Curves.easeOutCubic,
          child: AnimatedSlide(
            offset: active ? Offset.zero : const Offset(0, 0.015),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: TickerMode(enabled: active, child: child),
          ),
        ),
      ),
    ),
  );
}

typedef NavItem = ({IconData icon, IconData selected, String label});

/// Barre d'onglets du bas, commune à tous les espaces.
class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
    this.badges = const {},
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onChanged;
  final Map<int, int> badges;

  Widget _icon(int i, IconData icon, {bool selected = false}) {
    final n = badges[i] ?? 0;
    final badge = Badge(
      isLabelVisible: n > 0,
      label: Text(n > 99 ? '99+' : '$n'),
      backgroundColor: AppColors.danger,
      child: Icon(icon),
    );
    // L'icône de l'onglet choisi rebondit (comme sur Instagram).
    return selected ? BounceIn(key: ValueKey('nav-$i'), child: badge) : badge;
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: const Border(top: BorderSide(color: AppColors.border)),
      boxShadow: [
        BoxShadow(
          color: AppColors.navy.withValues(alpha: 0.05),
          blurRadius: 16,
          offset: const Offset(0, -4),
        ),
      ],
    ),
    child: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: onChanged,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      animationDuration: const Duration(milliseconds: 350),
      destinations: [
        for (final (i, item) in items.indexed)
          NavigationDestination(
            icon: _icon(i, item.icon),
            selectedIcon: _icon(i, item.selected, selected: true),
            label: item.label,
            tooltip: '',
          ),
      ],
    ),
  );
}

/// Coque d'un espace : onglets en bas sur téléphone, rail à gauche sur tablette.
class AdaptiveShell extends StatelessWidget {
  const AdaptiveShell({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
    required this.children,
    this.badges = const {},
    this.floating,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onChanged;
  final List<Widget> children;

  /// Petit bouton rond en bas à droite.
  final Widget? floating;

  /// Pastille rouge par onglet (index → nombre).
  final Map<int, int> badges;

  Widget _icon(int i, IconData icon, {bool selected = false}) {
    final n = badges[i] ?? 0;
    final badge = Badge(
      isLabelVisible: n > 0,
      label: Text(n > 99 ? '99+' : '$n'),
      backgroundColor: AppColors.danger,
      child: Icon(icon),
    );
    // L'icône de l'onglet choisi rebondit (comme sur Instagram).
    return selected ? BounceIn(key: ValueKey('nav-$i'), child: badge) : badge;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final body = FadeIndexedStack(index: index, children: children);
    if (!wide) {
      return Scaffold(
        body: body,
        floatingActionButton: floating,
        bottomNavigationBar: AppNavigationBar(
          items: items,
          index: index,
          onChanged: onChanged,
          badges: badges,
        ),
      );
    }
    return Scaffold(
      floatingActionButton: floating,
      body: Row(
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              right: false,
              child: NavigationRail(
                selectedIndex: index,
                onDestinationSelected: onChanged,
                labelType: NavigationRailLabelType.all,
                backgroundColor: AppColors.surface,
                indicatorColor: AppColors.primarySoft,
                groupAlignment: -0.85,
                selectedLabelTextStyle: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
                unselectedLabelTextStyle: const TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                selectedIconTheme: const IconThemeData(
                  color: AppColors.primary,
                ),
                unselectedIconTheme: const IconThemeData(
                  color: AppColors.textSecondary,
                ),
                destinations: [
                  for (final (i, it) in items.indexed)
                    NavigationRailDestination(
                      icon: _icon(i, it.icon),
                      selectedIcon: _icon(i, it.selected, selected: true),
                      label: Text(it.label),
                    ),
                ],
              ),
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
