import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../components/illustration.dart';
import '../../components/period_calendar.dart';
import '../../components/pressable.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import 'slide_kit.dart';

/// Questionnaire de l'inscription, décrit par le serveur
/// (GET /api/mobile/register/survey/?role=…, voir users/signup_survey.py).
///
/// Une slide = une question. Types : info, warning, single, multi, grid,
/// number, date, days, loading. `when` : la slide n'apparaît que si chaque
/// condition est vraie (clé `gender` = sexe choisi, sinon réponse précédente ;
/// '*' = la question a une réponse).
class SurveySlide {
  SurveySlide(this.raw);

  final Map<String, dynamic> raw;

  static List<SurveySlide> parse(Object? data) => [
    for (final s in (data is List ? data : const []))
      if (s is Map && s['id'] is String && s['type'] is String)
        SurveySlide(s.cast<String, dynamic>()),
  ];

  String get id => raw['id'] as String;
  String get type => raw['type'] as String;
  String get title => _s('title');
  String get subtitle => _s('subtitle');
  String get text => _s('text');
  String get button => _s('button');
  String get art => _s('art');
  String get skip => _s('skip');
  String get skipLabel => _s('skip_label');
  String get unit => _s('unit');
  num get min => (raw['min'] as num?) ?? 0;
  num get max => (raw['max'] as num?) ?? 100;
  num get step => (raw['step'] as num?) ?? 1;
  num get defaultValue => (raw['default'] as num?) ?? min;

  List<Map<String, dynamic>> get options => [
    for (final o in (raw['options'] as List? ?? const []))
      if (o is Map) o.cast<String, dynamic>(),
  ];

  List<String> get exclusive => [
    for (final v in (raw['exclusive'] as List? ?? const [])) '$v',
  ];

  Map<String, List<String>> get when => _conditions('when');

  /// Masquée si toutes ces conditions sont vraies.
  Map<String, List<String>> get unless => _conditions('unless');

  Map<String, List<String>> _conditions(String key) {
    final w = raw[key];
    if (w is! Map) return const {};
    return {
      for (final e in w.entries)
        '${e.key}': [
          for (final v in (e.value is List ? e.value as List : [e.value])) '$v',
        ],
    };
  }

  /// Vraie question (avec une réponse possible, donc « Ignorer »).
  bool get isQuestion => const {
    'single',
    'multi',
    'grid',
    'number',
    'date',
    'days',
  }.contains(type);

  String _s(String key) => '${raw[key] ?? ''}';
}

/// Même règle que `_visible` côté serveur (`when`, puis `unless`).
bool surveyVisible(
  SurveySlide slide,
  Map<String, dynamic> answers,
  String? gender,
) {
  if (!_matches(slide.when, answers, gender)) return false;
  final unless = slide.unless;
  return unless.isEmpty || !_matches(unless, answers, gender);
}

bool _matches(
  Map<String, List<String>> conditions,
  Map<String, dynamic> answers,
  String? gender,
) {
  for (final e in conditions.entries) {
    final value = e.key == 'gender' ? gender : answers[e.key];
    final values = value is List ? value : [value];
    if (e.value.contains('*')) {
      if (!values.any((v) => v != null && v != '' && v is! List)) return false;
    } else if (!values.any((v) => e.value.contains('$v'))) {
      return false;
    }
  }
  return true;
}

/// Remplace « {name} » par le prénom (et retire proprement la virgule s'il manque).
String withName(String text, String name) {
  if (name.trim().isNotEmpty) return text.replaceAll('{name}', name.trim());
  final out = text
      .replaceAll(', {name}', '')
      .replaceAll('{name}, ', '')
      .replaceAll('{name}', '')
      .trim();
  return capitalize(out);
}

/// Affiche une slide du questionnaire.
///
/// [onAnswer] enregistre la réponse (null : aucune) puis passe à la suite ;
/// [onNext] passe à la suite sans rien changer ; [onSkipTo] (avertissement)
/// saute la question nommée.
class SurveySlideView extends StatelessWidget {
  const SurveySlideView({
    super.key,
    required this.slide,
    required this.name,
    required this.answers,
    required this.onAnswer,
    required this.onNext,
    required this.onSkipTo,
    this.today,
  });

  final SurveySlide slide;
  final String name;
  final Map<String, dynamic> answers;
  final ValueChanged<Object?> onAnswer;
  final VoidCallback onNext;
  final ValueChanged<String> onSkipTo;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final value = answers[slide.id];
    final day = DateUtils.dateOnly(today ?? DateTime.now());
    return switch (slide.type) {
      'info' => _InfoSlide(slide: slide, name: name, onNext: onNext),
      'warning' => _WarningSlide(
        slide: slide,
        name: name,
        onNext: onNext,
        onSkip: () => onSkipTo(slide.skip),
      ),
      'single' => _SingleSlide(
        slide: slide,
        name: name,
        value: value,
        onAnswer: onAnswer,
      ),
      'multi' || 'grid' => _MultiSlide(
        slide: slide,
        name: name,
        value: value,
        onAnswer: onAnswer,
      ),
      'number' => _NumberSlide(
        slide: slide,
        name: name,
        value: value,
        onAnswer: onAnswer,
      ),
      'date' || 'days' => _CalendarSlide(
        slide: slide,
        name: name,
        value: value,
        answers: answers,
        today: day,
        onAnswer: onAnswer,
      ),
      'loading' => _LoadingSlide(slide: slide, name: name, onDone: onNext),
      _ => _InfoSlide(slide: slide, name: name, onNext: onNext),
    };
  }
}

/// En-tête d'une question : sous-titre éventuel au-dessus ou en dessous du titre.
class _Question extends StatelessWidget {
  const _Question(this.slide, this.name);

  final SurveySlide slide;
  final String name;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 8),
      Reveal(child: SlideTitle(withName(slide.title, name))),
      if (slide.subtitle.isNotEmpty) ...[
        const SizedBox(height: 12),
        Reveal(delay: 80, child: SlideText(withName(slide.subtitle, name))),
      ],
      const SizedBox(height: 26),
    ],
  );
}

class _InfoSlide extends StatelessWidget {
  const _InfoSlide({
    required this.slide,
    required this.name,
    required this.onNext,
  });

  final SurveySlide slide;
  final String name;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => SlideLayout(
    center: true,
    bottom: [
      SlideButton(
        label: slide.button.isEmpty ? 'Continuer' : slide.button,
        onPressed: onNext,
      ),
    ],
    children: [
      if (slide.art.isNotEmpty)
        Reveal(
          dy: 30,
          child: Center(
            child: Floating(child: Illustration(slide.art, size: 230)),
          ),
        ),
      const SizedBox(height: 28),
      Reveal(delay: 120, child: SlideTitle(withName(slide.title, name))),
      if (slide.text.isNotEmpty) ...[
        const SizedBox(height: 14),
        Reveal(delay: 220, child: SlideText(withName(slide.text, name))),
      ],
    ],
  );
}

class _WarningSlide extends StatelessWidget {
  const _WarningSlide({
    required this.slide,
    required this.name,
    required this.onNext,
    required this.onSkip,
  });

  final SurveySlide slide;
  final String name;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => SlideLayout(
    center: true,
    bottom: [
      SlideButton(label: 'Continuer', onPressed: onNext),
      const SizedBox(height: 4),
      SlideLink('Passer', onTap: onSkip),
    ],
    children: [
      const Reveal(
        child: Center(
          child: BounceIn(
            child: Illustration(
              'warning',
              size: 120,
              color: AppColors.warning,
              fallback: Icons.info_outline_rounded,
            ),
          ),
        ),
      ),
      const SizedBox(height: 26),
      Reveal(
        delay: 100,
        child: SlideTitle(
          slide.title.isEmpty ? 'Avertissement' : withName(slide.title, name),
        ),
      ),
      const SizedBox(height: 14),
      Reveal(delay: 200, child: SlideText(withName(slide.text, name))),
    ],
  );
}

class _SingleSlide extends StatefulWidget {
  const _SingleSlide({
    required this.slide,
    required this.name,
    required this.value,
    required this.onAnswer,
  });

  final SurveySlide slide;
  final String name;
  final Object? value;
  final ValueChanged<Object?> onAnswer;

  @override
  State<_SingleSlide> createState() => _SingleSlideState();
}

class _SingleSlideState extends State<_SingleSlide> {
  late String? _chosen = widget.value as String?;
  bool _leaving = false;

  void _pick(String value) {
    if (_leaving) return;
    setState(() {
      _chosen = value;
      _leaving = true;
    });
    // Le choix s'affiche un instant, puis la question suivante arrive.
    Timer(Duration(milliseconds: reduceMotion(context) ? 60 : 260), () {
      if (mounted) widget.onAnswer(value);
    });
  }

  @override
  Widget build(BuildContext context) => SlideLayout(
    children: [
      _Question(widget.slide, widget.name),
      for (final (i, o) in widget.slide.options.indexed)
        FadeInItem(
          index: i,
          child: ChoiceCard(
            label: '${o['label']}',
            emoji: o['emoji'] as String?,
            selected: _chosen == o['value'],
            onTap: () => _pick('${o['value']}'),
          ),
        ),
    ],
  );
}

class _MultiSlide extends StatefulWidget {
  const _MultiSlide({
    required this.slide,
    required this.name,
    required this.value,
    required this.onAnswer,
  });

  final SurveySlide slide;
  final String name;
  final Object? value;
  final ValueChanged<Object?> onAnswer;

  @override
  State<_MultiSlide> createState() => _MultiSlideState();
}

class _MultiSlideState extends State<_MultiSlide> {
  late final List<String> _chosen = [
    for (final v in (widget.value is List ? widget.value as List : const []))
      '$v',
  ];

  void _toggle(String value) => setState(() {
    final exclusive = widget.slide.exclusive;
    if (_chosen.contains(value)) {
      _chosen.remove(value);
    } else if (exclusive.contains(value)) {
      _chosen
        ..clear()
        ..add(value);
    } else {
      _chosen
        ..removeWhere(exclusive.contains)
        ..add(value);
    }
  });

  @override
  Widget build(BuildContext context) {
    final grid = widget.slide.type == 'grid';
    final options = widget.slide.options;
    return SlideLayout(
      bottom: [
        SlideButton(
          label: 'Suivant',
          onPressed: _chosen.isEmpty
              ? null
              : () => widget.onAnswer(List<String>.of(_chosen)),
        ),
      ],
      children: [
        _Question(widget.slide, widget.name),
        if (grid)
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.98,
            children: [
              for (final (i, o) in options.indexed)
                FadeInItem(
                  index: i,
                  child: _GridTile(
                    option: o,
                    selected: _chosen.contains(o['value']),
                    onTap: () => _toggle('${o['value']}'),
                  ),
                ),
            ],
          )
        else
          for (final (i, o) in options.indexed)
            FadeInItem(
              index: i,
              child: ChoiceCard(
                label: '${o['label']}',
                emoji: o['emoji'] as String?,
                selected: _chosen.contains(o['value']),
                leading: CheckCircle(checked: _chosen.contains(o['value'])),
                onTap: () => _toggle('${o['value']}'),
              ),
            ),
      ],
    );
  }
}

class _GridTile extends StatelessWidget {
  const _GridTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final Map<String, dynamic> option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    final icon = '${option['icon'] ?? option['value']}';
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        scale: 0.96,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: selected ? AppColors.primarySoft : Colors.white,
            borderRadius: radius,
            border: Border.all(
              color: selected ? AppColors.primary : Colors.transparent,
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.navy.withValues(alpha: 0.08),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
          child: Stack(
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: selected ? 1.08 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: Illustration(icon, folder: 'icons', size: 72),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${option['label']}',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.3,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? AppColors.navy : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              Positioned(
                top: 0,
                right: 0,
                child: AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: const CheckCircle(checked: true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Roulette (entier + décimale si le pas est 0,5 par ex.), valeur en grand.
class _NumberSlide extends StatefulWidget {
  const _NumberSlide({
    required this.slide,
    required this.name,
    required this.value,
    required this.onAnswer,
  });

  final SurveySlide slide;
  final String name;
  final Object? value;
  final ValueChanged<Object?> onAnswer;

  @override
  State<_NumberSlide> createState() => _NumberSlideState();
}

class _NumberSlideState extends State<_NumberSlide> {
  late final SurveySlide s = widget.slide;
  late final int _min = s.min.floor();
  late final int _max = s.max.floor();

  /// Décimales possibles (en dixièmes) : [0] pour un pas entier, [0, 5] pour 0,5.
  late final List<int> _decimals = s.step >= 1
      ? const [0]
      : [
          for (var i = 0; i < (1 / s.step).round(); i++)
            (i * s.step * 10).round(),
        ];

  late int _whole;
  late int _tenth;
  late final FixedExtentScrollController _wholeC;
  late final FixedExtentScrollController _tenthC;

  @override
  void initState() {
    super.initState();
    final start = (widget.value is num ? widget.value as num : s.defaultValue)
        .clamp(s.min, s.max);
    _whole = start.floor();
    final tenth = ((start - _whole) * 10).round();
    _tenth = _decimals.contains(tenth) ? tenth : 0;
    _wholeC = FixedExtentScrollController(initialItem: _whole - _min);
    _tenthC = FixedExtentScrollController(
      initialItem: _decimals.indexOf(_tenth),
    );
  }

  @override
  void dispose() {
    _wholeC.dispose();
    _tenthC.dispose();
    super.dispose();
  }

  num get _value {
    final v = _whole + _tenth / 10;
    final clamped = v > s.max ? s.max : v;
    return _decimals.length == 1 ? clamped.round() : clamped;
  }

  bool get _hasDecimals => _decimals.length > 1;

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required String Function(int) label,
    required ValueChanged<int> onChanged,
  }) => CupertinoPicker(
    scrollController: controller,
    itemExtent: 44,
    diameterRatio: 1.3,
    squeeze: 1.05,
    selectionOverlay: const SizedBox.shrink(),
    onSelectedItemChanged: onChanged,
    children: [
      for (var i = 0; i < count; i++)
        Center(
          child: Text(
            label(i),
            style: const TextStyle(
              fontSize: 24,
              color: AppColors.textPrimary,
              fontFamily: AppTheme.bodyFont,
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final big = TextStyle(
      fontFamily: AppTheme.titleFont,
      fontSize: 44,
      fontWeight: FontWeight.w800,
      color: AppColors.textPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      children: [
        Expanded(
          child: SlideLayout(
            children: [
              _Question(widget.slide, widget.name),
              Reveal(
                delay: 120,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F3F5),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 140),
                        transitionBuilder: (c, a) => FadeTransition(
                          opacity: a,
                          child: ScaleTransition(
                            scale: Tween(begin: 0.85, end: 1.0).animate(a),
                            child: c,
                          ),
                        ),
                        child: Text(
                          '$_whole',
                          key: ValueKey(_whole),
                          style: big,
                        ),
                      ),
                      if (_hasDecimals)
                        Text('.$_tenth', style: big.copyWith(fontSize: 34)),
                      const SizedBox(width: 8),
                      Text(
                        s.unit,
                        style: const TextStyle(
                          fontSize: 17,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          height: 200,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F3F5),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: _wheel(
                      controller: _wholeC,
                      count: _max - _min + 1,
                      label: (i) => '${_min + i}',
                      onChanged: (i) => setState(() => _whole = _min + i),
                    ),
                  ),
                  if (_hasDecimals) ...[
                    const Text('.', style: TextStyle(fontSize: 24)),
                    Expanded(
                      flex: 2,
                      child: _wheel(
                        controller: _tenthC,
                        count: _decimals.length,
                        label: (i) => '${_decimals[i]}',
                        onChanged: (i) => setState(() => _tenth = _decimals[i]),
                      ),
                    ),
                  ],
                  Expanded(
                    flex: 2,
                    child: Text(
                      s.unit,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SlideButton(
                label: 'Continuer',
                onPressed: () => widget.onAnswer(_value),
              ),
              if (s.skipLabel.isNotEmpty)
                SlideLink(s.skipLabel, onTap: () => widget.onAnswer(null)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Calendrier des règles : un jour (`date`) ou plusieurs (`days`).
class _CalendarSlide extends StatefulWidget {
  const _CalendarSlide({
    required this.slide,
    required this.name,
    required this.value,
    required this.answers,
    required this.today,
    required this.onAnswer,
  });

  final SurveySlide slide;
  final String name;
  final Object? value;
  final Map<String, dynamic> answers;
  final DateTime today;
  final ValueChanged<Object?> onAnswer;

  @override
  State<_CalendarSlide> createState() => _CalendarSlideState();
}

class _CalendarSlideState extends State<_CalendarSlide> {
  late final bool _multi = widget.slide.type == 'days';
  final Set<DateTime> _days = {};

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    if (v is List) {
      _days.addAll(v.map(parseIsoDay).whereType<DateTime>());
    } else if (v != null) {
      final d = parseIsoDay(v);
      if (d != null) _days.add(d);
    }
    if (_multi && v == null) {
      // Pré-coché : les dernières règles, sur leur durée habituelle.
      final start = parseIsoDay(widget.answers['last_period']);
      final length = (widget.answers['period_length'] as num?)?.toInt() ?? 5;
      if (start != null) {
        for (var i = 0; i < length; i++) {
          final d = DateTime(start.year, start.month, start.day + i);
          if (!d.isAfter(widget.today)) _days.add(d);
        }
      }
    }
  }

  void _tap(DateTime day) => setState(() {
    if (_multi) {
      _days.contains(day) ? _days.remove(day) : _days.add(day);
    } else {
      final was = _days.contains(day);
      _days.clear();
      if (!was) _days.add(day);
    }
  });

  @override
  Widget build(BuildContext context) {
    final t = widget.today;
    final sorted = _days.toList()..sort();
    final skip = widget.slide.skipLabel;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
          child: Reveal(
            child: SlideTitle(
              withName(widget.slide.title, widget.name),
              size: 24,
            ),
          ),
        ),
        Expanded(
          child: PeriodCalendar(
            // Le serveur accepte les 400 derniers jours.
            firstMonth: DateTime(t.year, t.month - 13),
            lastMonth: DateTime(t.year, t.month + 1),
            today: t,
            selected: _days,
            onTap: _tap,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _days.isEmpty && skip.isNotEmpty
                ? SizedBox(
                    key: const ValueKey('skip'),
                    width: double.infinity,
                    height: 56,
                    child: SlideLink(
                      skip,
                      color: AppColors.coral,
                      onTap: () => widget.onAnswer(null),
                    ),
                  )
                : SlideButton(
                    key: const ValueKey('go'),
                    label: widget.slide.button.isNotEmpty
                        ? widget.slide.button
                        : 'Suivant',
                    onPressed: _days.isEmpty && !_multi
                        ? null
                        : () => widget.onAnswer(
                            _multi
                                ? [for (final d in sorted) isoDay(d)]
                                : isoDay(sorted.first),
                          ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _LoadingSlide extends StatelessWidget {
  const _LoadingSlide({
    required this.slide,
    required this.name,
    required this.onDone,
  });

  final SurveySlide slide;
  final String name;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => SlideLayout(
    center: true,
    children: [
      if (slide.art.isNotEmpty)
        Reveal(
          child: Center(
            child: Floating(child: Illustration(slide.art, size: 190)),
          ),
        ),
      const SizedBox(height: 24),
      Center(
        child: ProgressRing(size: 104, color: AppColors.coral, onDone: onDone),
      ),
      const SizedBox(height: 24),
      Reveal(delay: 120, child: SlideTitle(withName(slide.title, name))),
      if (slide.text.isNotEmpty) ...[
        const SizedBox(height: 12),
        Reveal(delay: 220, child: SlideText(withName(slide.text, name))),
      ],
    ],
  );
}

/// Date de naissance : roulette jour / mois / année, valeur en grand.
class BirthSlide extends StatefulWidget {
  const BirthSlide({
    super.key,
    required this.initial,
    required this.today,
    required this.onDone,
    this.error,
    this.who = 'self',
  });

  final DateTime? initial;
  final DateTime today;

  /// Pour qui est le compte : `self`, `child` ou `relative`.
  final String who;
  final String? error;
  final ValueChanged<DateTime> onDone;

  @override
  State<BirthSlide> createState() => _BirthSlideState();
}

class _BirthSlideState extends State<BirthSlide> {
  late DateTime _date =
      widget.initial ??
      DateTime(widget.today.year - (widget.who == 'child' ? 5 : 25), 1, 1);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: SlideLayout(
          children: [
            const SizedBox(height: 8),
            Reveal(
              child: SlideTitle(
                widget.who == 'self'
                    ? 'Quelle est votre date de naissance ?'
                    : 'Quelle est sa date de naissance ?',
              ),
            ),
            const SizedBox(height: 10),
            const Reveal(
              delay: 80,
              child: SlideText('Elle figure dans le dossier Aphya Core.'),
            ),
            const SizedBox(height: 26),
            Reveal(
              delay: 120,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F3F5),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '${_date.day} ${monthNames[_date.month - 1]} ${_date.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppTheme.titleFont,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            if (widget.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 12),
                child: Text(
                  widget.error!,
                  style: const TextStyle(color: AppColors.danger, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
      SizedBox(
        height: 210,
        child: CupertinoTheme(
          data: const CupertinoThemeData(
            textTheme: CupertinoTextThemeData(
              dateTimePickerTextStyle: TextStyle(
                fontSize: 21,
                color: AppColors.textPrimary,
                fontFamily: AppTheme.bodyFont,
              ),
            ),
          ),
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            dateOrder: DatePickerDateOrder.dmy,
            initialDateTime: _date,
            minimumDate: DateTime(1900),
            maximumDate: widget.today,
            onDateTimeChanged: (d) =>
                setState(() => _date = DateUtils.dateOnly(d)),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
        child: SlideButton(
          label: 'Continuer',
          onPressed: () => widget.onDone(_date),
        ),
      ),
    ],
  );
}
