import 'package:flutter/material.dart';

import '../api/cart.dart';
import '../api/session.dart';
import '../components/app_nav.dart';
import '../components/page.dart';
import '../components/pro_shell.dart';
import 'bot/bot_view.dart';
import 'health/health_view.dart';
import 'home/home_view.dart';
import 'me/me_view.dart';
import 'orders/cart_view.dart';
import 'orders/orders_view.dart';
import 'pharma/pharma_view.dart';
import 'profile/notifications_view.dart';

/// Espace patient, comme le menu mobile du site :
/// Accueil, Chercher, Ma santé, Commandes, Moi (menus en bas) ;
/// en haut, le menu « ⋯ » et les actions (panier, notifications…), comme WhatsApp.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  static final _requested = ValueNotifier<int?>(null);

  /// Demande l'ouverture d'un onglet depuis un écran ouvert par-dessus.
  static void requestTab(int tab) => _requested.value = tab;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final _query = ValueNotifier<String>('');
  final _orders = GlobalKey<OrdersListState>();
  int _index = 0;

  static const List<NavItem> _tabs = [
    (icon: Icons.home_outlined, selected: Icons.home_rounded, label: 'Accueil'),
    (
      icon: Icons.search_rounded,
      selected: Icons.saved_search_rounded,
      label: 'Chercher',
    ),
    (
      icon: Icons.favorite_border_rounded,
      selected: Icons.favorite_rounded,
      label: 'Ma santé',
    ),
    (
      icon: Icons.shopping_bag_outlined,
      selected: Icons.shopping_bag_rounded,
      label: 'Commandes',
    ),
    (
      icon: Icons.person_outline_rounded,
      selected: Icons.person_rounded,
      label: 'Moi',
    ),
  ];

  @override
  void initState() {
    super.initState();
    SessionScope.read(context).api.record('app_open');
    MainShell._requested.addListener(_onRequest);
  }

  @override
  void dispose() {
    MainShell._requested.removeListener(_onRequest);
    _query.dispose();
    super.dispose();
  }

  void _onRequest() {
    final tab = MainShell._requested.value;
    if (tab == null) return;
    MainShell._requested.value = null;
    _select(tab);
  }

  void _select(int i) {
    setState(() => _index = i);
    if (i == 3) _orders.currentState?.reload();
  }

  void _open(int tab, {String? query}) {
    if (query != null) _query.value = query;
    _select(tab);
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.of(context);
    final user = SessionScope.of(context).user;
    final cartButton = TopIconButton(
      icon: Icons.shopping_cart_outlined,
      tooltip: 'Mon panier',
      badge: cart.count,
      onPressed: () => _push(const CartView()),
    );
    final unread = SessionScope.of(context).unread;
    final bell = ValueListenableBuilder<int>(
      valueListenable: unread,
      builder: (_, count, _) => TopIconButton(
        icon: Icons.notifications_none_rounded,
        tooltip: 'Notifications',
        badge: count,
        onPressed: () {
          // Ouvrir la liste les marque comme lues.
          unread.value = 0;
          _push(const NotificationsView());
        },
      ),
    );
    Widget tab(String title, Widget body, {List<Widget> actions = const []}) =>
        Column(
          children: [
            PageBody(child: TabHeader(title, actions: actions)),
            Expanded(child: body),
          ],
        );
    return PopScope(
      // Le bouton retour ramène d'abord à l'accueil.
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _index = 0);
      },
      child: AdaptiveShell(
        items: _tabs,
        index: _index,
        onChanged: (i) {
          SessionScope.read(context).api.record('tab', _tabs[i].label);
          _select(i);
        },
        floating: BotButton(onPressed: () => _push(const BotView())),
        badges: {3: cart.count},
        children: [
          tab(
            user?.managed == true
                ? 'Compte de ${user?.firstName ?? ''}'
                : 'Bonjour, ${user?.firstName ?? ''}',
            HomeView(onOpenTab: _open),
            actions: [cartButton, bell],
          ),
          tab('Chercher', PharmaView(query: _query), actions: [cartButton]),
          tab('Ma santé', const HealthView(), actions: [bell]),
          tab(
            'Commandes',
            OrdersList(key: _orders),
            actions: [
              cartButton,
              TopIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Réserver',
                onPressed: () => _select(1),
              ),
            ],
          ),
          tab('Moi', const MeView()),
        ],
      ),
    );
  }
}
