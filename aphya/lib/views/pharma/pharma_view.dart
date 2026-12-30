import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/aphya_logo.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../orders/offers_view.dart';
import 'catalog_widgets.dart';
import 'pharmacy_shop_view.dart';

/// AphyaPharma, la place de marché du site : recherche, catégories, filtres,
/// tri, grille de produits avec « Réserver » et pharmacies partenaires.
class PharmaView extends StatefulWidget {
  const PharmaView({super.key, required this.query});

  /// Recherche envoyée depuis l'accueil.
  final ValueNotifier<String> query;

  @override
  State<PharmaView> createState() => _PharmaViewState();
}

class _PharmaViewState extends State<PharmaView> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  String _cat = '';
  String _rx = '';
  String _sort = 'price';
  Map<String, dynamic>? _data;
  List<Map<String, dynamic>> _pharmacies = const [];
  List<Map<String, dynamic>> _categories = const [];
  String? _error;
  bool _loading = false;
  int _request = 0;

  bool get _browsing =>
      _search.text.trim().isEmpty && _cat.isEmpty && _rx.isEmpty;

  @override
  void initState() {
    super.initState();
    _search.text = widget.query.value;
    widget.query.addListener(_fromHome);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(first: true));
  }

  @override
  void dispose() {
    widget.query.removeListener(_fromHome);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _fromHome() {
    _search.text = widget.query.value;
    _cat = '';
    _rx = '';
    _load();
  }

  Future<void> _load({bool first = false}) async {
    final api = SessionScope.read(context).api;
    final id = ++_request;
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        api.get(
          'pharma/',
          query: {
            'q': _search.text.trim(),
            'cat': _cat,
            'rx': _rx,
            'sort': _sort,
          },
        ),
        if (first || _pharmacies.isEmpty) api.get('pharmacies/'),
      ]);
      if (!mounted || id != _request) return;
      setState(() {
        _data = results[0];
        if (_categories.isEmpty || _cat.isEmpty) {
          _categories = listOf(results[0]['categories']);
        }
        if (results.length > 1) _pharmacies = listOf(results[1]['items']);
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted && id == _request) setState(() => _error = e.message);
    } finally {
      if (mounted && id == _request) setState(() => _loading = false);
    }
  }

  void _setCat(String cat) {
    setState(() => _cat = cat);
    _load();
  }

  void _typed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  /// Nombre de filtres actifs en plus de la catégorie (badge du bouton).
  int get _activeFilters => (_rx.isEmpty ? 0 : 1) + (_sort == 'price' ? 0 : 1);

  Future<void> _openFilters() async {
    final res = await showModalBottomSheet<(String, String)>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _FilterSheet(rx: _rx, sort: _sort),
    );
    if (res == null || (res.$1 == _rx && res.$2 == _sort)) return;
    setState(() {
      _rx = res.$1;
      _sort = res.$2;
    });
    _load();
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      return Center(
        child: _error == null
            ? const AphyaLoader()
            : _Retry(message: _error!, onRetry: () => _load(first: true)),
      );
    }
    final items = listOf(_data!['items']);
    final total = _data!['total'] as int? ?? items.length;
    return RefreshIndicator(
      onRefresh: () => _load(first: true),
      child: PageList(
        controller: _scroll,
        top: 6,
        bottom: 96,
        children: [
          _SearchBar(
            controller: _search,
            onSearch: _load,
            onChanged: _typed,
            filters: _activeFilters,
            onFilters: _openFilters,
          ),
          const SizedBox(height: 14),
          if (_categories.isNotEmpty)
            FilterPills<String>(
              options: [
                ('', 'Tout'),
                for (final c in _categories)
                  (c['key'] as String, c['label'] as String),
              ],
              icons: {
                '': Icons.apps_rounded,
                for (final c in _categories)
                  c['key'] as String: categoryIcon(c['key'] as String),
              },
              value: _cat,
              onChanged: _setCat,
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  _browsing ? 'Tous les produits' : 'Résultats',
                  style: const TextStyle(
                    fontFamily: AppTheme.titleFont,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${items.length} produit${items.length > 1 ? 's' : ''}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          if (_activeFilters > 0) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_rx.isNotEmpty)
                  _ActiveFilter(
                    label: _rx == '1' ? 'Sur ordonnance' : 'Sans ordonnance',
                    onClear: () {
                      setState(() => _rx = '');
                      _load();
                    },
                  ),
                if (_sort != 'price')
                  _ActiveFilter(
                    label: _sortLabels[_sort] ?? '',
                    onClear: () {
                      setState(() => _sort = 'price');
                      _load();
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          AnimatedOpacity(
            opacity: _loading ? 0.45 : 1,
            duration: const Duration(milliseconds: 200),
            child: items.isEmpty
                ? EmptyState(
                    icon: Icons.search_off_rounded,
                    title: total == 0
                        ? 'Aucun produit en vente'
                        : 'Aucun produit trouvé',
                    message: 'Essayez un autre nom ou une autre catégorie.',
                  )
                : ProductGrid(
                    items: items,
                    onOpen: (p) => _push(
                      OffersView(
                        medicationId: p['id'] as int,
                        name: p['name'] as String,
                      ),
                    ),
                  ),
          ),
          if (_pharmacies.isNotEmpty && _browsing) ...[
            const SectionTitle('Pharmacies'),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, ph) in _pharmacies.take(8).indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 68),
                    PharmacyTile(
                      pharmacy: ph,
                      onTap: () => _push(
                        PharmacyShopView(
                          pharmacyId: ph['id'] as int,
                          name: ph['name'] as String,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

const _sortLabels = {
  'price': 'Prix croissant',
  'price_desc': 'Prix décroissant',
  'name': 'Nom (A-Z)',
  'offers': 'Plus de pharmacies',
};

class _Retry extends StatelessWidget {
  const _Retry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.wifi_off_rounded, size: 40, color: AppColors.textHint),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 14),
        FilledButton(onPressed: onRetry, child: const Text('Réessayer')),
      ],
    ),
  );
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.onSearch,
    required this.onChanged,
    required this.filters,
    required this.onFilters,
  });

  final TextEditingController controller;
  final VoidCallback onSearch;
  final ValueChanged<String> onChanged;
  final int filters;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              const SizedBox(width: 14),
              const Icon(Icons.search_rounded, color: AppColors.primary),
              Expanded(
                child: TextField(
                  controller: controller,
                  textInputAction: TextInputAction.search,
                  onChanged: onChanged,
                  onSubmitted: (_) => onSearch(),
                  decoration: const InputDecoration(
                    hintText: 'Médicament, molécule…',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox(width: 8)
                    : IconButton(
                        tooltip: 'Effacer',
                        icon: const Icon(
                          Icons.cancel_rounded,
                          size: 20,
                          color: AppColors.textHint,
                        ),
                        onPressed: () {
                          controller.clear();
                          onSearch();
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 10),
      Tooltip(
        message: 'Filtrer et trier',
        child: Material(
          color: filters > 0 ? AppColors.primary : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: filters > 0 ? AppColors.primary : AppColors.border,
            ),
          ),
          child: InkWell(
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            onTap: onFilters,
            child: SizedBox(
              width: 52,
              height: 52,
              child: Badge(
                isLabelVisible: filters > 0,
                label: Text('$filters'),
                backgroundColor: AppColors.navy,
                offset: const Offset(6, -6),
                child: Icon(
                  Icons.tune_rounded,
                  color: filters > 0 ? Colors.white : AppColors.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// Filtre actif, effaçable d'un toucher.
class _ActiveFilter extends StatelessWidget {
  const _ActiveFilter({required this.label, required this.onClear});

  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.primarySoft,
    shape: const StadiumBorder(side: BorderSide(color: AppColors.primaryLine)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onClear,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.close_rounded,
              size: 16,
              color: AppColors.primaryDark,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Panneau « Filtrer » : délivrance et tri, comme le site.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.rx, required this.sort});

  final String rx;
  final String sort;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String _rx = widget.rx;
  late String _sort = widget.sort;

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 10, top: 6),
    child: Text(
      t,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
    ),
  );

  Widget _options(
    List<(String, String, IconData)> opts,
    String value,
    ValueChanged<String> set,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (v, label, icon) in opts)
        FilterPills<String>(
          options: [(v, label)],
          icons: {v: icon},
          value: value,
          onChanged: set,
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Filtrer',
            style: TextStyle(
              fontFamily: AppTheme.titleFont,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          _title('Délivrance'),
          _options(
            const [
              ('', 'Tout', Icons.all_inclusive_rounded),
              ('0', 'Sans ordonnance', Icons.check_circle_outline_rounded),
              ('1', 'Sur ordonnance', Icons.description_outlined),
            ],
            _rx,
            (v) => setState(() => _rx = v),
          ),
          const SizedBox(height: 18),
          _title('Trier par'),
          _options(
            const [
              ('price', 'Prix croissant', Icons.trending_up_rounded),
              ('price_desc', 'Prix décroissant', Icons.trending_down_rounded),
              ('name', 'Nom (A-Z)', Icons.sort_by_alpha_rounded),
              (
                'offers',
                'Plus de pharmacies',
                Icons.store_mall_directory_outlined,
              ),
            ],
            _sort,
            (v) => setState(() => _sort = v),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _rx = '';
                    _sort = 'price';
                  }),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: const Text('Effacer'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop((_rx, _sort)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: const Text('Voir'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Pharmacie d'une liste : statut d'ouverture, adresse, nombre de produits.
class PharmacyTile extends StatelessWidget {
  const PharmacyTile({super.key, required this.pharmacy, this.onTap});

  final Map<String, dynamic> pharmacy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ph = pharmacy;
    final open = ph['is_open'] == true;
    final products = ph['products'];
    final address = [
      ph['commune'],
      ph['address'],
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            const IconTile(Icons.local_pharmacy_rounded, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          ph['name'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (ph['is_premium'] == true) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  StatusDot(
                    (ph['status'] ?? '') as String,
                    color: open ? AppColors.success : AppColors.textSecondary,
                  ),
                  if (address.isNotEmpty || products is int)
                    Text(
                      [
                        if (address.isNotEmpty) address,
                        if (products is int)
                          '$products produit${products > 1 ? 's' : ''}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
          ],
        ),
      ),
    );
  }
}
