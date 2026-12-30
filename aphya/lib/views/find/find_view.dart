import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../models/user_role.dart';
import '../messages/chat_forms.dart';
import '../messages/chat_view.dart';
import '../pharma/pharmacy_shop_view.dart';
import 'route_map_view.dart';
import 'package:latlong2/latlong.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';

/// Ce qu'Aphya Find permet de trouver. Banques de sang et urgences : bientôt.
enum _Kind {
  pharmacy('Pharmacies', Icons.storefront_outlined, 'pharmacie'),
  doctor('Médecins', Icons.medical_services_outlined, 'médecin'),
  blood(
    'Banques de sang',
    Icons.bloodtype_outlined,
    'banque de sang',
    soon: true,
  ),
  emergency(
    'Urgences',
    Icons.emergency_outlined,
    'service d\'urgence',
    soon: true,
  );

  const _Kind(this.label, this.icon, this.one, {this.soon = false});

  final String label;
  final IconData icon;

  /// Au singulier, pour « 3 pharmacies », « Aucun médecin trouvé »…
  final String one;

  /// Pas encore disponible.
  final bool soon;
}

/// Aphya Find : médecins et pharmacies vérifiés, avec appel et itinéraire.
/// Banques de sang et services d'urgence : bientôt.
class FindView extends StatefulWidget {
  const FindView({super.key, this.standalone = false});

  /// Ouverte depuis un autre écran : flèche de retour en haut.
  final bool standalone;

  @override
  State<FindView> createState() => _FindViewState();
}

class _FindViewState extends State<FindView> {
  String _filter = '';
  bool _openOnly = false;
  _Kind _kind = _Kind.pharmacy;
  LatLng? _me;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _locate(ask: false);
  }

  void _pick(_Kind kind) {
    if (kind.soon) {
      showMessage(
        context,
        '${kind.label} : service pas disponible pour le moment.',
      );
      return;
    }
    setState(() {
      _kind = kind;
      _openOnly = false;
    });
  }

  /// Médecins : liste du serveur (vide si le serveur est plus ancien).
  Future<Map<String, dynamic>> _load(dynamic api) async {
    final pharmacies = await api.get('pharmacies/') as Map<String, dynamic>;
    Map<String, dynamic> doctors = const {'items': []};
    try {
      doctors = await api.get('find/doctors/') as Map<String, dynamic>;
    } catch (_) {}
    return {'pharmacies': pharmacies['items'], 'doctors': doctors['items']};
  }

  /// Ma position : lieux triés de la plus proche à la plus éloignée.
  Future<void> _locate({bool ask = true}) async {
    setState(() => _locating = true);
    final pos = await currentPosition(ask: ask);
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (pos != null) _me = LatLng(pos.latitude, pos.longitude);
    });
    if (pos == null && ask) {
      showMessage(
        context,
        'Activez la localisation pour voir les plus proches.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _body(context);
    return widget.standalone ? AppPage(body: body) : body;
  }

  Widget _body(BuildContext context) {
    final api = SessionScope.of(context).api;
    return ApiLoader(
      load: () => _load(api),
      builder: (context, data, reload) {
        final doctorsTab = _kind == _Kind.doctor;
        final all = listOf(data[doctorsTab ? 'doctors' : 'pharmacies']);
        final q = _filter.toLowerCase();
        final shown = all.where((p) {
          final text =
              '${p['name']} ${p['specialty'] ?? ''} ${p['workplace'] ?? ''} ${p['address']} ${p['commune']} ${p['city']} ${p['landmark']}'
                  .toLowerCase();
          return (q.isEmpty || text.contains(q)) &&
              (doctorsTab || !_openOnly || p['is_open'] == true);
        }).toList();
        final me = _me;
        double? dist(Map<String, dynamic> p) =>
            me != null && MapPlace.hasPosition(p)
            ? metersBetween(me, MapPlace.fromPharmacy(p).point)
            : null;
        if (me != null) {
          shown.sort(
            (a, b) => (dist(a) ?? double.infinity).compareTo(
              dist(b) ?? double.infinity,
            ),
          );
        }
        final places = [
          for (final p in shown)
            if (MapPlace.hasPosition(p)) MapPlace.fromPharmacy(p),
        ];
        return PageList(
          top: widget.standalone ? 0 : MediaQuery.paddingOf(context).top + 14,
          children: [
            const Eyebrow('Aphya Find'),
            const SizedBox(height: 4),
            const Text(
              'Médecins et pharmacies près de vous',
              style: TextStyle(
                fontFamily: AppTheme.titleFont,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Banques de sang et services d\'urgence : bientôt.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final k in _Kind.values) ...[
                    _KindChip(
                      kind: k,
                      selected: k == _kind,
                      onTap: () => _pick(k),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => _filter = v),
              decoration: InputDecoration(
                hintText: doctorsTab
                    ? 'Nom, spécialité, quartier ou commune'
                    : 'Nom de la pharmacie, quartier ou commune',
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.textHint,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (places.isNotEmpty) ...[
              PharmaciesMap(
                places: places,
                me: me,
                onSelect: (place) => openRoute(context, place),
              ),
              const SizedBox(height: 8),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _locating ? null : () => _locate(),
                icon: _locating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        me == null
                            ? Icons.my_location_rounded
                            : Icons.check_circle_rounded,
                        size: 18,
                      ),
                label: Text(
                  me == null ? 'Me localiser' : 'Les plus proches d’abord',
                ),
              ),
            ),
            Row(
              children: [
                if (!doctorsTab)
                  FilterChip(
                    label: const Text('Ouvert maintenant'),
                    selected: _openOnly,
                    onSelected: (v) => setState(() => _openOnly = v),
                    showCheckmark: false,
                    selectedColor: AppColors.primarySoft,
                    side: BorderSide(
                      color: _openOnly ? AppColors.primary : AppColors.border,
                    ),
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _openOnly ? AppColors.primary : AppColors.textBody,
                    ),
                  ),
                const Spacer(),
                Text(
                  '${shown.length} ${_kind.one}${shown.length > 1 ? 's' : ''}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              EmptyState(
                icon: _kind.icon,
                title: doctorsTab
                    ? 'Aucun médecin trouvé'
                    : 'Aucune pharmacie trouvée',
              )
            else
              for (final p in shown) ...[
                if (doctorsTab)
                  _DoctorCard(p: p, distance: dist(p), onAdded: reload)
                else
                  _ShopCard(p: p, distance: dist(p)),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final _Kind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = kind.soon
        ? AppColors.textSecondary
        : selected
        ? AppColors.primary
        : AppColors.textBody;
    return ChoiceChip(
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      selectedColor: AppColors.primarySoft,
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      avatar: Icon(kind.icon, size: 18, color: color),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            kind.label,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
          if (kind.soon) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(999),
              ),
              child: const Text(
                'Bientôt',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF92400E),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Fiche d'un médecin : spécialité, établissement, message, appel et itinéraire.
class _DoctorCard extends StatelessWidget {
  const _DoctorCard({required this.p, required this.onAdded, this.distance});

  final Map<String, dynamic> p;
  final double? distance;

  /// Médecin ajouté : la liste se recharge.
  final VoidCallback onAdded;

  void _write(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ChatView(contactId: p['id'] as int, name: '${p['name']}'),
    ),
  );

  Future<void> _consult(BuildContext context) async {
    final api = SessionScope.read(context).api;
    final place = [
      p['workplace'],
      p['address'],
    ].where((s) => '${s ?? ''}'.isNotEmpty).join(', ');
    final sent = await consultationForm(
      context,
      (kind, body) => api.post('messages/${p['id']}/', {'kind': kind, ...body}),
      doctor: '${p['name']}',
      place: place.length > 200 ? place.substring(0, 200) : place,
    );
    if (sent != null && context.mounted) _write(context);
  }

  Future<void> _add(BuildContext context) async {
    final api = SessionScope.read(context).api;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Ajouter ${p['name']} ?'),
        content: const Text(
          'Ce médecin pourra voir votre dossier médical et vous prescrire. Vous pouvez le retirer dans « Mes médecins ».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Ajouter'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await api.post('patient/doctors/${p['id']}/', {});
      if (context.mounted) showMessage(context, res['detail'] as String);
      onAdded();
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final address = [
      p['address'],
      p['commune'],
      p['city'],
    ].whereType<String>().where((s) => s.isNotEmpty).toSet().join(', ');
    final phone = '${p['phone'] ?? ''}';
    final workplace = '${p['workplace'] ?? ''}';
    final price = (p['price'] as num?) ?? 0;
    final located = MapPlace.hasPosition(p);
    final patient = SessionScope.of(context).user?.role == UserRole.patient;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(Icons.medical_services_outlined, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${p['name']}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    Text(
                      '${p['specialty']}',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    if (workplace.isNotEmpty)
                      Text(workplace, style: const TextStyle(fontSize: 12.5)),
                    Text(
                      address.isEmpty ? 'Adresse non renseignée' : address,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (distance != null || price.round() > 0) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                if (distance != null)
                  StatusDot(
                    'À ${formatDistance(distance!)}',
                    color: AppColors.primary,
                  ),
                if (price.round() > 0)
                  StatusDot(
                    'Consultation : ${price.toStringAsFixed(0)} CDF',
                    color: AppColors.textSecondary,
                  ),
              ],
            ),
          ],
          if (patient || located || phone.isNotEmpty) ...[
            const SizedBox(height: 12),
            if (patient) ...[
              FilledButton.icon(
                onPressed: () => _consult(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                label: const Text('Consultation'),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                if (patient) ...[
                  _labelled(
                    Icons.chat_bubble_outline_rounded,
                    'Écrire',
                    () => _write(context),
                  ),
                  const SizedBox(width: 8),
                  if (p['mine'] == true)
                    _labelled(Icons.check_rounded, 'Ajouté', null)
                  else
                    _labelled(
                      Icons.person_add_alt_1_outlined,
                      'Ajouter',
                      () => _add(context),
                    ),
                ],
                if (phone.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  _action(Icons.call_outlined, 'Appeler', () {
                    SessionScope.read(context).api.record('call');
                    launchUrl(
                      Uri(scheme: 'tel', path: phone.replaceAll(' ', '')),
                    );
                  }),
                ],
                if (located) ...[
                  const SizedBox(width: 8),
                  _action(
                    Icons.directions_outlined,
                    'Itinéraire',
                    () => openRoute(context, MapPlace.fromPharmacy(p)),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _labelled(IconData icon, String label, VoidCallback? onPressed) =>
      Expanded(
        child: OutlinedButton.icon(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          icon: Icon(icon, size: 18),
          label: Text(label, maxLines: 1, softWrap: false),
        ),
      );

  Widget _action(IconData icon, String label, VoidCallback onPressed) =>
      IconButton.outlined(
        tooltip: label,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          side: const BorderSide(color: AppColors.border),
          minimumSize: const Size(42, 42),
        ),
        icon: Icon(icon, size: 20, color: AppColors.primary),
      );
}

class _ShopCard extends StatelessWidget {
  const _ShopCard({required this.p, this.distance});

  final Map<String, dynamic> p;

  /// Distance depuis ma position, en mètres (si connue).
  final double? distance;

  void _openShop(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PharmacyShopView(
        pharmacyId: p['id'] as int,
        name: p['name'] as String,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final address = [
      p['address'],
      p['commune'],
      p['city'],
    ].where((s) => (s as String).isNotEmpty).toSet().join(', ');
    final phone = p['phone'] as String;
    final lat = p['lat'] as num?;
    final lon = p['lon'] as num?;
    final products = p['products'] as int? ?? 0;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(Icons.storefront_outlined, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p['name'] as String,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    Text(
                      address.isEmpty ? 'Adresse non renseignée' : address,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              StatusDot(
                p['status'] as String,
                color: p['is_open'] == true
                    ? AppColors.success
                    : AppColors.textSecondary,
              ),
              if (distance != null)
                StatusDot(
                  'À ${formatDistance(distance!)}',
                  color: AppColors.primary,
                ),
              StatusDot(
                products > 0
                    ? '$products produit${products > 1 ? 's' : ''} en vente'
                    : 'Catalogue en préparation',
                color: AppColors.primary,
              ),
            ],
          ),
          if ((p['landmark'] as String).isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Repère : ${p['landmark']}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: 'Voir la boutique',
                  child: FilledButton(
                    onPressed: () => _openShop(context),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    child: const Icon(
                      Icons.visibility_rounded,
                      size: 21,
                      semanticLabel: 'Voir la boutique',
                    ),
                  ),
                ),
              ),
              if (lat != null && lon != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: 'Itinéraire',
                    child: OutlinedButton(
                      onPressed: () => openRoute(
                        context,
                        MapPlace.fromPharmacy(p),
                        onShop: () => _openShop(context),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      child: const Icon(
                        Icons.directions_outlined,
                        size: 21,
                        semanticLabel: 'Itinéraire',
                      ),
                    ),
                  ),
                ),
              ],
              if (phone.isNotEmpty) ...[
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Appeler',
                  onPressed: () {
                    SessionScope.read(context).api.record('call');
                    launchUrl(
                      Uri(scheme: 'tel', path: phone.replaceAll(' ', '')),
                    );
                  },

                  style: IconButton.styleFrom(
                    side: const BorderSide(color: AppColors.border),
                    minimumSize: const Size(42, 42),
                  ),
                  icon: const Icon(
                    Icons.call_outlined,
                    size: 19,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
