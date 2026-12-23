import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';

/// Ma famille : le titulaire gère le dossier de ses enfants et de ses proches
/// (Aphya Core, ordonnances, traitements, commandes) et passe de l'un à l'autre.
class FamilyView extends StatefulWidget {
  const FamilyView({super.key, this.openForm = false});

  /// Ouvrir directement le formulaire d'ajout (invitation après l'inscription).
  final bool openForm;

  @override
  State<FamilyView> createState() => _FamilyViewState();
}

class _FamilyViewState extends State<FamilyView> {
  final _loader = GlobalKey<ApiLoaderState>();
  bool _formShown = false;

  Future<void> _switch(int? id, String name) async {
    final session = SessionScope.read(context);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await session.switchProfile(id);
      nav.popUntil((r) => r.isFirst);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            id == null
                ? 'Vous êtes revenu(e) sur votre profil.'
                : 'Vous gérez maintenant le dossier de $name.',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _edit(
    Map<String, dynamic> data, [
    Map<String, dynamic>? profile,
  ]) async {
    final api = SessionScope.read(context).api;
    final created = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _ProfileForm(
        api: api,
        relationships: listOf(data['relationships']),
        profile: profile,
        defaultRelationship:
            (data['pending'] as Map?)?['relationship'] as String? ?? 'child',
      ),
    );
    if (created == null || !mounted) return;
    showMessage(context, '${created['detail'] ?? 'Enregistré.'}');
    await _loader.currentState?.reload();
    // Profil tout juste créé : on propose de passer dessus.
    final p = created['profile'];
    if (profile == null && p is Map && mounted) {
      await _switch(p['id'] as int, '${p['first_name']}');
    }
  }

  Future<void> _remove(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Retirer ${p['first_name']} ?'),
        content: const Text(
          'Le profil disparaît de votre compte. Son dossier, ses ordonnances '
          'et ses commandes sont conservés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final session = SessionScope.read(context);
    try {
      final res = await session.api.post('family/${p['id']}/', {
        'remove': true,
      });
      if (!mounted) return;
      showMessage(context, '${res['detail'] ?? 'Profil retiré.'}');
      if (session.profileId == p['id']) await session.switchProfile(null);
      await _loader.currentState?.reload();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final active = session.profileId;
    return AppPage(
      title: 'Ma famille',
      body: ApiLoader(
        key: _loader,
        load: () => session.api.get('family/'),
        builder: (context, data, reload) {
          final profiles = listOf(data['profiles']);
          final me = (data['me'] as Map?)?.cast<String, dynamic>() ?? {};
          final pending = data['pending'] as Map?;
          if (widget.openForm && !_formShown && profiles.isEmpty) {
            _formShown = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => _edit(data));
          }
          return PageList(
            children: [
              const Text(
                'Gérez le dossier de vos enfants et de vos proches : Aphya Core, '
                'ordonnances, traitements, commandes. Passez de l\'un à l\'autre '
                'en un geste.',
                style: TextStyle(color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 14),
              if (pending != null) ...[
                _Invite(
                  title: '${pending['title']}',
                  text: '${pending['text']}',
                  onTap: () => _edit(data),
                ),
                const SizedBox(height: 12),
              ],
              _PersonCard(
                initial: '${me['first_name'] ?? '?'}',
                name: '${me['name'] ?? ''}',
                subtitle: 'Moi · titulaire du compte',
                gender: '',
                active: active == null,
                onSwitch: () => _switch(null, ''),
              ),
              for (final p in profiles) ...[
                const SizedBox(height: 10),
                _PersonCard(
                  initial: '${p['first_name']}',
                  name: '${p['name']}',
                  subtitle: [
                    p['relationship_label'],
                    p['age_label'],
                    if ((p['blood_type'] as String).isNotEmpty)
                      'Groupe ${p['blood_type']}',
                  ].where((s) => '$s'.isNotEmpty).join(' · '),
                  gender: '${p['gender']}',
                  active: active == p['id'],
                  onSwitch: () => _switch(p['id'] as int, '${p['first_name']}'),
                  onEdit: () => _edit(data, p),
                  onRemove: () => _remove(p),
                ),
              ],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => _edit(data),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Ajouter un enfant ou un proche'),
              ),
              const SizedBox(height: 10),
              const Text(
                'Ces profils n\'ont pas de mot de passe : vous seul(e) y accédez '
                'depuis votre compte.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Invite extends StatelessWidget {
  const _Invite({required this.title, required this.text, required this.onTap});

  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFFFFBEB),
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.child_care_rounded, color: Color(0xFFB45309)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF78350F),
                    ),
                  ),
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFFB45309)),
          ],
        ),
      ),
    ),
  );
}

/// Avatar rond avec l'initiale (rose : fille/femme, bleu : garçon/homme ou titulaire).
class FamilyAvatar extends StatelessWidget {
  const FamilyAvatar(this.name, {super.key, this.gender = '', this.size = 46});

  final String name;
  final String gender;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = gender == 'F'
        ? const [Color(0xFFEC4899), Color(0xFF9D174D)]
        : gender == 'M'
        ? const [Color(0xFF0EA5E9), Color(0xFF1D4ED8)]
        : const [Color(0xFF2563EB), Color(0xFF1E3A8A)];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: colors),
      ),
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.4,
        ),
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.initial,
    required this.name,
    required this.subtitle,
    required this.gender,
    required this.active,
    required this.onSwitch,
    this.onEdit,
    this.onRemove,
  });

  final String initial;
  final String name;
  final String subtitle;
  final String gender;
  final bool active;
  final VoidCallback onSwitch;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(
        color: active ? AppColors.primary : AppColors.border,
        width: active ? 1.8 : 1,
      ),
    ),
    child: Row(
      children: [
        FamilyAvatar(initial, gender: gender),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontFamily: AppTheme.titleFont,
                  fontWeight: FontWeight.w800,
                  fontSize: 15.5,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 8),
              active
                  ? const StatusDot('Profil actuel', color: AppColors.success)
                  : SizedBox(
                      height: 36,
                      child: FilledButton.icon(
                        onPressed: onSwitch,
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: Text(
                          onEdit == null
                              ? 'Revenir à moi'
                              : 'Gérer son dossier',
                        ),
                      ),
                    ),
            ],
          ),
        ),
        if (onEdit != null)
          PopupMenuButton<String>(
            tooltip: 'Options',
            onSelected: (v) => v == 'edit' ? onEdit!() : onRemove!(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Modifier')),
              PopupMenuItem(
                value: 'remove',
                child: Text(
                  'Retirer de ma famille',
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

/// Formulaire d'un profil famille : prénom, nom, naissance, sexe, lien.
class _ProfileForm extends StatefulWidget {
  const _ProfileForm({
    required this.api,
    required this.relationships,
    required this.defaultRelationship,
    this.profile,
  });

  final ApiClient api;
  final List<Map<String, dynamic>> relationships;
  final String defaultRelationship;
  final Map<String, dynamic>? profile;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  late final _first = TextEditingController(
    text: '${widget.profile?['first_name'] ?? ''}',
  );
  late final _last = TextEditingController(
    text: '${widget.profile?['last_name'] ?? ''}',
  );
  late DateTime? _born = DateTime.tryParse(
    '${widget.profile?['date_of_birth'] ?? ''}',
  );
  late String _gender = '${widget.profile?['gender'] ?? ''}';
  late String _relation =
      '${widget.profile?['relationship'] ?? widget.defaultRelationship}';
  Map<String, dynamic> _errors = {};
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _born ?? DateTime(now.year - 5, now.month, now.day),
      firstDate: DateTime(now.year - 120),
      lastDate: now,
      helpText: 'Date de naissance',
    );
    if (picked != null) setState(() => _born = picked);
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
      _errors = {};
    });
    final born = _born;
    final body = {
      'first_name': _first.text.trim(),
      'last_name': _last.text.trim(),
      'gender': _gender,
      'relationship': _relation,
      'date_of_birth': born == null
          ? ''
          : '${born.year}-${_two(born.month)}-${_two(born.day)}',
    };
    try {
      final id = widget.profile?['id'];
      final res = await widget.api.post(
        id == null ? 'family/' : 'family/$id/',
        body,
      );
      if (mounted) Navigator.of(context).pop(res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        final errs = e.data['errors'];
        if (errs is Map) _errors = errs.cast<String, dynamic>();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final born = _born;
    String? err(String k) => _errors[k] as String?;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.profile == null
                  ? 'Ajouter un enfant ou un proche'
                  : 'Profil de ${widget.profile!['first_name']}',
              style: const TextStyle(
                fontFamily: AppTheme.titleFont,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _first,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Prénom *',
                errorText: err('first_name'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _last,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nom'),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(14),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Date de naissance *',
                  errorText: err('date_of_birth'),
                  suffixIcon: const Icon(Icons.calendar_month_rounded),
                ),
                child: Text(
                  born == null
                      ? 'Choisir'
                      : '${_two(born.day)}/${_two(born.month)}/${born.year}',
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Sexe *', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final (v, l) in const [
                  ('F', 'Fille / Femme'),
                  ('M', 'Garçon / Homme'),
                ])
                  ChoiceChip(
                    label: Text(l),
                    selected: _gender == v,
                    onSelected: (_) => setState(() => _gender = v),
                  ),
              ],
            ),
            if (err('gender') != null)
              Text(
                err('gender')!,
                style: const TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            const SizedBox(height: 14),
            const Text(
              'Lien avec vous *',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final r in widget.relationships)
                  ChoiceChip(
                    label: Text('${r['label']}'),
                    selected: _relation == r['value'],
                    onSelected: (_) =>
                        setState(() => _relation = '${r['value']}'),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      widget.profile == null
                          ? 'Créer le profil'
                          : 'Enregistrer',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
