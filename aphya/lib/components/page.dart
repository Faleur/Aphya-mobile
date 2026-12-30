import 'package:flutter/material.dart';

import '../api/session.dart';
import '../utils/app_colors.dart';
import '../utils/app_theme.dart';

/// Largeurs de référence : téléphone, grand téléphone / petite tablette, tablette.
abstract final class Layout {
  static const double tablet = 720;
  static const double wide = 1024;

  /// Largeur maximale du contenu : les lignes restent lisibles sur tablette.
  static const double content = 760;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tablet;

  /// Marge latérale qui grandit avec l'écran.
  static double gutter(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w < 360) return 14;
    if (w < tablet) return 18;
    return 28;
  }

  /// Nombre de colonnes pour des cartes d'au moins [minWidth] pixels.
  static int columns(double available, double minWidth, {int max = 5}) =>
      (available / minWidth).floor().clamp(1, max);
}

/// Contenu centré et limité en largeur (tablettes, téléphones en paysage).
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.child,
    this.maxWidth = Layout.content,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Liste défilante centrée, avec les marges de l'écran.
class PageList extends StatelessWidget {
  const PageList({
    super.key,
    required this.children,
    this.top = 8,
    this.bottom = 32,
    this.maxWidth = Layout.content,
    this.controller,
  });

  final List<Widget> children;
  final double top;
  final double bottom;
  final double maxWidth;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final g = Layout.gutter(context);
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.maxWidth > maxWidth + 2 * g
            ? (c.maxWidth - maxWidth) / 2
            : g;
        return ListView(
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(side, top, side, bottom),
          children: children,
        );
      },
    );
  }
}

/// Bouton rond de la barre du haut (retour, panier, notifications…).
class TopIconButton extends StatelessWidget {
  const TopIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.badge = 0,
    this.light = false,
    this.color,
  });

  /// Couleur de l'icône (et de son fond, très pâle).
  final Color? color;
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final int badge;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: light
          ? Colors.white.withValues(alpha: 0.16)
          : color?.withValues(alpha: 0.1) ?? AppColors.surfaceMuted,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(
            icon,
            size: 21,
            color: light ? Colors.white : color ?? AppColors.textPrimary,
          ),
        ),
      ),
    );
    return Tooltip(
      message: tooltip ?? '',
      child: Semantics(
        button: true,
        label: tooltip,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            button,
            if (badge > 0)
              Positioned(
                right: -4,
                top: -4,
                child: IgnorePointer(child: CountBadge(badge)),
              ),
          ],
        ),
      ),
    );
  }
}

class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 220),
    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
    child: Container(
      key: ValueKey(count),
      constraints: const BoxConstraints(minWidth: 19),
      height: 19,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.danger,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    ),
  );
}

/// Écran ouvert depuis un autre : flèche de retour en haut à gauche,
/// titre, sous-titre et actions à droite, contenu centré.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.bottom,
    this.floating,
    this.backLabel,
  });

  /// Sans titre : la page affiche le sien (seule la barre de retour est ajoutée).
  final String? title;
  final String? subtitle;
  final Widget body;
  final List<Widget> actions;
  final Widget? bottom;
  final Widget? floating;

  /// Texte du lien de retour (comme « ← Mes commandes » sur le site).
  final String? backLabel;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final g = Layout.gutter(context);
    return Scaffold(
      floatingActionButton: floating,
      bottomNavigationBar: bottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageBody(
              child: Padding(
                padding: EdgeInsets.fromLTRB(g, 10, g, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (canPop)
                          TopIconButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Retour',
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        if (canPop && backLabel != null) ...[
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              backLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        for (final (i, a) in actions.indexed) ...[
                          if (i > 0) const SizedBox(width: 8),
                          a,
                        ],
                      ],
                    ),
                    if (title != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        title!,
                        style: const TextStyle(
                          fontFamily: AppTheme.titleFont,
                          fontSize: 26,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 14.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// Carte bleue en dégradé, comme les bandeaux « hero » du site.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 22, 20, 22),
    this.dark = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? const [AppColors.ink, AppColors.navy]
            : const [AppColors.primary, AppColors.navy],
      ),
      boxShadow: [
        BoxShadow(
          color: (dark ? AppColors.ink : AppColors.primary).withValues(
            alpha: 0.25,
          ),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          right: -70,
          top: -80,
          child: _Glow(size: 200, alpha: dark ? 0.06 : 0.10),
        ),
        Positioned(
          right: 40,
          bottom: -90,
          child: _Glow(size: 140, alpha: 0.06),
        ),
        child,
      ],
    ),
  );
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
      ),
    ),
  );
}

/// Rangée de filtres en pastilles (défile horizontalement si besoin).
/// Filtres en pastilles, aux couleurs APHYA : la pastille choisie est bleue,
/// les autres blanches. Icône et compteur facultatifs.
class FilterPills<T> extends StatelessWidget {
  const FilterPills({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.icons = const {},
    this.counts = const {},
  });

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final Map<T, IconData> icons;
  final Map<T, int> counts;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      children: [
        for (final (i, (v, label)) in options.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          _Pill(
            label: label,
            icon: icons[v],
            count: counts[v],
            selected: v == value,
            onTap: () => onChanged(v),
          ),
        ],
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.count,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.textBody;
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.28),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                icon == null ? 16 : 12,
                9,
                count == null ? 16 : 8,
                9,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: 17,
                      color: selected ? Colors.white : AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  if (count != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? Colors.white.withValues(alpha: 0.22)
                            : AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: selected ? Colors.white : AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Code foncé en police à chasse fixe (numéro de retrait, code d'ordonnance).
class CodeChip extends StatelessWidget {
  const CodeChip(this.text, {super.key, this.large = false});

  final String text;
  final bool large;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: large ? 16 : 10,
      vertical: large ? 10 : 6,
    ),
    decoration: BoxDecoration(
      color: AppColors.textPrimary,
      borderRadius: BorderRadius.circular(large ? 14 : 10),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: Colors.white,
        fontFamily: 'monospace',
        fontWeight: FontWeight.w800,
        fontSize: large ? 20 : 13,
        letterSpacing: 0.6,
      ),
    ),
  );
}

/// Étiquette colorée (statut, « Sur ordonnance »…).
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = AppColors.primary, this.icon});

  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Couleur d'un statut de commande, comme sur le site.
Color orderStatusColor(String status) => switch (status) {
  'reserved' => AppColors.warning,
  'paid' => AppColors.primary,
  'completed' => AppColors.success,
  'cancelled' || 'expired' => AppColors.textSecondary,
  _ => AppColors.primary,
};

/// Libellé court d'une commande vue par le patient (site : « À récupérer »…).
String orderStatusShort(String status, String fallback) => switch (status) {
  'reserved' => 'À récupérer',
  'paid' => 'Payée, à récupérer',
  'completed' => 'Récupérée',
  'cancelled' => 'Annulée',
  _ => fallback,
};

/// Prix au format du site : « 2 500 F ».
String formatF(num value) {
  final s = value.round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
    buf.write(s[i]);
  }
  return '$buf F';
}

/// Enregistre l'ouverture d'un écran par l'utilisateur. Les onglets se chargent
/// d'avance : la requête seule ne dit pas que l'écran a été ouvert.
class RecordOpen extends StatefulWidget {
  const RecordOpen(this.name, {super.key, required this.child});

  final String name;
  final Widget child;

  @override
  State<RecordOpen> createState() => _RecordOpenState();
}

class _RecordOpenState extends State<RecordOpen> {
  @override
  void initState() {
    super.initState();
    SessionScope.read(context).api.record(widget.name);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
