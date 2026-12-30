import 'package:flutter/material.dart';

import '../../components/lot_info.dart';

import '../../api/api_client.dart';
import '../../api/cart.dart';
import '../../api/session.dart';
import '../../components/aphya_logo.dart';
import '../../components/page.dart';
import '../../components/product_image.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../main_shell.dart';
import '../pharma/catalog_widgets.dart';
import 'orders_view.dart';

/// Mon panier, comme sur le site : un panier par pharmacie, quantités,
/// contrôle ordonnance et allergies, puis « Réserver » (paiement au retrait)
/// ou « Acheter » (réservé d'abord, puis payé par Mobile Money ; la pharmacie
/// confirme la réception). `buyPharmacyId` ouvre directement le paiement de cette pharmacie.
class CartView extends StatefulWidget {
  const CartView({super.key, this.buyPharmacyId});

  final int? buyPharmacyId;

  @override
  State<CartView> createState() => _CartViewState();
}

class _CartViewState extends State<CartView> {
  /// Infos à jour du serveur pour chaque ligne (ordonnance, allergies).
  final Map<int, Map<String, dynamic>> _server = {};
  bool _checking = true;
  int? _busyPharmacy;
  String? _error;

  /// Numéros Mobile Money de chaque pharmacie.
  final Map<int, List<Map<String, dynamic>>> _payTo = {};
  bool _autoBuyDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _check();
      final id = widget.buyPharmacyId;
      if (!mounted || id == null || _autoBuyDone) return;
      _autoBuyDone = true;
      if (CartScope.read(context).byPharmacy.containsKey(id)) _buy(id);
    });
  }

  Future<void> _check() async {
    final cart = CartScope.read(context);
    await cart.refresh(); // produits ajoutés sur le site
    if (!mounted) return;
    if (cart.isEmpty) {
      setState(() => _checking = false);
      return;
    }
    try {
      final data = await SessionScope.read(
        context,
      ).api.post('patient/cart/', cart.payload());
      if (!mounted) return;
      final missing = (data['missing'] as List? ?? const []).length;
      cart.syncFrom(data);
      setState(() {
        _server.clear();
        _payTo.clear();
        for (final g in listOf(data['groups'])) {
          final ph = g['pharmacy'];
          if (ph is Map && ph['id'] is int) {
            _payTo[ph['id'] as int] = listOf(g['pay_to']);
          }
          for (final l in listOf(g['lines'])) {
            _server[l['stock_id'] as int] = l;
          }
        }
        _error = missing > 0
            ? '$missing produit${missing > 1 ? 's ne sont' : " n'est"} plus disponible${missing > 1 ? 's' : ''} : '
                  'retiré${missing > 1 ? 's' : ''} du panier.'
            : null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  /// Lignes de cette pharmacie à péremption proche (d'après le serveur).
  List<String> _nearExpiry(int pharmacyId) => [
    for (final l
        in CartScope.read(context).byPharmacy[pharmacyId] ?? const <CartLine>[])
      if (nearExpiryOf(_server[l.stockId] ?? const {}) case final n?)
        '${l.name} : expire le ${n['expiry']}',
  ];

  /// « Acheter » : le serveur réserve d'abord (stock, allergies, prix), et
  /// seulement ensuite le patient envoie l'argent. Il ne paie jamais une
  /// commande que le serveur aurait refusée.
  Future<void> _buy(int pharmacyId) async {
    final lines =
        CartScope.read(context).byPharmacy[pharmacyId] ?? const <CartLine>[];
    if (lines.isEmpty) return;
    if ((_payTo[pharmacyId] ?? const []).isEmpty) {
      showMessage(
        context,
        "Cette pharmacie n'a pas encore de numéro Mobile Money : réservez et payez au retrait.",
      );
      return;
    }
    final total = lines.fold<num>(0, (a, l) => a + l.price * l.quantity);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Acheter pour ${formatF(total)} ?'),
        content: Text(
          '${lines.first.pharmacy} met vos médicaments de côté, puis vous '
          'payez par Mobile Money.',
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _reserve(pharmacyId, payNow: true);
  }

  /// Envoie la commande. Sans réponse, un seul nouvel essai avec la même clé :
  /// si le premier envoi était arrivé, le serveur renvoie cette commande.
  Future<Map<String, dynamic>> _send(Map<String, dynamic> body) async {
    final api = SessionScope.read(context).api;
    try {
      return await api.post('patient/orders/', body);
    } on ApiException catch (e) {
      if (!e.isOffline) rethrow;
      return api.post('patient/orders/', body);
    }
  }

  Future<void> _reserve(
    int pharmacyId, {
    bool confirm = false,
    bool confirmExpiry = false,
    bool payNow = false,
  }) async {
    final cart = CartScope.read(context);
    // Même règle que le site : un lot proche de la péremption se confirme
    // au moment de réserver.
    final near = _nearExpiry(pharmacyId);
    if (near.isNotEmpty && !confirmExpiry) {
      if (!await _confirmExpiry(near.join('\n'))) return;
      if (!mounted) return;
      confirmExpiry = true;
    }
    setState(() => _busyPharmacy = pharmacyId);
    try {
      final res = await _send({
        ...cart.payload(pharmacyId),
        'client_key': cart.orderKey(pharmacyId),
        'confirm_allergy': confirm,
        'confirm_expiry': confirmExpiry,
      });
      if (!mounted) return;
      cart.removePharmacy(pharmacyId);
      if (!payNow) showMessage(context, res['detail'] as String);
      final order = res['order'] as Map<String, dynamic>;
      final route = MaterialPageRoute<void>(
        builder: (_) =>
            OrderDetailView(orderId: order['id'] as int, payNow: payNow),
      );
      if (cart.isEmpty) {
        Navigator.of(context).pushReplacement(route);
      } else {
        Navigator.of(context).push(route);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.needsExpiryConfirmation && !confirmExpiry) {
        // Le serveur a vu une date que le téléphone ne connaissait pas encore.
        await _check();
        if (!mounted) return;
        final ok = await _confirmExpiry(e.message);
        if (ok && mounted) {
          return _reserve(
            pharmacyId,
            confirm: confirm,
            confirmExpiry: true,
            payNow: payNow,
          );
        }
      } else if (e.needsConfirmation && !confirm) {
        final ok = await _confirmAllergy(e.message);
        if (ok && mounted) {
          return _reserve(
            pharmacyId,
            confirm: true,
            confirmExpiry: confirmExpiry,
            payNow: payNow,
          );
        }
      } else if (e.priceChanged) {
        await _check();
        if (mounted) showMessage(context, e.message);
      } else if (e.isOffline) {
        showMessage(
          context,
          '${e.message} La commande ne sera pas passée deux fois.',
        );
      } else {
        showMessage(context, e.message);
      }
    } finally {
      if (mounted) setState(() => _busyPharmacy = null);
    }
  }

  Future<bool> _confirmExpiry(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(
            Icons.event_busy_rounded,
            color: AppColors.warning,
            size: 32,
          ),
          title: const Text('Péremption proche'),
          content: Text(
            '$message\n\nVérifiez que vous aurez fini le traitement avant cette date.',
          ),
          actionsAlignment: MainAxisAlignment.spaceBetween,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Continuer'),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool> _confirmAllergy(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.danger,
            size: 32,
          ),
          title: const Text('Alerte allergie'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: () => Navigator.pop(c, true),
              child: const Text("J'ai eu l'avis d'un soignant"),
            ),
          ],
        ),
      ) ??
      false;

  void _goSearch() {
    MainShell.requestTab(1);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.of(context);
    final groups = cart.byPharmacy;
    return AppPage(
      title: 'Mon panier',
      subtitle: 'Réservez (payé au retrait) ou achetez par Mobile Money.',
      actions: [
        if (!cart.isEmpty)
          TextButton.icon(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Vider le panier ?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Non'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Vider'),
                    ),
                  ],
                ),
              );
              if (ok == true) cart.clear();
            },
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Vider'),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          ),
      ],
      body: _checking
          ? const Center(child: AphyaLoader())
          : cart.isEmpty
          ? _Empty(onSearch: _goSearch)
          : RefreshIndicator(
              onRefresh: _check,
              child: PageList(
                top: 6,
                children: [
                  if (_error != null) ...[
                    AppCard(
                      color: AppColors.warningSoft,
                      borderColor: const Color(0xFFFED7AA),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.warning,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (groups.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Une réservation = une pharmacie. Vous avez ${groups.length} pharmacies : '
                              'réservez chacune séparément.',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final entry in groups.entries) ...[
                    _PharmacyCart(
                      lines: entry.value,
                      server: _server,
                      busy: _busyPharmacy == entry.key,
                      onReserve: _busyPharmacy == null
                          ? () => _reserve(entry.key)
                          : null,
                      onBuy:
                          _busyPharmacy == null &&
                              (_payTo[entry.key] ?? const []).isNotEmpty
                          ? () => _buy(entry.key)
                          : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
              ),
            ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => PageList(
    top: 30,
    children: [
      Center(
        child: Container(
          width: 96,
          height: 96,
          decoration: const BoxDecoration(
            color: AppColors.primarySoft,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.shopping_basket_outlined,
            size: 44,
            color: AppColors.primary,
          ),
        ),
      ),
      const SizedBox(height: 18),
      const Text(
        'Votre panier est vide',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTheme.titleFont,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'Cherchez un médicament et réservez-le dans la pharmacie de votre choix.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.textSecondary, height: 1.45),
      ),
      const SizedBox(height: 20),
      Center(
        child: FilledButton.icon(
          onPressed: onSearch,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 26),
          ),
          icon: const Icon(Icons.search_rounded),
          label: const Text('Chercher'),
        ),
      ),
    ],
  );
}

class _PharmacyCart extends StatelessWidget {
  const _PharmacyCart({
    required this.lines,
    required this.server,
    required this.busy,
    required this.onReserve,
    required this.onBuy,
  });

  final List<CartLine> lines;
  final Map<int, Map<String, dynamic>> server;
  final bool busy;
  final VoidCallback? onReserve;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.of(context);
    final total = lines.fold<num>(0, (a, l) => a + l.price * l.quantity);
    final boxes = lines.fold<int>(0, (a, l) => a + l.quantity);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const IconTile(Icons.local_pharmacy_rounded, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lines.first.pharmacy,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                      Text(
                        '${lines.length} produit${lines.length > 1 ? 's' : ''} · $boxes boîte${boxes > 1 ? 's' : ''}',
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
          ),
          const Divider(height: 1),
          for (final (i, l) in lines.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            _Line(line: l, info: server[l.stockId], cart: cart),
          ],
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            decoration: const BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    Text(
                      formatF(total),
                      style: const TextStyle(
                        fontFamily: AppTheme.titleFont,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (busy)
                  const SizedBox(
                    height: 48,
                    child: Center(child: AphyaLoader(size: 28)),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onReserve,
                          icon: const Icon(
                            Icons.event_available_rounded,
                            size: 19,
                          ),
                          label: const Text('Réserver'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: onBuy,
                          icon: const Icon(
                            Icons.shopping_bag_rounded,
                            size: 19,
                          ),
                          label: const Text('Acheter'),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Text(
                  onBuy == null
                      ? 'Réserver : vous payez au retrait. Achat Mobile Money indisponible pour cette pharmacie.'
                      : 'Réserver : vous payez au retrait. Acheter : vous payez maintenant par Mobile Money.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.line, required this.info, required this.cart});

  final CartLine line;
  final Map<String, dynamic>? info;
  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final alerts = (info?['alerts'] as List? ?? const []).cast<String>();
    final rx = (info?['prescription'] ?? '') as String;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProductThumb(url: line.image, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.name,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (line.molecule.isNotEmpty)
                      Text(
                        line.molecule,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatF(line.price)} / boîte',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    if (info?['lot'] is Map)
                      LotInfo(
                        (info!['lot'] as Map).cast<String, dynamic>(),
                        warn: nearExpiryOf(info!) != null,
                      ),
                    if (nearExpiryOf(info ?? const {}) case final n?)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Tag(
                          'Expire le ${n['expiry']}',
                          color: AppColors.warning,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                formatF(line.price * line.quantity),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              IconButton(
                tooltip: 'Retirer',
                visualDensity: VisualDensity.compact,
                onPressed: () => cart.remove(line.stockId),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 19,
                  color: AppColors.textHint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _Stepper(
                value: line.quantity,
                max: line.max,
                onChanged: (v) => cart.setQuantity(line.stockId, v),
              ),
              const SizedBox(width: 10),
              if (rx.isNotEmpty)
                Flexible(
                  child: Tag(
                    rx,
                    color: rx.startsWith('Couvert')
                        ? AppColors.success
                        : AppColors.warning,
                    icon: Icons.description_outlined,
                  ),
                )
              else if (line.rx)
                const Flexible(
                  child: Tag('Sur ordonnance', color: AppColors.warning),
                ),
            ],
          ),
          for (final a in alerts)
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 17,
                    color: AppColors.danger,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      a,
                      style: const TextStyle(
                        color: AppColors.dangerText,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.max,
    required this.onChanged,
  });

  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, String tip, VoidCallback? onTap) => IconButton(
      tooltip: tip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
      icon: Icon(icon, size: 18),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(
            value <= 1 ? Icons.delete_outline_rounded : Icons.remove_rounded,
            'Diminuer',
            () => onChanged(value - 1),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          btn(
            Icons.add_rounded,
            'Augmenter',
            value >= max ? null : () => onChanged(value + 1),
          ),
        ],
      ),
    );
  }
}
