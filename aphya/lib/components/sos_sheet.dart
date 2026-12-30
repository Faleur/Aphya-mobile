import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_client.dart';
import '../api/session.dart';
import '../utils/app_colors.dart';
import '../utils/app_theme.dart';
import '../views/profile/profile_view.dart';
import 'aphya_logo.dart';
import 'ui.dart';

/// Urgence : Pass santé (groupe sanguin, allergies) à montrer aux secours
/// et appel direct de la personne à prévenir. Chaque ligne est cliquable :
/// elle ouvre la fiche d'urgence pour ajouter ou corriger l'information.
/// La dernière version enregistrée s'affiche tout de suite, même sans réseau.
Future<void> showSosSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => const _SosSheet(),
  );
}

class _SosSheet extends StatefulWidget {
  const _SosSheet();

  @override
  State<_SosSheet> createState() => _SosSheetState();
}

class _SosSheetState extends State<_SosSheet> {
  /// Fiche affichée : celle du serveur, sinon la dernière enregistrée.
  Map<String, dynamic>? _pass;

  /// Date de la version enregistrée ; null quand la fiche vient du serveur.
  DateTime? _savedAt;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    // Gardé dans le compte ; l'urgence n'attend jamais cette réponse.
    SessionScope.read(
      context,
    ).api.post('patient/sos/').then((_) {}, onError: (_) {});
  }

  Future<void> _load() async {
    final session = SessionScope.read(context);
    setState(() => _loading = true);
    if (_pass == null) {
      final saved = await session.savedPass();
      if (saved != null && mounted) {
        setState(() {
          _pass = saved['emergency'] as Map<String, dynamic>;
          _savedAt = DateTime.tryParse('${saved['saved_at']}');
        });
      }
    }
    try {
      final data = await session.loadDossier();
      if (!mounted) return;
      setState(() {
        _pass = (data['emergency'] as Map<String, dynamic>?) ?? const {};
        _savedAt = null;
      });
    } on ApiException {
      // Sans réseau : la version enregistrée, ou un message clair s'il n'y en a pas.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    if (await editProfileSection(context, 'urgence') && mounted) _load();
  }

  static String _date(DateTime d) {
    String two(int n) => '$n'.padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} à ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final e = _pass;
    if (e == null) {
      return _loading
          ? const SizedBox(height: 220, child: Center(child: AphyaLoader()))
          : _Unavailable(onRetry: _load);
    }
    final blood = '${e['blood_type'] ?? ''}';
    final contact = '${e['contact'] ?? ''}'.trim();
    final phone = '${e['phone'] ?? ''}'.trim().isNotEmpty
        ? '${e['phone']}'.replaceAll(RegExp(r'[\s.\-]'), '')
        : _phoneIn(contact);
    final allergies = ((e['allergies'] as List?) ?? const []).cast<String>();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Eyebrow('Urgence', color: AppColors.danger),
            const SizedBox(height: 6),
            const Text(
              'Pass santé',
              style: TextStyle(
                fontFamily: AppTheme.titleFont,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Montrez cet écran aux secours. Touchez une ligne pour la modifier.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            if (_savedAt != null) ...[
              const SizedBox(height: 12),
              AppCard(
                color: AppColors.warningSoft,
                child: Text(
                  'Version enregistrée le ${_date(_savedAt!)}.'
                  '${_loading ? ' Mise à jour en cours…' : ' Pas de connexion pour la mettre à jour.'}',
                  style: const TextStyle(
                    color: AppColors.warning,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            _Line(
              icon: Icons.bloodtype_rounded,
              label: 'Groupe sanguin',
              value: blood,
              empty: 'Ajouter mon groupe sanguin',
              onTap: _edit,
            ),
            const SizedBox(height: 8),
            _Line(
              icon: Icons.warning_amber_rounded,
              label: 'Allergies',
              value: allergies.join(', '),
              empty: 'Ajouter mes allergies',
              onTap: _edit,
            ),
            const SizedBox(height: 8),
            _Line(
              icon: Icons.person_pin_rounded,
              label: 'Personne à prévenir',
              value: [
                contact,
                if (phone != null && !contact.contains(phone)) phone,
              ].where((v) => v.isNotEmpty).join(' · '),
              empty: 'Ajouter la personne à prévenir',
              onTap: _edit,
            ),
            const SizedBox(height: 18),
            if (phone != null)
              FilledButton.icon(
                onPressed: () {
                  SessionScope.read(context).api.record('call');
                  launchUrl(Uri(scheme: 'tel', path: phone));
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.call_rounded),
                label: Text(
                  contact.isEmpty
                      ? 'Appeler ma personne à prévenir'
                      : 'Appeler ${contact.split(RegExp(r'[\s,]')).first}',
                ),
              )
            else
              OutlinedButton.icon(
                onPressed: _edit,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.add_call),
                label: const Text('Ajouter le numéro'),
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _edit,
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: const Text('Modifier'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fiche introuvable : on le dit, sans laisser croire qu'il n'y a rien à signaler.
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Eyebrow('Urgence', color: AppColors.danger),
          const SizedBox(height: 6),
          const Text(
            'Pass santé indisponible',
            style: TextStyle(
              fontFamily: AppTheme.titleFont,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pas de connexion, et aucune version enregistrée sur ce téléphone. '
            'Allergies et groupe sanguin inconnus : posez la question au patient ou à ses proches.',
            style: TextStyle(height: 1.45),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('Réessayer'),
          ),
        ],
      ),
    ),
  );
}

String? _phoneIn(String text) {
  final m = RegExp(r'(\+?\d[\d\s.\-]{7,}\d)').firstMatch(text);
  return m?.group(1)?.replaceAll(RegExp(r'[\s.\-]'), '');
}

/// Ligne cliquable : icône, libellé, valeur (ou invitation à l'ajouter).
class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.label,
    required this.value,
    required this.empty,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String empty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final missing = value.trim().isEmpty;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: missing ? AppColors.primarySoft : AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 21,
                  color: missing ? AppColors.primary : AppColors.danger,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      missing ? empty : value,
                      style: TextStyle(
                        fontSize: missing ? 14.5 : 16,
                        fontWeight: FontWeight.w700,
                        color: missing
                            ? AppColors.primary
                            : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                missing
                    ? Icons.add_circle_outline_rounded
                    : Icons.chevron_right_rounded,
                color: missing ? AppColors.primary : AppColors.textHint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
