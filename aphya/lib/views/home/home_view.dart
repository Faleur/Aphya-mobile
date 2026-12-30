import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/pressable.dart';
import '../../components/sos_sheet.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../bot/bot_view.dart';
import '../core/dossier_view.dart';
import '../cycle/cycle_view.dart';
import '../accounts/account_banner.dart';
import '../find/find_view.dart';
import '../orders/orders_view.dart';
import '../prescriptions/prescriptions_view.dart';
import '../treatments/treatments_view.dart';

/// Accueil patient, comme le tableau de bord du site : recherche rapide, SOS,
/// prise à confirmer, raccourcis, « En cours » et Pass santé.
class HomeView extends StatelessWidget {
  const HomeView({super.key, required this.onOpenTab});

  /// Ouvre un onglet : 1 Chercher (avec une recherche), 2 Ma santé, 3 Commandes.
  final void Function(int tab, {String? query}) onOpenTab;

  static void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiLoader(
      load: () async {
        final data = await session.api.get('patient/home/');
        session.unread.value = (data['unread'] as int?) ?? 0;
        return data;
      },
      builder: (context, data, reload) {
        final due = listOf(data['due']);
        final prescriptions = listOf(data['prescriptions']);
        final orders = listOf(data['orders']);
        final dossier = data['dossier'] as Map<String, dynamic>;
        final female = session.user?.canTrackCycle ?? false;
        final shortcuts = <(IconData, String, VoidCallback)>[
          (
            Icons.description_rounded,
            'Ordonnances',
            () => _push(context, const PrescriptionsView()),
          ),
          (
            Icons.alarm_rounded,
            'Traitements',
            () => _push(context, const TreatmentsView()),
          ),
          if (female)
            (
              Icons.calendar_month_rounded,
              'Mon cycle',
              () => _push(context, const CycleView()),
            ),
        ];
        final modules = <_Module>[
          _Module(
            Icons.folder_shared_rounded,
            'Core',
            const [Color(0xFF2563EB), Color(0xFF1E3A8A)],
            () => _push(
              context,
              const RecordOpen('dossier', child: DossierView(standalone: true)),
            ),
          ),
          _Module(Icons.medication_rounded, 'Pharma', const [
            Color(0xFF0EA5E9),
            Color(0xFF2563EB),
          ], () => onOpenTab(1)),
          _Module(
            Icons.near_me_rounded,
            'Find',
            const [Color(0xFF38BDF8), Color(0xFF1D4ED8)],
            () => _push(
              context,
              const RecordOpen('find', child: FindView(standalone: true)),
            ),
          ),
          _Module(Icons.smart_toy_rounded, 'Bot', const [
            Color(0xFF6366F1),
            Color(0xFF1E3A8A),
          ], () => _push(context, const BotView())),
        ];
        return PageList(
          top: 0,
          bottom: 96,
          children: [
            const AccountBanner(),
            _Modules(modules: modules),
            const SizedBox(height: 16),
            _QuickSearch(onSearch: (q) => onOpenTab(1, query: q)),
            const SizedBox(height: 14),
            const _SosCard(),
            if (due.isNotEmpty) ...[
              const SizedBox(height: 12),
              _DueCard(intake: due.first, more: due.length - 1, onDone: reload),
            ],
            const SizedBox(height: 18),
            _Shortcuts(items: shortcuts),
            if (orders.isNotEmpty || prescriptions.isNotEmpty) ...[
              const SectionTitle('En cours'),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, o) in orders.indexed) ...[
                      if (i > 0) const Divider(height: 1, indent: 66),
                      _Row(
                        icon: Icons.shopping_bag_rounded,
                        title: 'Commande #${o['id']}',
                        subtitle:
                            '${o['pharmacy']} · ${formatF(o['total'] as num)}',
                        tag: orderStatusShort(
                          o['status'] as String,
                          o['status_label'] as String,
                        ),
                        color: orderStatusColor(o['status'] as String),
                        onTap: () => _push(
                          context,
                          OrderDetailView(orderId: o['id'] as int),
                        ),
                      ),
                    ],
                    for (final (i, rx) in prescriptions.indexed) ...[
                      if (i > 0 || orders.isNotEmpty)
                        const Divider(height: 1, indent: 66),
                      _Row(
                        icon: Icons.description_rounded,
                        title: rx['doctor'] as String,
                        subtitle: (listOf(
                          rx['items'],
                        )).map((it) => it['name']).join(', '),
                        tag: 'À servir',
                        color: AppColors.primary,
                        onTap: () => _push(context, const PrescriptionsView()),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            _PassCard(
              dossier: dossier,
              onOpen: () => _push(
                context,
                const RecordOpen(
                  'dossier',
                  child: DossierView(standalone: true),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _QuickSearch extends StatefulWidget {
  const _QuickSearch({required this.onSearch});

  final ValueChanged<String> onSearch;

  @override
  State<_QuickSearch> createState() => _QuickSearchState();
}

class _QuickSearchState extends State<_QuickSearch> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _go(String q) {
    FocusScope.of(context).unfocus();
    widget.onSearch(q.trim());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _c,
        textInputAction: TextInputAction.search,
        onSubmitted: _go,
        decoration: InputDecoration(
          hintText: 'Rechercher un médicament',
          fillColor: AppColors.surfaceMuted,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.textHint,
          ),
        ),
      ),
      const SizedBox(height: 10),
      FilterPills<String>(
        options: const [
          ('Paracétamol', 'Paracétamol'),
          ('Amoxicilline', 'Amoxicilline'),
          ('Ibuprofène', 'Ibuprofène'),
          ('Artéméther', 'Antipaludéen'),
        ],
        value: '',
        onChanged: _go,
      ),
    ],
  );
}

/// Un module APHYA : icône sur dégradé, « Aphya » + nom.
class _Module {
  const _Module(this.icon, this.name, this.colors, this.onTap);

  final IconData icon;
  final String name;
  final List<Color> colors;
  final VoidCallback onTap;
}

/// Les 4 modules APHYA, juste sous le nom : Core, Pharma, Find, Bot.
class _Modules extends StatelessWidget {
  const _Modules({required this.modules});

  final List<_Module> modules;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, m) in modules.indexed) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            button: true,
            label: 'Aphya ${m.name}',
            child: Pressable(
              onTap: m.onTap,
              scale: 0.92,
              child: Column(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 84),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: m.colors,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: m.colors.first.withValues(alpha: 0.30),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Icon(m.icon, color: Colors.white, size: 30),
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'APHYA',
                    style: TextStyle(
                      fontSize: 9.5,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textHint,
                    ),
                  ),
                  Text(
                    m.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.items});

  final List<(IconData, String, VoidCallback)> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = items.length.clamp(1, c.maxWidth >= 560 ? 6 : 3);
      final w = (c.maxWidth - 10 * (cols - 1)) / cols;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (icon, label, onTap) in items)
            SizedBox(
              width: w,
              child: AppCard(
                onTap: onTap,
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 6,
                ),
                child: Column(
                  children: [
                    IconTile(icon, size: 42),
                    const SizedBox(height: 8),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tag,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String tag;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          IconTile(icon, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  subtitle,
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
          const SizedBox(width: 8),
          Tag(tag, color: color),
        ],
      ),
    ),
  );
}

/// Pass santé (fond bleu nuit) : progression du dossier Aphya Core.
class _PassCard extends StatelessWidget {
  const _PassCard({required this.dossier, required this.onOpen});

  final Map<String, dynamic> dossier;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final percent = dossier['percent'] as int;
    return GestureDetector(
      onTap: onOpen,
      child: HeroCard(
        dark: true,
        child: Row(
          children: [
            SizedBox(
              width: 62,
              height: 62,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: percent / 100,
                    strokeWidth: 6,
                    strokeCap: StrokeCap.round,
                    backgroundColor: Colors.white24,
                    color: const Color(0xFF60A5FA),
                  ),
                  Center(
                    child: Text(
                      '$percent%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pass santé APHYA',
                    style: TextStyle(
                      fontFamily: AppTheme.titleFont,
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    percent >= 100 ? 'Complet' : 'Compléter en 1 minute',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white70),
          ],
        ),
      ),
    );
  }
}

class _SosCard extends StatelessWidget {
  const _SosCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: AppColors.dangerSoft,
      borderColor: const Color(0xFFFECACA),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          const IconTile(
            Icons.emergency_outlined,
            color: AppColors.danger,
            background: Colors.white,
            size: 42,
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Une urgence ?',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.dangerText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: () => showSosSheet(context),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              minimumSize: const Size(68, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            child: const Text(
              'SOS',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _DueCard extends StatefulWidget {
  const _DueCard({
    required this.intake,
    required this.more,
    required this.onDone,
  });

  final Map<String, dynamic> intake;
  final int more;
  final Future<void> Function() onDone;

  @override
  State<_DueCard> createState() => _DueCardState();
}

class _DueCardState extends State<_DueCard> {
  bool _busy = false;

  Future<void> _record(String action) async {
    setState(() => _busy = true);
    final session = SessionScope.read(context);
    try {
      final res = await session.api.post(
        'patient/treatments/${widget.intake['id']}/',
        {'action': action},
      );
      if (mounted) showMessage(context, res['message'] as String);
      await widget.onDone();
    } catch (e) {
      if (mounted) showMessage(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.intake;
    return AppCard(
      borderColor: AppColors.primaryLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.notifications_active_outlined,
                size: 18,
                color: AppColors.primary,
              ),
              SizedBox(width: 6),
              Text(
                'À prendre maintenant',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  i['time'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i['medication'] as String,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      i['dosage'] as String,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    if (widget.more > 0)
                      Text(
                        'Et ${widget.more} autre${widget.more > 1 ? 's' : ''} prise${widget.more > 1 ? 's' : ''}',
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
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _record('taken'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text("J'ai pris"),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _record('skipped'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Pas prise'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
