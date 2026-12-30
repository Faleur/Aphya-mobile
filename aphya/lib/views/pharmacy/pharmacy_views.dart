import 'dart:async';

import 'package:flutter/material.dart';

import '../../components/lot_info.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/dynamic_form.dart';
import '../../components/pro_shell.dart';
import '../../components/product_image.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../orders/orders_view.dart';
import '../pro/pro_home_view.dart';
import 'payment_form.dart';
import '../../utils/altgr_input.dart';

/// Espace pharmacie : accueil, commandes, caisse, stock.
class PharmacyShell extends StatelessWidget {
  const PharmacyShell({super.key});

  @override
  Widget build(BuildContext context) => const ProShell(
    tabs: [
      (
        icon: Icons.home_outlined,
        selected: Icons.home_rounded,
        label: 'Accueil',
        page: ProHomeView(),
      ),
      (
        icon: Icons.shopping_bag_outlined,
        selected: Icons.shopping_bag_rounded,
        label: 'Commandes',
        page: PharmacyOrdersView(),
      ),
      (
        icon: Icons.point_of_sale_outlined,
        selected: Icons.point_of_sale_rounded,
        label: 'Caisse',
        page: PosView(),
      ),
      (
        icon: Icons.inventory_2_outlined,
        selected: Icons.inventory_2_rounded,
        label: 'Stock',
        page: StockView(),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Commandes
// ---------------------------------------------------------------------------
class PharmacyOrdersView extends StatefulWidget {
  const PharmacyOrdersView({super.key});

  @override
  State<PharmacyOrdersView> createState() => _PharmacyOrdersViewState();
}

class _PharmacyOrdersViewState extends State<PharmacyOrdersView> {
  final _loader = GlobalKey<ApiLoaderState>();
  String _state = 'en_cours';

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TabHeader('Commandes', eyebrow: 'Espace pharmacie'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'en_cours', label: Text('À traiter')),
              ButtonSegment(value: 'terminees', label: Text('Remises')),
              ButtonSegment(value: 'annulees', label: Text('Annulées')),
            ],
            selected: {_state},
            onSelectionChanged: (s) {
              setState(() => _state = s.first);
              _loader.currentState?.reload();
            },
          ),
        ),
        Expanded(
          child: ApiLoader(
            key: _loader,
            load: () => api.get('pharmacy/orders/', query: {'statut': _state}),
            builder: (context, data, reload) {
              final items = listOf(data['items']);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  if (items.isEmpty)
                    const EmptyState(
                      icon: Icons.shopping_bag_outlined,
                      title: 'Aucune commande ici',
                    ),
                  for (final o in items) ...[
                    OrderTile(
                      order: o,
                      forPharmacy: true,
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                PharmacyOrderView(orderId: o['id'] as int),
                          ),
                        );
                        reload();
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class PharmacyOrderView extends StatelessWidget {
  const PharmacyOrderView({super.key, required this.orderId});

  final int orderId;

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    final path = 'pharmacy/orders/$orderId/';
    return Scaffold(
      appBar: AppBar(title: Text('Commande #$orderId')),
      body: ApiLoader(
        load: () => api.get(path),
        builder: (context, o, reload) {
          final actions = o['actions'] as Map<String, dynamic>;
          final allergies = (o['allergies'] as List).cast<String>();

          Future<void> act(Map<String, dynamic> body) async {
            try {
              final res = await api.post(path, body);
              if (context.mounted) {
                showMessage(context, res['detail'] as String);
              }
              reload();
            } on ApiException catch (e) {
              if (context.mounted) showMessage(context, e.message);
              rethrow;
            }
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Text(
                'Patient : ${o['patient']}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              if (allergies.isNotEmpty)
                Text(
                  'Allergies déclarées : ${allergies.join(', ')}',
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              const SizedBox(height: 10),
              OrderSummary(order: o),
              if ((o['paid_at'] as String).isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Payée le ${o['paid_at']} · ${o['payment']}'
                  '${(o['payment_reference'] as String).isEmpty ? '' : ' · réf. ${o['payment_reference']}'}',
                ),
              ],
              if (o['declared_payment'] case final Map<String, dynamic> d)
                if (actions['pay'] == true) ...[
                  const SectionTitle('Achat payé par le patient'),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${o['total_label']} envoyés par ${d['operator']} '
                          'depuis le ${d['phone']}, réf. ${d['reference']}.',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          "Vérifiez dans votre compte Mobile Money que l'argent "
                          'est bien arrivé avant de confirmer.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.success,
                          ),
                          onPressed: () async {
                            var paper = false;
                            if (o['paper_needed'] == true) {
                              paper =
                                  await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: const Text('Ordonnance papier'),
                                      content: const Text(
                                        "Avez-vous contrôlé l'ordonnance papier "
                                        'du patient ?',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, false),
                                          child: const Text('Non'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: const Text('Oui, contrôlée'),
                                        ),
                                      ],
                                    ),
                                  ) ??
                                  false;
                              if (!paper) return;
                            }
                            try {
                              await act({
                                'action': 'pay',
                                'payment_method': 'mobile_money',
                                'payment_operator': d['operator_code'],
                                'payment_phone': d['phone'],
                                'payment_reference': d['reference'],
                                if (paper) 'paper_checked': true,
                              });
                            } on ApiException catch (_) {}
                          },
                          icon: const Icon(Icons.check_rounded),
                          label: const Text('Confirmer la réception'),
                        ),
                      ],
                    ),
                  ),
                ],
              if (actions['pay'] == true) ...[
                SectionTitle(
                  o['declared_payment'] != null
                      ? 'Encaisser autrement'
                      : 'Encaisser',
                ),
                AppCard(
                  child: PaymentForm(
                    options: o['payment_options'] as Map<String, dynamic>,
                    total: o['total_label'] as String,
                    paperNeeded: o['paper_needed'] == true,
                    onSubmit: (p) async {
                      try {
                        await act({'action': 'pay', ...p});
                      } on ApiException catch (_) {}
                    },
                  ),
                ),
              ],
              if (actions['complete'] == true) ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () =>
                      act({'action': 'complete'}).catchError((_) {}),
                  child: const Text('Médicaments remis au patient'),
                ),
              ],
              if (actions['cancel'] == true) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  onPressed: () async {
                    final reason = await _askReason(context);
                    if (reason != null) {
                      await act({
                        'action': 'cancel',
                        'reason': reason,
                      }).catchError((_) {});
                    }
                  },
                  child: const Text('Annuler la réservation'),
                ),
              ],
              if (listOf(o['timeline']).isNotEmpty) ...[
                const SectionTitle('Historique'),
                AppCard(child: OrderTimeline(listOf(o['timeline']))),
              ],
            ],
          );
        },
      ),
    );
  }
}

Future<String?> _askReason(BuildContext context) async {
  final c = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Motif'),
      content: TextField(
        controller: c,
        decoration: const InputDecoration(hintText: 'Produit indisponible…'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Retour'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Valider'),
        ),
      ],
    ),
  );
  return ok == true ? c.text.trim() : null;
}

// ---------------------------------------------------------------------------
// Caisse : vente directe et ordonnance par code
// ---------------------------------------------------------------------------
class PosView extends StatefulWidget {
  const PosView({super.key});

  @override
  State<PosView> createState() => _PosViewState();
}

class _PosViewState extends State<PosView> {
  final _loader = GlobalKey<ApiLoaderState>();
  final _cart = <int, int>{};
  String _q = '';
  Map<String, dynamic>? _receipt;
  ApiClient? _api;
  int? _owner;
  Timer? _timer;

  /// Produits à la caisse et vente en cours, gardée dans le compte.
  Future<Map<String, dynamic>> _load(ApiClient api) async {
    if (_timer?.isActive ?? false) await _saveCart();
    final data = await api.get('pharmacy/pos/');
    _api = api;
    _owner = data['owner'] as int?;
    _cart
      ..clear()
      ..addAll({
        for (final l in listOf(data['cart']))
          l['id'] as int: l['quantity'] as int,
      });
    return data;
  }

  void _setQuantity(int id, int quantity) {
    setState(() => quantity > 0 ? _cart[id] = quantity : _cart.remove(id));
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), _saveCart);
  }

  Future<void> _saveCart() async {
    _timer?.cancel();
    try {
      await _api?.post('pharmacy/pos/cart/', {
        'owner': _owner,
        'cart': [
          for (final e in _cart.entries) {'id': e.key, 'quantity': e.value},
        ],
      });
    } catch (_) {
      // Hors ligne : renvoyé au prochain changement.
    }
  }

  @override
  void dispose() {
    if (_timer?.isActive ?? false) _saveCart();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return ApiLoader(
      key: _loader,
      load: () => _load(api),
      builder: (context, data, reload) {
        final items = listOf(data['items']);
        final byId = {for (final s in items) s['id'] as int: s};
        _cart.removeWhere((id, _) => !byId.containsKey(id));
        final total = _cart.entries.fold<num>(
          0,
          (t, e) => t + (byId[e.key]!['price'] as num) * e.value,
        );
        final shown = items
            .where(
              (s) =>
                  _q.isEmpty ||
                  (s['name'] as String).toLowerCase().contains(
                    _q.toLowerCase(),
                  ),
            )
            .toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            TabHeader(
              'Caisse',
              eyebrow: 'Espace pharmacie',
              trailing: TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PrescriptionCounterView(),
                  ),
                ),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('Ordonnance'),
              ),
            ),
            if (_receipt != null) ...[
              ReceiptCard(sale: _receipt!),
              const SizedBox(height: 12),
            ],
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Chercher un produit',
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
            const SizedBox(height: 10),
            if (shown.isEmpty)
              const EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'Aucun produit en vente',
              ),
            for (final s in shown.take(40))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: AppColors.border),
                ),
                child: ListTile(
                  leading: ProductThumb(url: s['image'] as String?, size: 44),
                  title: Text(
                    s['name'] as String,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          s['price_label'],
                          '${s['quantity']} en stock',
                          if (s['requires_prescription'] == true)
                            'sur ordonnance',
                        ].join(' · '),
                      ),
                      LotInfo(
                        s['lot'] as Map<String, dynamic>?,
                        forPatient: false,
                        warn: s['expiring'] == true,
                      ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if ((_cart[s['id']] ?? 0) > 0) ...[
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => _setQuantity(
                            s['id'] as int,
                            _cart[s['id'] as int]! - 1,
                          ),
                        ),
                        Text(
                          '${_cart[s['id']]}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                      IconButton(
                        icon: const Icon(
                          Icons.add_circle_outline,
                          color: AppColors.primary,
                        ),
                        onPressed:
                            (_cart[s['id']] ?? 0) >= (s['quantity'] as int)
                            ? null
                            : () => _setQuantity(
                                s['id'] as int,
                                (_cart[s['id']] ?? 0) + 1,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_cart.isNotEmpty) ...[
              const SectionTitle('Panier'),
              AppCard(
                child: PaymentForm(
                  options: data['payment'] as Map<String, dynamic>,
                  total: formatCdf(total),
                  paperNeeded: _cart.keys.any(
                    (id) => byId[id]!['requires_prescription'] == true,
                  ),
                  submitLabel: 'Enregistrer la vente',
                  onSubmit: (p) async {
                    _timer?.cancel(); // la vente vide le panier du compte
                    try {
                      final res = await api.post('pharmacy/pos/sale/', {
                        'cart': [
                          for (final e in _cart.entries)
                            {'id': e.key, 'quantity': e.value},
                        ],
                        ...p,
                      });
                      if (!context.mounted) return;
                      showMessage(context, res['detail'] as String);
                      setState(() {
                        _receipt = res['sale'] as Map<String, dynamic>;
                        _cart.clear();
                      });
                      reload();
                    } on ApiException catch (e) {
                      if (context.mounted) showMessage(context, e.message);
                    }
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Servir une ordonnance APHYA à partir de son code.
class PrescriptionCounterView extends StatefulWidget {
  const PrescriptionCounterView({super.key});

  @override
  State<PrescriptionCounterView> createState() =>
      _PrescriptionCounterViewState();
}

class _PrescriptionCounterViewState extends State<PrescriptionCounterView> {
  final _code = TextEditingController();
  Map<String, dynamic>? _rx;
  Map<String, dynamic>? _sale;
  final _qty = <String, int>{};
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    setState(() {
      _busy = true;
      _error = null;
      _sale = null;
    });
    try {
      final rx = await SessionScope.read(
        context,
      ).api.get('pharmacy/prescription/', query: {'code': _code.text.trim()});
      setState(() {
        _rx = rx;
        _qty
          ..clear()
          ..addAll({
            for (final i in listOf(rx['items']))
              '${i['id']}': i['sellable'] as int,
          });
      });
    } on ApiException catch (e) {
      setState(() {
        _rx = null;
        _error = e.message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rx = _rx;
    return Scaffold(
      appBar: AppBar(title: const Text('Ordonnance APHYA')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: "Code de l'ordonnance",
                  ),
                  onSubmitted: (_) => _lookup(),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _busy ? null : _lookup,
                child: const Text('Vérifier'),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorBox(_error!),
          ],
          if (_sale != null) ...[
            const SizedBox(height: 12),
            ReceiptCard(sale: _sale!),
          ],
          if (rx != null) ...[
            const SizedBox(height: 16),
            Text(
              rx['patient'] as String,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            Text(
              '${rx['doctor']} · ${rx['date']} · ${rx['status_label']}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (rx['doctor_ok'] != true)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: ErrorBox(
                  "Le médecin n'est plus agréé : l'ordonnance ne peut pas être servie.",
                ),
              ),
            const SectionTitle('Médicaments'),
            for (final i in listOf(rx['items']))
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i['name']}${(i['dosage'] as String).isEmpty ? '' : ' · ${i['dosage']}'}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Prescrit ${i['prescribed']} · déjà servi ${i['served']} · reste ${i['remaining']}',
                    ),
                    Text(
                      i['stock'] == null
                          ? 'Pas en stock dans votre officine'
                          : 'En stock : ${i['stock']['name']} · ${i['stock']['price']} · ${i['stock']['available']} dispo',
                      style: TextStyle(
                        color: i['stock'] == null
                            ? AppColors.danger
                            : AppColors.textSecondary,
                      ),
                    ),
                    for (final a in (i['alerts'] as List).cast<String>())
                      Text(
                        a,
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if ((i['sellable'] as int) > 0)
                      Row(
                        children: [
                          const Text('À délivrer'),
                          const Spacer(),
                          IconButton(
                            onPressed: (_qty['${i['id']}'] ?? 0) > 0
                                ? () => setState(
                                    () => _qty['${i['id']}'] =
                                        _qty['${i['id']}']! - 1,
                                  )
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text(
                            '${_qty['${i['id']}']}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          IconButton(
                            onPressed:
                                (_qty['${i['id']}'] ?? 0) <
                                    (i['sellable'] as int)
                                ? () => setState(
                                    () => _qty['${i['id']}'] =
                                        _qty['${i['id']}']! + 1,
                                  )
                                : null,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            if (rx['can_sell'] == true) ...[
              const SectionTitle('Paiement'),
              AppCard(
                child: PaymentForm(
                  options: rx['payment'] as Map<String, dynamic>,
                  total: 'selon les quantités choisies',
                  submitLabel: 'Délivrer et encaisser',
                  onSubmit: (p) async {
                    try {
                      final res = await SessionScope.read(context).api.post(
                        'pharmacy/prescription/',
                        {'code': rx['code'], 'quantities': _qty, ...p},
                      );
                      if (!context.mounted) return;
                      showMessage(context, res['detail'] as String);
                      final sale = res['sale'] as Map<String, dynamic>;
                      await _lookup();
                      setState(() => _sale = sale);
                    } on ApiException catch (e) {
                      if (context.mounted) showMessage(context, e.message);
                    }
                  },
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stock et lots
// ---------------------------------------------------------------------------
class StockView extends StatefulWidget {
  const StockView({super.key});

  @override
  State<StockView> createState() => _StockViewState();
}

class _StockViewState extends State<StockView> {
  final _loader = GlobalKey<ApiLoaderState>();
  String _filter = '';
  String _q = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _edit(
    Map<String, dynamic>? lot,
    List<Map<String, dynamic>> catalog,
  ) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => LotView(lot: lot, catalog: catalog),
      ),
    );
    if (saved == true) _loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return ApiLoader(
      key: _loader,
      load: () => api.get(
        'pharmacy/stock/',
        query: {
          if (_filter.isNotEmpty) 'filtre': _filter,
          if (_q.isNotEmpty) 'q': _q,
        },
      ),
      builder: (context, data, reload) {
        final items = listOf(data['items']);
        final catalog = listOf(data['catalog']);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            TabHeader(
              'Stock et lots',
              eyebrow: 'Espace pharmacie',
              trailing: TextButton.icon(
                onPressed: catalog.isEmpty ? null : () => _edit(null, catalog),
                icon: const Icon(Icons.add),
                label: const Text('Entrée'),
              ),
            ),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Chercher un produit',
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), () {
                  _q = v.trim();
                  reload();
                });
              },
            ),
            const SizedBox(height: 8),
            // Filtres sur une seule ligne qui défile.
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                spacing: 8,
                children: [
                  for (final (value, label) in const [
                    ('', 'Tous'),
                    ('low', 'Stock faible'),
                    ('expiring', 'Périment sous 90 j'),
                    ('expired', 'Périmés'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _filter == value,
                      onSelected: (_) {
                        setState(() => _filter = value);
                        reload();
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              const EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'Aucun lot',
              ),
            for (final s in items) ...[
              AppCard(
                onTap: () => _edit(s, catalog),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ProductThumb(url: s['image'] as String?, size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            s['name'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          s['price_label'] as String,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${s['quantity']} unités',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    LotInfo(
                      s['lot'] as Map<String, dynamic>?,
                      forPatient: false,
                      warn: s['expiring'] == true || s['expired'] == true,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      children: [
                        if (s['expired'] == true)
                          const StatusDot('Périmé', color: AppColors.danger),
                        if (s['expired'] != true && s['expiring'] == true)
                          const StatusDot(
                            'Péremption proche',
                            color: AppColors.warning,
                          ),
                        if (s['low'] == true)
                          const StatusDot(
                            'Stock faible',
                            color: AppColors.warning,
                          ),
                        StatusDot(
                          s['is_active'] == true
                              ? 'En vente'
                              : 'Retiré de la vente',
                          color: s['is_active'] == true
                              ? AppColors.success
                              : AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

/// Modifier un lot, ou ajouter une entrée de stock depuis le catalogue de l'officine.
class LotView extends StatefulWidget {
  const LotView({super.key, required this.lot, required this.catalog});

  final Map<String, dynamic>? lot;
  final List<Map<String, dynamic>> catalog;

  @override
  State<LotView> createState() => _LotViewState();
}

class _LotViewState extends State<LotView> {
  late final _qty = TextEditingController(
    text: widget.lot == null ? '' : '${widget.lot!['quantity']}',
  );
  late final _price = TextEditingController(
    text: widget.lot == null
        ? ''
        : (widget.lot!['price'] as num).toStringAsFixed(0),
  );
  late final _batch = TextEditingController(
    text: (widget.lot?['batch'] ?? '') as String,
  );
  late final _license = TextEditingController(
    text: (widget.lot?['manufacturing_license'] ?? '') as String,
  );
  late final _threshold = TextEditingController(
    text: '${widget.lot?['threshold'] ?? 10}',
  );
  late String _expiry = (widget.lot?['expiry'] ?? '') as String;
  late String _made = (widget.lot?['manufacturing_date'] ?? '') as String;
  late bool _active = (widget.lot?['is_active'] ?? true) as bool;
  int? _medication;
  String? _error;
  bool _busy = false;

  bool get _isNew => widget.lot == null;

  @override
  void dispose() {
    for (final c in [_qty, _price, _batch, _license, _threshold]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Même règle que le serveur (users/lot_rules.py) : vérifiée avant l'envoi.
  String? _lotProblem() {
    final missing = [
      if (_license.text.trim().length < 2) 'licence de fabrication',
      if (_batch.text.trim().length < 2) 'n° de lot',
      if (_made.isEmpty) 'date de fabrication',
      if (_expiry.isEmpty) "date d'expiration",
    ];
    if (missing.isNotEmpty) return 'À renseigner : ${missing.join(', ')}.';
    final today = DateUtils.dateOnly(DateTime.now());
    final made = DateTime.parse(_made);
    final expiry = DateTime.parse(_expiry);
    if (made.isAfter(today)) {
      return 'La date de fabrication ne peut pas être dans le futur.';
    }
    if (!expiry.isAfter(made)) {
      return "La date d'expiration doit être après la fabrication.";
    }
    if (!expiry.isAfter(today)) {
      return "Ce lot est périmé (ou périme aujourd'hui) : il ne peut pas entrer en stock.";
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _lotProblem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = SessionScope.read(context).api;
    try {
      final res = _isNew
          ? await api.post('pharmacy/stock/', {
              'medication_id': _medication,
              'quantity': _qty.text,
              'price': _price.text,
              'manufacturing_license': _license.text.trim(),
              'batch_number': _batch.text.trim(),
              'manufacturing_date': _made,
              'expiry_date': _expiry,
              'low_stock_threshold': _threshold.text,
            })
          : await api.post('pharmacy/stock/${widget.lot!['id']}/', {
              'quantity': _qty.text,
              'price': _price.text,
              'manufacturing_license': _license.text.trim(),
              'batch_number': _batch.text.trim(),
              'manufacturing_date': _made,
              'expiry_date': _expiry,
              'low_stock_threshold': _threshold.text,
              'is_active': _active,
            });
      if (!mounted) return;
      showMessage(context, res['detail'] as String);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Entrée de stock' : widget.lot!['name'] as String),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (_isNew) ...[
            DropdownButtonFormField<int>(
              initialValue: _medication,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Produit du catalogue',
              ),
              items: [
                for (final m in widget.catalog)
                  DropdownMenuItem(
                    value: m['id'] as int,
                    child: Text(m['name'] as String),
                  ),
              ],
              onChanged: (v) => setState(() => _medication = v),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _qty,
            inputFormatters: const [AsciiDigitsFormatter()],
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: _isNew ? 'Quantité reçue' : 'Quantité en stock',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _price,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Prix de vente (CDF)'),
          ),
          const SizedBox(height: 12),
          const _LotHeader(),
          TextField(
            controller: _license,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'N° de licence de fabrication',
              hintText: 'Ex. : AMM 1234/MSP',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _batch,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'N° de lot'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _DateField(
                  label: 'Fabrication',
                  value: _made,
                  first: DateTime(DateTime.now().year - 10),
                  last: DateTime.now(),
                  onPicked: (v) => setState(() => _made = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _DateField(
                  label: 'Expiration',
                  value: _expiry,
                  first: DateTime.now().add(const Duration(days: 1)),
                  last: DateTime(DateTime.now().year + 10),
                  onPicked: (v) => setState(() => _expiry = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _threshold,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: "Seuil d'alerte stock faible",
            ),
          ),
          if (!_isNew)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('En vente'),
              subtitle: const Text(
                'Un lot périmé, sans prix ou aux infos incomplètes reste retiré de la vente.',
              ),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            ErrorBox(_error!),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Enregistrement…' : 'Enregistrer'),
          ),
        ],
      ),
    );
  }
}

class _LotHeader extends StatelessWidget {
  const _LotHeader();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 8, bottom: 10),
    child: Row(
      children: [
        Icon(Icons.qr_code_2_rounded, color: AppColors.primary, size: 20),
        SizedBox(width: 8),
        Text(
          'Lot (obligatoire)',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
      ],
    ),
  );
}

/// Champ date (AAAA-MM-JJ envoyé au serveur, JJ/MM/AAAA affiché).
class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.first,
    required this.last,
    required this.onPicked,
  });

  final String label;
  final String value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) {
    final current = DateTime.tryParse(value);
    return InkWell(
      onTap: () async {
        var initial = current ?? (last.isBefore(DateTime.now()) ? last : first);
        if (initial.isBefore(first)) initial = first;
        if (initial.isAfter(last)) initial = last;
        final picked = await showDatePicker(
          context: context,
          firstDate: first,
          lastDate: last,
          initialDate: initial,
        );
        if (picked != null) {
          onPicked(
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}',
          );
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.event_rounded, size: 20),
        ),
        child: Text(
          current == null
              ? 'Choisir'
              : '${current.day.toString().padLeft(2, '0')}/${current.month.toString().padLeft(2, '0')}/${current.year}',
        ),
      ),
    );
  }
}
