import 'package:flutter/material.dart';

import '../../api/cart.dart';
import '../../components/page.dart';
import '../../components/pressable.dart';
import '../../components/product_image.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../orders/cart_view.dart';

/// Icône de chaque catégorie AphyaPharma (mêmes catégories que le site).
IconData categoryIcon(String key) => switch (key) {
  'douleur' => Icons.thermostat_rounded,
  'paludisme' => Icons.pest_control_rounded,
  'infections' => Icons.coronavirus_rounded,
  'respiratoire' => Icons.air_rounded,
  'digestion' => Icons.restaurant_rounded,
  'coeur' => Icons.monitor_heart_rounded,
  'diabete' => Icons.water_drop_rounded,
  'vitamines' => Icons.eco_rounded,
  'mere_enfant' => Icons.child_care_rounded,
  'peau' => Icons.clean_hands_rounded,
  'femme' => Icons.female_rounded,
  'materiel' => Icons.medical_services_rounded,
  _ => Icons.medication_rounded,
};

/// Alerte de péremption courte, envoyée par le serveur pour un lot qui expire
/// bientôt (null pour un produit normal).
Map<String, dynamic>? nearExpiryOf(Map<String, dynamic> p) {
  final n = p['near_expiry'];
  return n is Map ? n.cast<String, dynamic>() : null;
}

/// Montre l'alerte avant l'achat. Renvoie true si le patient confirme.
Future<bool> confirmNearExpiry(
  BuildContext context,
  String name,
  Map<String, dynamic> notice,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(
        Icons.event_busy_rounded,
        color: AppColors.warning,
        size: 34,
      ),
      title: Text((notice['title'] ?? 'Péremption proche') as String),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            (notice['message'] ?? '') as String,
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Ajouter'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Ajoute un produit au panier et propose d'ouvrir le panier.
/// Un lot à péremption courte demande d'abord une confirmation
/// (sauf s'il est déjà au panier ou si `confirmed` est vrai).
Future<void> addToCart(
  BuildContext context,
  Map<String, dynamic> p, {
  int quantity = 1,
  bool confirmed = false,
  bool buy = false,
}) async {
  final stockId0 = p['stock_id'] as int?;
  final notice = nearExpiryOf(p);
  if (stockId0 != null &&
      notice != null &&
      !confirmed &&
      CartScope.read(context).quantityOf(stockId0) == 0) {
    if (!await confirmNearExpiry(context, p['name'] as String, notice)) return;
    if (!context.mounted) return;
  }
  final cart = CartScope.read(context);
  final stockId = p['stock_id'] as int?;
  if (stockId == null) return;
  final before = cart.quantityOf(stockId);
  final now = cart.add(
    CartLine(
      stockId: stockId,
      name: p['name'] as String,
      molecule: (p['molecule'] ?? '') as String,
      image: (p['image'] ?? '') as String,
      price: p['price'] as num,
      pharmacyId: (p['pharmacy_id'] ?? 0) as int,
      pharmacy: (p['pharmacy'] ?? p['best_pharmacy'] ?? '') as String,
      rx: (p['rx'] ?? false) as bool,
      quantity: quantity,
      max: (p['available'] as int?) ?? Cart.maxPerItem,
    ),
  );
  if (buy) {
    // « Acheter » : ajouté au panier, puis payer, voir le panier ou continuer.
    final pharmacyId = (p['pharmacy_id'] ?? 0) as int;
    final choice = await showModalBottomSheet<_AfterBuy>(
      context: context,
      showDragHandle: true,
      builder: (_) => _AddedSheet(
        name: p['name'] as String,
        lines: cart.byPharmacy[pharmacyId] ?? const [],
        maxed: now == before,
      ),
    );
    if (!context.mounted ||
        choice == null ||
        choice == _AfterBuy.keepShopping) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CartView(
          buyPharmacyId: choice == _AfterBuy.pay ? pharmacyId : null,
        ),
      ),
    );
    return;
  }
  final text = now == before
      ? 'Quantité maximale atteinte pour ${p['name']}.'
      : '${p['name']} ajouté au panier.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: SnackBarAction(
          label: 'Voir le panier',
          textColor: const Color(0xFF93C5FD),
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const CartView())),
        ),
      ),
    );
}

enum _AfterBuy { pay, cart, keepShopping }

/// Confirmation après « Acheter » : le produit est au panier ; le patient
/// paie tout de suite, ouvre le panier ou continue ses achats.
class _AddedSheet extends StatelessWidget {
  const _AddedSheet({
    required this.name,
    required this.lines,
    required this.maxed,
  });

  final String name;
  final List<CartLine> lines;
  final bool maxed;

  @override
  Widget build(BuildContext context) {
    final total = lines.fold<num>(0, (a, l) => a + l.price * l.quantity);
    final boxes = lines.fold<int>(0, (a, l) => a + l.quantity);
    final pharmacy = lines.isEmpty ? '' : lines.first.pharmacy;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: const BoxDecoration(
                    color: AppColors.successSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: AppColors.success,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        maxed ? 'Déjà au panier' : 'Ajouté au panier',
                        style: const TextStyle(
                          fontFamily: AppTheme.titleFont,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        maxed ? '$name : quantité maximale atteinte.' : name,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    pharmacy,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${l.quantity} × ${l.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            formatF(l.price * l.quantity),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 14),
                  Row(
                    children: [
                      Text(
                        '$boxes boîte${boxes > 1 ? 's' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      Text(
                        formatF(total),
                        style: const TextStyle(
                          fontFamily: AppTheme.titleFont,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, _AfterBuy.pay),
              icon: const Icon(Icons.shopping_bag_rounded, size: 20),
              label: Text('Payer · ${formatF(total)}'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(context, _AfterBuy.cart),
              icon: const Icon(Icons.shopping_cart_outlined, size: 20),
              label: const Text('Voir le panier'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, _AfterBuy.keepShopping),
              child: const Text('Continuer'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Carte produit de la grille, comme sur le site : visuel de catégorie,
/// « Sur ordonnance », catégorie, nom, molécule, prix et bouton Réserver.
class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    this.onOpen,
    this.showPharmacy = true,
  });

  final Map<String, dynamic> product;
  final VoidCallback? onOpen;
  final bool showPharmacy;

  /// Proportions du visuel (largeur / hauteur), commun à toutes les cartes.
  static const double mediaRatio = 4 / 3;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final rx = p['rx'] == true;
    final offers = (p['offers'] as int?) ?? 1;
    final inCart = CartScope.of(
      context,
    ).quantityOf((p['stock_id'] as int?) ?? -1);
    final radius = BorderRadius.circular(20);
    final card = Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Visuel de taille fixe (4:3) : toutes les cartes ont la même hauteur,
            // quelle que soit la dimension de la photo envoyée.
            AspectRatio(
              aspectRatio: ProductCard.mediaRatio,
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ProductImage(
                      url: p['image'] as String?,
                      icon: categoryIcon((p['cat'] ?? '') as String),
                    ),
                    if (rx)
                      const Positioned(
                        left: 8,
                        top: 8,
                        child: _Badge('Sur ordonnance', AppColors.warning),
                      ),
                    if (inCart > 0)
                      Positioned(
                        right: 8,
                        top: 8,
                        child: _Badge('$inCart au panier', AppColors.primary),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p['name'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        height: 1.25,
                      ),
                    ),
                    if (((p['molecule'] ?? '') as String).isNotEmpty)
                      Text(
                        p['molecule'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    const Spacer(),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (offers > 1)
                            const TextSpan(
                              text: 'dès ',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          TextSpan(text: formatF(p['price'] as num)),
                        ],
                      ),
                      style: const TextStyle(
                        fontFamily: AppTheme.titleFont,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    if (showPharmacy)
                      Text(
                        offers > 1
                            ? '${p['best_pharmacy']} · $offers pharmacies'
                            : (p['best_pharmacy'] ?? p['pharmacy'] ?? '')
                                  as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: SizedBox(
                height: 40,
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => addToCart(context, p),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: const TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        child: const FittedBox(child: Text('Réserver')),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => addToCart(context, p, buy: true),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: const TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        child: const FittedBox(child: Text('Acheter')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Pressable(scale: 0.97, child: card);
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800),
    ),
  );
}

/// Grille de produits qui s'adapte à la largeur (2 colonnes sur téléphone,
/// 3 à 5 sur tablette).
class ProductGrid extends StatelessWidget {
  const ProductGrid({
    super.key,
    required this.items,
    this.onOpen,
    this.showPharmacy = true,
  });

  final List<Map<String, dynamic>> items;
  final void Function(Map<String, dynamic>)? onOpen;
  final bool showPharmacy;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = Layout.columns(c.maxWidth, 168);
      final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: items.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent:
              ((c.maxWidth - 12 * (cols - 1)) / cols) / ProductCard.mediaRatio +
              160 * scale,
        ),
        itemBuilder: (context, i) => FadeInItem(
          index: i,
          child: ProductCard(
            product: items[i],
            showPharmacy: showPharmacy,
            onOpen: onOpen == null ? null : () => onOpen!(items[i]),
          ),
        ),
      );
    },
  );
}
