import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../find/route_map_view.dart';

import '../../api/cart.dart';
import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../orders/cart_view.dart';
import 'catalog_widgets.dart';

/// Boutique d'une pharmacie (site : patient/pharmacy/{id}/) :
/// horaires, adresse, itinéraire et tous ses produits en vente.
class PharmacyShopView extends StatefulWidget {
  const PharmacyShopView({
    super.key,
    required this.pharmacyId,
    required this.name,
  });

  final int pharmacyId;
  final String name;

  @override
  State<PharmacyShopView> createState() => _PharmacyShopViewState();
}

class _PharmacyShopViewState extends State<PharmacyShopView> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    final cart = CartScope.of(context);
    return AppPage(
      backLabel: 'AphyaPharma',
      actions: [
        TopIconButton(
          icon: Icons.shopping_bag_outlined,
          tooltip: 'Mon panier',
          badge: cart.count,
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const CartView())),
        ),
      ],
      body: ApiLoader(
        load: () => api.get('pharmacies/${widget.pharmacyId}/'),
        builder: (context, ph, reload) {
          final items = listOf(ph['items']);
          final q = _filter.toLowerCase();
          final shown = items
              .where(
                (p) =>
                    q.isEmpty ||
                    '${p['name']} ${p['molecule']}'.toLowerCase().contains(q),
              )
              .toList();
          final lat = ph['lat'] as num?;
          final lon = ph['lon'] as num?;
          final phone = (ph['phone'] ?? '') as String;
          final lines = (ph['opening_lines'] as List? ?? const [])
              .cast<String>();
          final address = [
            ph['address'],
            ph['commune'],
            ph['city'],
          ].whereType<String>().where((s) => s.isNotEmpty).toSet().join(', ');
          return PageList(
            top: 4,
            children: [
              HeroCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.local_pharmacy_rounded,
                            color: AppColors.primary,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ph['name'] as String,
                                style: const TextStyle(
                                  fontFamily: AppTheme.titleFont,
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              _OpenBadge(
                                open: ph['is_open'] == true,
                                text: ph['status'] as String,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (address.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _HeroLine(Icons.place_outlined, address),
                    ],
                    if (((ph['landmark'] ?? '') as String).isNotEmpty)
                      _HeroLine(
                        Icons.flag_outlined,
                        'Repère : ${ph['landmark']}',
                      ),
                    for (final l in lines.take(3))
                      _HeroLine(Icons.schedule_rounded, l),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        if (lat != null && lon != null)
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () =>
                                  openRoute(context, MapPlace.fromPharmacy(ph)),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.primary,
                                minimumSize: const Size(0, 44),
                              ),
                              icon: const Icon(
                                Icons.directions_rounded,
                                size: 18,
                              ),
                              label: const Text('Itinéraire'),
                            ),
                          ),
                        if (phone.isNotEmpty) ...[
                          if (lat != null) const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                SessionScope.read(context).api.record('call');
                                launchUrl(
                                  Uri(
                                    scheme: 'tel',
                                    path: phone.replaceAll(' ', ''),
                                  ),
                                );
                              },

                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.5),
                                ),
                                minimumSize: const Size(0, 44),
                              ),
                              icon: const Icon(Icons.call_rounded, size: 18),
                              label: const Text('Appeler'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                onChanged: (v) => setState(() => _filter = v),
                decoration: const InputDecoration(
                  hintText: 'Chercher dans cette pharmacie',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.textHint,
                  ),
                ),
              ),
              SectionTitle(
                '${shown.length} produit${shown.length > 1 ? 's' : ''} en vente',
              ),
              if (shown.isEmpty)
                const EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'Aucun produit trouvé',
                  message:
                      'Cette pharmacie ne vend pas encore ce produit sur APHYA.',
                )
              else
                ProductGrid(items: shown, showPharmacy: false),
            ],
          );
        },
      ),
    );
  }
}

class _OpenBadge extends StatelessWidget {
  const _OpenBadge({required this.open, required this.text});

  final bool open;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: open ? const Color(0xFF4ADE80) : Colors.white54,
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    ],
  );
}

class _HeroLine extends StatelessWidget {
  const _HeroLine(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: Colors.white70),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}
