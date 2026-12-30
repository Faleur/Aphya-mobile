import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../utils/app_colors.dart';
import '../utils/app_theme.dart';
import 'aphya_logo.dart';
import 'pressable.dart';

/// Petit titre en capitales bleues, en texte simple (sans cadre), comme sur le site.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = AppColors.primary});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.9,
      color: color,
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 22, 2, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: AppTheme.titleFont,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: color ?? AppColors.surface,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: borderColor ?? AppColors.border),
            ),
            child: child,
          ),
        ),
      ),
    );
    // Carte cliquable : léger enfoncement au toucher.
    return onTap == null ? card : Pressable(scale: 0.98, child: card);
  }
}

/// Pastille d'icône carrée arrondie (fond bleu pâle), comme les icônes du site.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.color = AppColors.primary,
    this.background,
    this.size = 44,
  });

  final IconData icon;
  final Color color;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background ?? AppColors.primarySoft,
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

/// Chiffre clé d'un tableau de bord : pastille d'icône, valeur et libellé.
/// La couleur suit le sens du chiffre (alerte en rouge/orange quand il n'est pas nul).
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value});

  final String label;
  final Object value;

  static const _byLabel = <String, (IconData, Color?)>{
    'Ordonnances': (Icons.description_rounded, null),
    'Patients suivis': (Icons.groups_rounded, null),
    'Messages non lus': (Icons.forum_rounded, null),
    'Commandes à traiter': (Icons.shopping_bag_rounded, null),
    'Paiements à vérifier': (Icons.phone_android_rounded, AppColors.warning),
    "Ordonnances servies aujourd'hui": (
      Icons.task_alt_rounded,
      AppColors.success,
    ),
    'Péremption proche': (Icons.schedule_rounded, AppColors.warning),
    'Numéro de garde': (Icons.call_rounded, null),
    'Stock faible': (Icons.inventory_2_rounded, AppColors.warning),
    'Lots périmés': (Icons.event_busy_rounded, AppColors.danger),
    'Ventes du jour (CDF)': (Icons.payments_rounded, AppColors.success),
    'Poches en stock': (Icons.bloodtype_rounded, AppColors.danger),
    'Groupes épuisés': (Icons.warning_amber_rounded, AppColors.warning),
    'Disponibilité': (Icons.circle_rounded, AppColors.success),
    'Interventions en cours': (Icons.emergency_rounded, AppColors.danger),
  };

  @override
  Widget build(BuildContext context) {
    final (icon, tone) = _byLabel[label] ?? (Icons.insights_rounded, null);
    final zero = value == 0 || value == '0';
    // Une alerte à zéro reste neutre : rien d'inquiétant.
    final color = (tone == null || (zero && tone != AppColors.success))
        ? AppColors.primary
        : tone;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(
            icon,
            size: 36,
            color: color,
            background: color.withValues(alpha: 0.1),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '$value',
              style: const TextStyle(
                fontFamily: AppTheme.titleFont,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Statut en texte avec un point de couleur (pas de pastille).
class StatusDot extends StatelessWidget {
  const StatusDot(this.text, {super.key, this.color = AppColors.primary});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    ],
  );
}

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(
    this.initials, {
    super.key,
    this.size = 40,
    this.light = false,
  });

  final String initials;
  final double size;
  final bool light;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: light
          ? Colors.white.withValues(alpha: 0.18)
          : AppColors.primarySoft,
      shape: BoxShape.circle,
      border: light
          ? Border.all(color: Colors.white.withValues(alpha: 0.5))
          : null,
    ),
    child: Text(
      initials,
      style: TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: size * 0.36,
        color: light ? Colors.white : AppColors.primary,
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
  });

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
    child: Column(
      children: [
        Icon(icon, size: 30, color: AppColors.textHint),
        const SizedBox(height: 10),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
        if (message != null) ...[
          const SizedBox(height: 4),
          Text(
            message!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Charge des données de l'API, affiche attente / erreur avec « Réessayer » / contenu,
/// et permet de tirer vers le bas pour actualiser.
class ApiLoader extends StatefulWidget {
  const ApiLoader({super.key, required this.load, required this.builder});

  final Future<Map<String, dynamic>> Function() load;
  final Widget Function(
    BuildContext context,
    Map<String, dynamic> data,
    Future<void> Function() reload,
  )
  builder;

  @override
  State<ApiLoader> createState() => ApiLoaderState();
}

class ApiLoaderState extends State<ApiLoader> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final data = await widget.load();
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (_data == null && _error == null) {
      child = const Center(key: ValueKey('loading'), child: AphyaLoader());
    } else if (_data == null) {
      child = Center(
        key: const ValueKey('error'),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const IconTile(
                Icons.wifi_off_rounded,
                size: 60,
                color: AppColors.textSecondary,
                background: AppColors.surfaceMuted,
              ),
              const SizedBox(height: 16),
              const Text(
                'Connexion impossible',
                style: TextStyle(
                  fontFamily: AppTheme.titleFont,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _retry,
                icon: const Icon(Icons.refresh_rounded, size: 20),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    } else {
      child = RefreshIndicator(
        key: const ValueKey('data'),
        color: AppColors.primary,
        onRefresh: reload,
        child: widget.builder(context, _data!, reload),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      child: child,
    );
  }

  void _retry() {
    setState(() => _error = null);
    reload();
  }
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

String formatCdf(num value) {
  final s = value.round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
    buf.write(s[i]);
  }
  return '$buf CDF';
}

List<Map<String, dynamic>> listOf(dynamic value) =>
    (value as List? ?? const []).cast<Map<String, dynamic>>();
