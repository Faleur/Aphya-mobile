import 'package:flutter/material.dart';

import '../../components/lot_info.dart';

import '../find/route_map_view.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import 'pay_sheet.dart';

Color orderColor(String status) => switch (status) {
  'reserved' => AppColors.warning,
  'paid' => AppColors.primary,
  'completed' => AppColors.success,
  _ => AppColors.danger,
};

/// Ligne de commande (patient ou pharmacie).
class OrderTile extends StatelessWidget {
  const OrderTile({
    super.key,
    required this.order,
    required this.onTap,
    this.forPharmacy = false,
  });

  final Map<String, dynamic> order;
  final VoidCallback onTap;
  final bool forPharmacy;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    child: Row(
      children: [
        const IconTile(Icons.shopping_bag_outlined, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                forPharmacy
                    ? order['patient'] as String
                    : order['pharmacy'] as String,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                'Commande #${order['id']} · ${order['count']} article(s) · ${order['date']}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 4),
              StatusDot(
                order['status_label'] as String,
                color: orderColor(order['status'] as String),
              ),
            ],
          ),
        ),
        Text(
          order['total_label'] as String,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

/// Mes commandes (onglet « Commandes ») : filtres comme sur le site.
class OrdersList extends StatefulWidget {
  const OrdersList({super.key});

  @override
  State<OrdersList> createState() => OrdersListState();
}

class OrdersListState extends State<OrdersList> {
  final _loader = GlobalKey<ApiLoaderState>();
  String _filter = 'all';

  static bool _match(String f, String status) => switch (f) {
    'open' => status == 'reserved' || status == 'paid',
    'done' => status == 'completed',
    'cancelled' => status == 'cancelled' || status == 'expired',
    _ => true,
  };

  Future<void> reload() async => _loader.currentState?.reload();

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    return ApiLoader(
      key: _loader,
      load: () => api.get('patient/orders/'),
      builder: (context, data, reload) {
        final all = listOf(data['items']);
        int count(String f) =>
            all.where((o) => _match(f, o['status'] as String)).length;
        final shown = all
            .where((o) => _match(_filter, o['status'] as String))
            .toList();
        return PageList(
          top: 0,
          bottom: 96,
          children: [
            FilterPills<String>(
              options: const [
                ('all', 'Toutes'),
                ('open', 'En cours'),
                ('done', 'Récupérées'),
                ('cancelled', 'Annulées'),
              ],
              counts: {
                'all': all.length,
                'open': count('open'),
                'done': count('done'),
                'cancelled': count('cancelled'),
              },
              value: _filter,
              onChanged: (v) => setState(() => _filter = v),
            ),
            const SizedBox(height: 14),
            if (shown.isEmpty)
              const EmptyState(
                icon: Icons.shopping_bag_outlined,
                title: 'Aucune commande',
              )
            else
              for (final o in shown) ...[
                _OrderCard(
                  order: o,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            OrderDetailView(orderId: o['id'] as int),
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
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.onTap});

  final Map<String, dynamic> order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final status = o['status'] as String;
    final color = orderStatusColor(status);
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconTile(Icons.local_pharmacy_rounded, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o['pharmacy'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '#${o['id']} · ${(o['date'] as String).split(' ').first}',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              Tag(
                orderStatusShort(status, o['status_label'] as String),
                color: color,
              ),
            ],
          ),
          if (((o['summary'] ?? '') as String).isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              o['summary'] as String,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textBody, fontSize: 13.5),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            formatF(o['total'] as num),
            style: const TextStyle(
              fontFamily: AppTheme.titleFont,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mes commandes, ouvert depuis un autre écran.
class OrdersView extends StatelessWidget {
  const OrdersView({super.key});

  @override
  Widget build(BuildContext context) =>
      const AppPage(title: 'Mes commandes', body: OrdersList());
}

/// Détail d'une commande (site : patient/orders/{id}/) : étapes, numéro de retrait,
/// médicaments, pharmacie et itinéraire, annulation, produit périmé.
class OrderDetailView extends StatefulWidget {
  const OrderDetailView({
    super.key,
    required this.orderId,
    this.payNow = false,
  });

  final int orderId;

  /// « Acheter » : ouvre tout de suite le paiement Mobile Money.
  final bool payNow;

  @override
  State<OrderDetailView> createState() => _OrderDetailViewState();
}

class _OrderDetailViewState extends State<OrderDetailView> {
  late bool _openPayment = widget.payNow;

  Future<void> _pay(
    Map<String, dynamic> order,
    Future<void> Function() reload,
  ) async {
    final sent = await showPaySheet(context, order);
    if (!mounted) return;
    if (sent) {
      showMessage(
        context,
        'Paiement transmis. La pharmacie vérifie la réception.',
      );
    }
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api;
    final orderId = widget.orderId;
    return AppPage(
      title: 'Commande #$orderId',
      backLabel: 'Mes commandes',
      body: ApiLoader(
        load: () => api.get('patient/orders/$orderId/'),
        builder: (context, o, reload) {
          final status = o['status'] as String;
          final items = listOf(o['items']);
          final ph = o['pharmacy_info'] as Map<String, dynamic>;
          final lat = ph['lat'] as num?;
          final lon = ph['lon'] as num?;
          final open = status == 'reserved' || status == 'paid';
          final canPay = listOf(o['pay_to']).isNotEmpty;
          if (_openPayment) {
            _openPayment = false;
            if (canPay) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _pay(o, reload);
              });
            }
          }
          return PageList(
            top: 4,
            children: [
              Row(
                children: [
                  Tag(
                    orderStatusShort(status, o['status_label'] as String),
                    color: orderStatusColor(status),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    o['date'] as String,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (status != 'cancelled' && status != 'expired')
                _Steps(status: status),
              if (open) ...[
                const SizedBox(height: 14),
                HeroCard(
                  dark: true,
                  child: Row(
                    children: [
                      CodeChip('#$orderId', large: true),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          status == 'paid'
                              ? 'Déjà payée. Donnez ce numéro au comptoir.'
                              : o['declared_payment'] != null
                              ? 'Paiement envoyé : la pharmacie le vérifie. Donnez ce numéro au comptoir.'
                              : 'Donnez ce numéro au comptoir. Vous réglerez ${formatF(o['total'] as num)} sur place.',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (o['paper_needed'] == true) ...[
                const SizedBox(height: 10),
                const Tag(
                  'Ordonnance papier à présenter',
                  color: AppColors.warning,
                  icon: Icons.description_outlined,
                ),
              ],
              if ((o['cancel_reason'] as String).isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Motif : ${o['cancel_reason']}',
                  style: const TextStyle(color: AppColors.danger),
                ),
              ],
              const SectionTitle('Médicaments'),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, it) in items.indexed) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${it['quantity']} × ${it['name']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  it['total'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            LotInfo(it['lot'] as Map<String, dynamic>?),
                            if (it['claimable'] == true)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () => _claim(context, it, reload),
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.danger,
                                  ),
                                  icon: const Icon(
                                    Icons.report_outlined,
                                    size: 17,
                                  ),
                                  label: const Text('Périmé ?'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Row(
                        children: [
                          const Text(
                            'Total',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          Text(
                            formatF(o['total'] as num),
                            style: const TextStyle(
                              fontFamily: AppTheme.titleFont,
                              fontWeight: FontWeight.w800,
                              fontSize: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Pharmacie'),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ph['name'] as String,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    if ((ph['address'] as String).isNotEmpty)
                      Text(
                        ph['address'] as String,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    const SizedBox(height: 4),
                    StatusDot(
                      ph['status'] as String,
                      color: ph['is_open'] == true
                          ? AppColors.success
                          : AppColors.textSecondary,
                    ),
                    if (lat != null && lon != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () =>
                            openRoute(context, MapPlace.fromPharmacy(ph)),
                        icon: const Icon(Icons.directions_rounded, size: 18),
                        label: const Text('Itinéraire'),
                      ),
                    ],
                  ],
                ),
              ),
              if ((o['payment_help'] ?? '') != '' && o['paid_at'] == '') ...[
                const SizedBox(height: 10),
                AppCard(
                  color: o['declared_payment'] != null
                      ? AppColors.successSoft
                      : AppColors.surfaceMuted,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        o['declared_payment'] != null
                            ? Icons.verified_rounded
                            : Icons.payments_outlined,
                        size: 20,
                        color: o['declared_payment'] != null
                            ? AppColors.success
                            : AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${o['payment_help']}',
                          style: const TextStyle(fontSize: 13, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (canPay) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => _pay(o, reload),
                  icon: const Icon(Icons.phone_android_rounded, size: 19),
                  label: const Text('Payer'),
                ),
              ],
              if (o['paid_at'] != '') ...[
                const SizedBox(height: 10),
                Text(
                  'Payée le ${o['paid_at']} · ${o['payment']}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
              if (listOf(o['timeline']).isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text(
                  'Historique',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 8),
                AppCard(child: OrderTimeline(listOf(o['timeline']))),
              ],
              if (o['can_cancel'] == true) ...[
                const SizedBox(height: 22),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  onPressed: () => _cancel(context, reload),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Annuler'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _cancel(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final api = SessionScope.read(context).api;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Annuler la réservation ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Non'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Oui, annuler'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final res = await api.post('patient/orders/${widget.orderId}/cancel/');
      if (context.mounted) showMessage(context, res['detail'] as String);
      reload();
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  Future<void> _claim(
    BuildContext context,
    Map<String, dynamic> item,
    Future<void> Function() reload,
  ) async {
    final api = SessionScope.read(context).api;
    final text = TextEditingController();
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(c).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Produit périmé : ${item['name']}',
              style: const TextStyle(
                fontFamily: AppTheme.titleFont,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: text,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Décrivez le problème',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(c, text.text),
              child: const Text('Envoyer'),
            ),
          ],
        ),
      ),
    );
    if (message == null || !context.mounted) return;
    try {
      final res = await api.post(
        'patient/orders/${widget.orderId}/items/${item['id']}/claim/',
        {'message': message},
      );
      if (context.mounted) showMessage(context, res['detail'] as String);
      reload();
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }
}

/// Étapes d'une commande : Réservée → À la pharmacie (payée) → Récupérée.
class _Steps extends StatelessWidget {
  const _Steps({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final reached = switch (status) {
      'completed' => 3,
      'paid' => 2,
      _ => 1,
    };
    const labels = ['Réservée', 'Payée', 'Récupérée'];
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 3,
                margin: const EdgeInsets.only(bottom: 22),
                decoration: BoxDecoration(
                  color: i < reached ? AppColors.primary : AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < reached ? AppColors.primary : AppColors.surface,
                  border: Border.all(
                    color: i < reached ? AppColors.primary : AppColors.border,
                    width: 2,
                  ),
                ),
                child: Icon(
                  i < reached ? Icons.check_rounded : Icons.circle,
                  size: i < reached ? 17 : 7,
                  color: i < reached ? Colors.white : AppColors.border,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                labels[i],
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: i < reached
                      ? AppColors.textPrimary
                      : AppColors.textHint,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Résumé commun : statut, pharmacie, articles et total.
class OrderSummary extends StatelessWidget {
  const OrderSummary({super.key, required this.order});

  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final items = listOf(order['items']);
    final ph = order['pharmacy_info'] as Map<String, dynamic>;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatusDot(
          order['status_label'] as String,
          color: orderColor(order['status'] as String),
        ),
        const SizedBox(height: 6),
        Text(
          order['total_label'] as String,
          style: const TextStyle(
            fontFamily: AppTheme.titleFont,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          '${ph['name']} · ${order['date']}',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        if ((order['cancel_reason'] as String).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Motif : ${order['cancel_reason']}',
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
        const SectionTitle('Articles'),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, it) in items.indexed) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  title: Text(
                    '${it['quantity']} × ${it['name']}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          if (it['on_prescription'] == true)
                            'Sur ordonnance APHYA',
                          if (it['paper'] == true)
                            'Ordonnance papier à présenter',
                        ].join(' · '),
                      ),
                      LotInfo(
                        it['lot'] as Map<String, dynamic>?,
                        forPatient: false,
                      ),
                      for (final a in (it['alerts'] as List).cast<String>())
                        Text(
                          a,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  trailing: Text(
                    it['total'] as String,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Étapes d'une commande : réservée, payée, remise, annulée… avec la date et l'auteur.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline(this.steps, {super.key});

  final List<Map<String, dynamic>> steps;

  static Color _color(String action) => switch (action) {
    'paid' || 'completed' => AppColors.success,
    'bought' => AppColors.warning,
    'cancelled' => AppColors.danger,
    _ => AppColors.primary,
  };

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, e) in steps.indexed)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 22,
                child: Column(
                  children: [
                    const SizedBox(height: 3),
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _color('${e['action']}'),
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (i < steps.length - 1)
                      Expanded(
                        child: Container(width: 2, color: AppColors.border),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: i < steps.length - 1 ? 14 : 0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${e['label']}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        [
                          e['at'],
                          e['by'],
                        ].where((v) => '${v ?? ''}'.isNotEmpty).join(' · '),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      if ('${e['detail'] ?? ''}'.isNotEmpty)
                        Text(
                          '${e['detail']}',
                          style: const TextStyle(fontSize: 13, height: 1.35),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
