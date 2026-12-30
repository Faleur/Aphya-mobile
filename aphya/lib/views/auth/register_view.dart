import 'dart:async';

import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/api_config.dart';
import '../../api/session.dart';
import '../../components/aphya_logo.dart';
import '../../components/auth_widgets.dart';
import '../../components/illustration.dart';
import '../../components/period_calendar.dart';
import '../../components/pressable.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../accounts/child_created_view.dart';
import 'code_view.dart';
import 'signup_survey.dart';
import 'slide_kit.dart';
import '../../utils/altgr_input.dart';

/// Création de compte en slides plein écran, une question par écran.
///
/// Début commun : « Je suis APHYA », confidentialité, choix du profil.
/// - Patient : prénom, nom, sexe, date de naissance, puis le questionnaire
///   du serveur (adapté au sexe et aux réponses), téléphone, e-mail, ville et
///   mot de passe. Mêmes champs et mêmes contrôles que sur le site ; un code
///   de vérification est ensuite envoyé par e-mail.
/// - Professionnel : métier, questionnaire de ce métier, puis le site pour
///   terminer l'inscription avec les documents.
///
/// Sans réseau au moment de charger le questionnaire, l'inscription se fait
/// quand même, sans les questions.
class RegisterView extends StatefulWidget {
  const RegisterView({super.key, this.today, this.accountFor});

  /// Pour qui est ce compte (`child`, `relative`), si c'est déjà choisi.
  final String? accountFor;

  /// Date du jour (tests).
  final DateTime? today;

  @override
  State<RegisterView> createState() => _RegisterViewState();
}

class _Step {
  const _Step(this.key, [this.slide]);

  final String key;
  final SurveySlide? slide;
}

/// Champ du serveur → slide où il se corrige.
const _fieldStep = {
  'first_name': 'first_name',
  'last_name': 'last_name',
  'gender': 'gender',
  'date_of_birth': 'birth',
  'phone': 'phone',
  'email': 'email',
  'username': 'email',
  'city': 'city',
  'password1': 'password',
  'password2': 'password',
};

class _RegisterViewState extends State<RegisterView> {
  final _c = {
    for (final k in [
      'first_name',
      'last_name',
      'email',
      'phone',
      'city',
      'password1',
      'password2',
    ])
      k: k == 'phone' ? PhoneController() : TextEditingController(),
  };
  final _forms = <String, GlobalKey<FormState>>{};

  late final List<String> _history = [
    widget.accountFor == null ? 'welcome' : 'privacy',
  ];
  bool _forward = true;

  // Confidentialité
  bool _consentData = false;
  bool _consentTerms = false;

  // Profil
  late bool? _proMode = widget.accountFor == null ? null : false;
  _Pro? _pro;

  // Patient
  String? _gender;
  DateTime? _birth;
  late final Map<String, dynamic> _answers = {'for_self': ?widget.accountFor};

  /// `self`, `child` (compte enfant, avec code parent) ou `relative`.
  String? get _who => _answers['for_self'] as String?;
  bool get _forChild => _who == 'child';

  // Questionnaires chargés (par rôle) ; absent = pas encore chargé.
  final Map<String, List<SurveySlide>> _surveys = {};
  final Map<String, Future<void>> _loading = {};
  final Set<String> _offline = {};

  bool _busy = false;
  bool _tried = false;
  String? _error;
  Map<String, dynamic> _fieldErrors = const {};

  DateTime get _today => DateUtils.dateOnly(widget.today ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    _c['password1']!.addListener(_refresh);
    _c['password2']!.addListener(_refresh);
    _c['first_name']!.addListener(_refresh);
    // Le questionnaire patient se charge pendant les premiers écrans.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadSurvey('patient');
    });
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  GlobalKey<FormState> _form(String key) =>
      _forms.putIfAbsent(key, GlobalKey<FormState>.new);

  Future<void> _loadSurvey(String role) => _loading.putIfAbsent(role, () async {
    try {
      final data = await SessionScope.read(context).api
          .get('register/survey/', query: {'role': role})
          .timeout(const Duration(seconds: 12));
      if (mounted) {
        setState(() => _surveys[role] = SurveySlide.parse(data['slides']));
      }
    } catch (_) {
      // Hors ligne : on continue sans questionnaire (nouvel essai plus tard).
      _loading.remove(role);
      if (mounted) setState(() => _offline.add(role));
    }
  });

  String get _name => _c['first_name']!.text.trim();

  static final _helloFallback = SurveySlide(const {
    'id': 'hello',
    'type': 'info',
    'art': 'welcome',
    'title': "C'est un plaisir de faire votre connaissance, {name} !",
    'text':
        'Quelques questions pour préparer un suivi qui vous ressemble. '
        'Vous pouvez en passer.',
    'button': "C'est parti",
  });

  /// Parcours complet selon le profil et les réponses déjà données.
  List<_Step> get _flow {
    final steps = <_Step>[
      if (widget.accountFor == null) const _Step('welcome'),
      const _Step('privacy'),
      if (widget.accountFor == null) const _Step('profile'),
    ];
    if (_proMode == true) {
      steps.add(const _Step('pro_role'));
      final pro = _pro;
      if (pro != null) {
        for (final (i, s) in (_surveys[pro.role] ?? const []).indexed) {
          if (surveyVisible(s, _answers, null)) {
            steps.add(_Step('survey:${pro.role}:$i', s));
          }
        }
      }
      steps.add(const _Step('pro_finish'));
      return steps;
    }
    final survey = _surveys['patient'] ?? const <SurveySlide>[];
    final hello = survey.firstWhere(
      (s) => s.id == 'hello' && s.type == 'info',
      orElse: () => _helloFallback,
    );
    if (widget.accountFor == null) steps.add(const _Step('for_whom'));
    steps
      ..add(const _Step('first_name'))
      ..add(const _Step('last_name'));
    if (_who == null || _who == 'self') steps.add(_Step('hello', hello));
    steps
      ..add(const _Step('gender'))
      ..add(const _Step('birth'));
    for (final (i, s) in survey.indexed) {
      // « Pour qui » est demandé au début ; « hello » est déjà placé.
      if (identical(s, hello) || s.id == 'for_self' || s.id == 'hello') {
        continue;
      }
      if (surveyVisible(s, _answers, _gender)) {
        steps.add(_Step('survey:patient:$i', s));
      }
    }
    steps
      ..add(const _Step('phone'))
      ..add(const _Step('email'))
      ..add(const _Step('city'))
      ..add(const _Step('password'));
    return steps;
  }

  String get _current => _history.last;

  void _go(String key, {bool forward = true}) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _forward = forward;
      _tried = false;
      _error = null;
      if (forward) {
        _history.add(key);
      } else {
        final i = _history.lastIndexOf(key);
        if (i >= 0) {
          _history.removeRange(i + 1, _history.length);
        } else {
          _history.add(key);
        }
      }
    });
  }

  void _next() {
    final flow = _flow;
    final i = flow.indexWhere((s) => s.key == _current);
    if (i + 1 < flow.length) _go(flow[i + 1].key);
  }

  void _back() {
    if (_history.length <= 1) {
      Navigator.of(context).maybePop();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _forward = false;
      _tried = false;
      _error = null;
      _history.removeLast();
      // On ne revient pas sur un écran de calcul : il repartirait tout seul.
      final flow = _flow;
      while (_history.length > 1) {
        final step = flow.where((s) => s.key == _history.last).firstOrNull;
        if (step?.slide?.type != 'loading') break;
        _history.removeLast();
      }
    });
  }

  /// Réponse à une question du questionnaire, puis suite.
  void _answer(SurveySlide slide, Object? value) {
    if (value == null) {
      _answers.remove(slide.id);
    } else {
      _answers[slide.id] = value;
    }
    _next();
  }

  /// Avertissement « Passer » : saute la question [id].
  void _skipTo(String id) {
    final flow = _flow;
    final from = flow.indexWhere((s) => s.key == _current);
    final target = flow.indexWhere(
      (s) => s.slide?.id == id,
      from < 0 ? 0 : from + 1,
    );
    if (target < 0) return _next();
    _answers.remove(id);
    if (target + 1 < flow.length) _go(flow[target + 1].key);
  }

  void _ignore(_Step step) {
    if (step.slide != null) {
      _answers.remove(step.slide!.id);
    } else if (step.key == 'city') {
      _c['city']!.clear();
    }
    _next();
  }

  // ---------------------------------------------------------------------
  // Contrôles (identiques à l'ancien formulaire)
  // ---------------------------------------------------------------------
  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null;

  String? _email(String? v) {
    final text = (v ?? '').trim();
    if (text.isEmpty) return 'Champ obligatoire';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
      return 'Adresse e-mail invalide';
    }
    final domain = text.split('@').last.toLowerCase();
    if (_tempDomains.contains(domain)) {
      return 'Les adresses e-mail temporaires ne sont pas acceptées';
    }
    if (_fakeDomains.contains(domain) ||
        RegExp(r'\.(test|example|invalid|localhost|local)$').hasMatch(domain)) {
      return "Cette adresse n'est pas réelle";
    }
    final fix = _typos[domain];
    if (fix != null) return 'Vouliez-vous dire …@$fix ?';
    return null;
  }

  // Le serveur fait le contrôle complet (domaine qui reçoit des e-mails, puis code
  // envoyé à l'adresse) ; ici, les erreurs les plus courantes, avant l'envoi.
  static const _tempDomains = {
    'yopmail.com',
    'yopmail.fr',
    'mailinator.com',
    'guerrillamail.com',
    '10minutemail.com',
    'temp-mail.org',
    'tempmail.com',
    'trashmail.com',
    'getnada.com',
    'maildrop.cc',
    'dispostable.com',
    'mail.tm',
    'jetable.org',
  };
  static const _fakeDomains = {
    'example.com',
    'example.net',
    'example.org',
    'exemple.com',
    'test.com',
  };
  static const _typos = {
    'gmial.com': 'gmail.com',
    'gmal.com': 'gmail.com',
    'gmail.co': 'gmail.com',
    'gmail.fr': 'gmail.com',
    'gamil.com': 'gmail.com',
    'gnail.com': 'gmail.com',
    'yaho.com': 'yahoo.com',
    'yahoo.co': 'yahoo.com',
    'hotmial.com': 'hotmail.com',
    'hotmail.co': 'hotmail.com',
    'outlok.com': 'outlook.com',
    'icloud.co': 'icloud.com',
  };

  String? _serverError(String name) {
    final list = _fieldErrors[name];
    return list is List && list.isNotEmpty ? '${list.first}' : null;
  }

  bool get _passwordLong => _c['password1']!.text.length >= 8;
  bool get _passwordNotDigits =>
      _c['password1']!.text.isNotEmpty &&
      !RegExp(r'^\d+$').hasMatch(_c['password1']!.text);
  bool get _passwordsMatch =>
      _c['password2']!.text.isNotEmpty &&
      _c['password1']!.text == _c['password2']!.text;

  /// Valide la slide de saisie en cours puis passe à la suite.
  void _submitField(String key) {
    setState(() => _tried = true);
    final ok = _form(key).currentState?.validate() ?? true;
    if (!ok) return;
    if (key == 'password') {
      if (!(_passwordLong && _passwordNotDigits && _passwordsMatch)) return;
      _submit();
      return;
    }
    _next();
  }

  /// Réponses aux questions encore visibles (le serveur refait ce tri).
  Map<String, dynamic> get _survey {
    final ids = {for (final s in _flow) s.slide?.id};
    return {
      for (final e in _answers.entries)
        if (ids.contains(e.key)) e.key: e.value,
    };
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    final navigator = Navigator.of(context);
    final name = _name;
    try {
      final data = await SessionScope.read(context).register({
        'account_for': _who ?? 'self',
        for (final e in _c.entries) e.key: e.value.text.trim(),
        'phone': (_c['phone']! as PhoneController).international,
        'gender': _gender,
        'date_of_birth': isoDay(_birth!),
        'survey': _survey,
      });
      if (data['parent_code'] != null) {
        navigator.pushReplacement(
          MaterialPageRoute(builder: (_) => ChildCreatedView(data: data)),
        );
        return;
      }
      final step = LoginStep.fromJson(data);
      navigator.pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 450),
          pageBuilder: (_, _, _) => _CreatingProgram(step: step, name: name),
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );
    } on ApiException catch (e) {
      final errors = (e.data['errors'] as Map<String, dynamic>?) ?? const {};
      // Revient à la première slide qui contient une erreur.
      final keys = {
        for (final f in errors.keys)
          if (_fieldStep[f] != null) _fieldStep[f],
      };
      final target = _flow.where((s) => keys.contains(s.key)).firstOrNull;
      setState(() {
        _fieldErrors = errors;
        _tried = true;
      });
      if (target != null && target.key != _current) {
        _go(target.key, forward: false);
        setState(() {
          _tried = true;
          _fieldErrors = errors;
        });
      }
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choosePro(_Pro pro) async {
    if (!pro.available) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Service pas disponible pour le moment.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    setState(() {
      if (_pro != pro) _answers.clear();
      _pro = pro;
      _busy = true;
    });
    await _loadSurvey(pro.role);
    if (!mounted) return;
    setState(() => _busy = false);
    _next();
  }

  void _openSite() => launchUrl(
    Uri.parse('${ApiConfig.baseUrl}${_pro!.path}'),
    mode: LaunchMode.inAppBrowserView,
  );

  // ---------------------------------------------------------------------
  // Écran
  // ---------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final flow = _flow;
    final index = flow.indexWhere((s) => s.key == _current);
    final step = index < 0 ? _Step(_current) : flow[index];
    final reduce = reduceMotion(context);
    // Tant que le questionnaire n'est pas chargé, on compte des questions à venir.
    final role = _proMode == true ? _pro?.role : 'patient';
    final pending =
        role == null ||
            (!_surveys.containsKey(role) && !_offline.contains(role))
        ? (_proMode == true ? 5 : 20)
        : 0;
    final total = flow.length + pending;
    final progress = total <= 1
        ? 0.0
        : (index.clamp(0, total - 1)) / (total - 1);
    final canIgnore = step.slide?.isQuestion == true || step.key == 'city';

    final page = AnimatedSwitcher(
      duration: Duration(milliseconds: reduce ? 0 : 420),
      reverseDuration: Duration(milliseconds: reduce ? 0 : 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey(step.key);
        final dx = (incoming == _forward) ? 0.22 : -0.22;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: Offset(dx, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: KeyedSubtree(key: ValueKey(step.key), child: _page(step)),
    );

    if (step.key == 'welcome') {
      return PopScope(
        canPop: true,
        child: Scaffold(backgroundColor: AppColors.navy, body: page),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Retour',
                      onPressed: _busy ? null : _back,
                      icon: const Icon(Icons.arrow_back_ios_new_rounded),
                      color: AppColors.textPrimary,
                    ),
                    Expanded(child: _ProgressLine(value: progress)),
                    SizedBox(
                      width: 92,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: canIgnore ? 1 : 0,
                        child: TextButton(
                          onPressed: canIgnore && !_busy
                              ? () => _ignore(step)
                              : null,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.textSecondary,
                            textStyle: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              fontFamily: AppTheme.bodyFont,
                            ),
                          ),
                          child: const Text('Ignorer'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: page),
            ],
          ),
        ),
      ),
    );
  }

  Widget _page(_Step step) {
    final slide = step.slide;
    if (slide != null) {
      return SurveySlideView(
        slide: slide,
        name: _name,
        answers: _answers,
        today: _today,
        // Une slide qui sort (animation en cours) ne fait plus avancer le parcours.
        onAnswer: (v) {
          if (_current == step.key) _answer(slide, v);
        },
        onNext: () {
          if (_current == step.key) _next();
        },
        onSkipTo: (id) {
          if (_current == step.key) _skipTo(id);
        },
      );
    }
    return switch (step.key) {
      'welcome' => _Welcome(
        onStart: _next,
        onLogin: () => Navigator.of(context).maybePop(),
      ),
      'privacy' => _privacy(),
      'profile' => _profile(),
      'for_whom' => _forWhom(),
      'pro_role' => _proRole(),
      'pro_finish' => _proFinish(),
      'first_name' => _textSlide(
        'first_name',
        title: switch (_who) {
          'child' => 'Quel est le prénom de votre enfant ?',
          'relative' => 'Quel est le prénom de votre proche ?',
          _ => "Comment souhaitez-vous qu'on vous appelle ?",
        },
        subtitle: _who == null || _who == 'self'
            ? 'Votre prénom, tel qu’il figure sur vos papiers.'
            : 'Tel qu’il figure sur ses papiers.',
        hint: 'Prénom',
        caps: TextCapitalization.words,
        autofill: const [AutofillHints.givenName],
      ),
      'last_name' => _textSlide(
        'last_name',
        title: _who == 'child' || _who == 'relative'
            ? 'Et son nom de famille ?'
            : _name.isEmpty
            ? 'Et votre nom de famille ?'
            : 'Et votre nom de famille, $_name ?',
        subtitle: 'Il apparaît sur les ordonnances et le dossier.',
        hint: 'Nom de famille',
        caps: TextCapitalization.words,
        autofill: const [AutofillHints.familyName],
      ),
      'gender' => _genderSlide(),
      'birth' => BirthSlide(
        initial: _birth,
        today: _today,
        who: _who ?? 'self',
        error: _serverError('date_of_birth'),
        onDone: (d) {
          _birth = d;
          _next();
        },
      ),
      'phone' => _phoneSlide(),
      'email' => _textSlide(
        'email',
        title: _who == 'relative'
            ? 'Quelle est son adresse e-mail ?'
            : 'Quelle est votre adresse e-mail ?',
        subtitle: _forChild
            ? 'La vôtre, en tant que parent. Elle peut déjà servir à votre compte.'
            : 'Nous y enverrons un code pour vérifier le compte.',
        hint: 'nom@exemple.cd',
        type: TextInputType.emailAddress,
        icon: Icons.alternate_email_rounded,
        validator: _email,
        autofill: const [AutofillHints.email],
      ),
      'city' => _textSlide(
        'city',
        title: _who == 'child' || _who == 'relative'
            ? 'Dans quelle ville habite cette personne ?'
            : 'Dans quelle ville habitez-vous ?',
        subtitle: 'Pour proposer les pharmacies et médecins proches.',
        hint: 'Kinshasa',
        icon: Icons.location_city_rounded,
        required: false,
        caps: TextCapitalization.words,
        autofill: const [AutofillHints.addressCity],
      ),
      'password' => _passwordSlide(),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _errorBox() => AnimatedSize(
    duration: const Duration(milliseconds: 220),
    child: _error == null
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: NoticeBox(_error!),
          ),
  );

  Widget _privacy() {
    final both = _consentData && _consentTerms;
    Widget consent(String text, bool value, ValueChanged<bool> onChanged) =>
        Semantics(
          checked: value,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onChanged(!value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CheckCircle(checked: value),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(
                        fontSize: 15.5,
                        height: 1.45,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    return SlideLayout(
      bottom: [
        SlideLink(
          'Tout accepter',
          onTap: () => setState(() {
            _consentData = true;
            _consentTerms = true;
          }),
        ),
        SlideButton(label: 'Suivant', onPressed: both ? _next : null),
      ],
      children: [
        const Reveal(
          dy: 24,
          child: Center(
            child: Floating(child: Illustration('privacy', size: 190)),
          ),
        ),
        const SizedBox(height: 22),
        const Reveal(
          delay: 100,
          child: SlideTitle('La confidentialité en priorité'),
        ),
        const SizedBox(height: 10),
        const Reveal(
          delay: 160,
          child: SlideText(
            'Vos données de santé restent chiffrées et ne sont jamais vendues.',
          ),
        ),
        const SizedBox(height: 18),
        Reveal(
          delay: 220,
          child: consent(
            'J’accepte le traitement de mes données personnelles de santé pour '
            'utiliser les fonctions d’APHYA (suivi, rappels, dossier médical).',
            _consentData,
            (v) => setState(() => _consentData = v),
          ),
        ),
        Reveal(
          delay: 280,
          child: consent(
            'J’accepte la politique de confidentialité et les conditions '
            'd’utilisation d’APHYA.',
            _consentTerms,
            (v) => setState(() => _consentTerms = v),
          ),
        ),
      ],
    );
  }

  Widget _profile() => SlideLayout(
    children: [
      const SizedBox(height: 8),
      const Reveal(child: SlideTitle('Vous êtes…')),
      const SizedBox(height: 10),
      const Reveal(
        delay: 80,
        child: SlideText('Votre parcours s’adapte au profil choisi.'),
      ),
      const SizedBox(height: 28),
      FadeInItem(
        index: 0,
        child: _BigChoice(
          art: 'patient',
          icon: Icons.person_rounded,
          title: 'Patient',
          text: 'Mon dossier, mes traitements, mes médicaments, mon cycle.',
          selected: _proMode == false,
          onTap: () => _pickProfile(false),
        ),
      ),
      const SizedBox(height: 14),
      FadeInItem(
        index: 1,
        child: _BigChoice(
          art: 'professional',
          icon: Icons.badge_rounded,
          title: 'Professionnel de santé',
          text: 'Médecin, pharmacie, banque de sang ou service d’urgences.',
          selected: _proMode == true,
          onTap: () => _pickProfile(true),
        ),
      ),
    ],
  );

  Widget _forWhom() => SlideLayout(
    children: [
      const SizedBox(height: 8),
      const Reveal(child: SlideTitle('Pour qui créez-vous ce compte ?')),
      const SizedBox(height: 10),
      const Reveal(
        delay: 80,
        child: SlideText(
          'Pour un enfant, vous recevrez un code parent : il vous permettra '
          'd’ouvrir son compte depuis le vôtre.',
        ),
      ),
      const SizedBox(height: 28),
      for (final (i, (value, icon, title, text)) in const [
        ('self', Icons.person_rounded, 'Pour moi', 'Mon propre dossier.'),
        (
          'child',
          Icons.child_care_rounded,
          'Pour mon enfant',
          'Moins de 18 ans.',
        ),
        (
          'relative',
          Icons.people_alt_rounded,
          'Pour un proche',
          'Un compte à son nom, avec son e-mail.',
        ),
      ].indexed) ...[
        if (i > 0) const SizedBox(height: 14),
        FadeInItem(
          index: i,
          child: _BigChoice(
            art: '',
            icon: icon,
            title: title,
            text: text,
            selected: _who == value,
            onTap: () {
              setState(() => _answers['for_self'] = value);
              Timer(
                Duration(milliseconds: reduceMotion(context) ? 40 : 240),
                () {
                  if (mounted && _current == 'for_whom') _next();
                },
              );
            },
          ),
        ),
      ],
    ],
  );

  void _pickProfile(bool pro) {
    setState(() {
      if (_proMode != pro) _answers.clear();
      _proMode = pro;
      if (!pro) _pro = null;
    });
    if (!pro) _loadSurvey('patient');
    Timer(Duration(milliseconds: reduceMotion(context) ? 40 : 240), () {
      if (mounted && _current == 'profile') _next();
    });
  }

  Widget _proRole() => SlideLayout(
    children: [
      const SizedBox(height: 8),
      const Reveal(child: SlideTitle('Quel est votre métier ?')),
      const SizedBox(height: 10),
      const Reveal(
        delay: 80,
        child: SlideText(
          'Les questions suivantes s’adaptent à votre activité.',
        ),
      ),
      const SizedBox(height: 26),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.98,
        children: [
          for (final (i, p) in _Pro.values.indexed)
            FadeInItem(
              index: i,
              child: _RoleTile(
                pro: p,
                selected: _pro == p,
                busy: _busy && _pro == p,
                onTap: _busy ? null : () => _choosePro(p),
              ),
            ),
        ],
      ),
    ],
  );

  Widget _proFinish() {
    final pro = _pro!;
    return SlideLayout(
      center: true,
      bottom: [
        SlideButton(
          label: 'Continuer sur le site',
          icon: Icons.open_in_new_rounded,
          onPressed: _openSite,
        ),
      ],
      children: [
        Reveal(
          dy: 30,
          child: Center(
            child: Floating(
              child: Illustration(pro.art, size: 200, fallback: pro.icon),
            ),
          ),
        ),
        const SizedBox(height: 26),
        const Reveal(
          delay: 100,
          child: SlideTitle('Dernière étape sur le site APHYA'),
        ),
        const SizedBox(height: 14),
        Reveal(
          delay: 200,
          child: SlideText(
            'Le compte « ${pro.label} » se termine sur le site, avec vos '
            'documents (diplôme, agrément…). L’équipe APHYA les vérifie '
            'avant d’activer votre compte.',
          ),
        ),
      ],
    );
  }

  Widget _textSlide(
    String name, {
    required String title,
    String? subtitle,
    String? hint,
    TextInputType? type,
    IconData? icon,
    FormFieldValidator<String>? validator,
    bool required = true,
    TextCapitalization caps = TextCapitalization.none,
    Iterable<String>? autofill,
  }) => Form(
    key: _form(name),
    autovalidateMode: _tried
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.disabled,
    child: SlideLayout(
      bottom: [
        SlideButton(label: 'Suivant', onPressed: () => _submitField(name)),
      ],
      children: [
        const SizedBox(height: 8),
        Reveal(child: SlideTitle(title)),
        if (subtitle != null) ...[
          const SizedBox(height: 10),
          Reveal(delay: 80, child: SlideText(subtitle)),
        ],
        const SizedBox(height: 28),
        _errorBox(),
        Reveal(
          delay: 140,
          child: TextFormField(
            key: ValueKey('field-$name'),
            controller: _c[name],
            autofocus: true,
            inputFormatters: const [AsciiDigitsFormatter()],
            keyboardType: type,
            autocorrect: type != TextInputType.emailAddress,
            enableSuggestions: type != TextInputType.emailAddress,
            textCapitalization: caps,
            textInputAction: TextInputAction.next,
            autofillHints: autofill,
            onFieldSubmitted: (_) => _submitField(name),
            validator: validator ?? (required ? _required : null),
            textAlign: icon == null ? TextAlign.center : TextAlign.start,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            decoration: _bigInput(
              hint: hint,
              icon: icon,
              error: _serverError(name),
            ),
          ),
        ),
      ],
    ),
  );

  InputDecoration _bigInput({String? hint, IconData? icon, String? error}) =>
      InputDecoration(
        hintText: hint,
        errorText: error,
        errorMaxLines: 3,
        filled: true,
        fillColor: const Color(0xFFF2F3F5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 18,
        ),
        prefixIcon: icon == null ? null : Icon(icon, size: 22),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
      );

  Widget _genderSlide() {
    final missing = _tried && _gender == null;
    Widget card(String value, String label, IconData icon, Color color) {
      final on = _gender == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: Pressable(
            scale: 0.95,
            onTap: () {
              setState(() => _gender = value);
              Timer(
                Duration(milliseconds: reduceMotion(context) ? 40 : 260),
                () {
                  if (mounted && _current == 'gender') _next();
                },
              );
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              height: 190,
              decoration: BoxDecoration(
                color: on
                    ? color.withValues(alpha: 0.10)
                    : const Color(0xFFF2F3F5),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: on
                      ? color
                      : missing
                      ? AppColors.danger
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: on ? 1.12 : 1,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: on ? 0.22 : 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 46, color: color),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: on ? color : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SlideLayout(
      children: [
        const SizedBox(height: 8),
        Reveal(
          child: SlideTitle(switch (_who) {
            'child' => 'Votre enfant est…',
            'relative' => 'Votre proche est…',
            _ => 'Quel est votre sexe ?',
          }),
        ),
        const SizedBox(height: 10),
        const Reveal(
          delay: 80,
          child: SlideText(
            'Le suivi s’adapte : règles et grossesse, ou suivi général.',
          ),
        ),
        const SizedBox(height: 30),
        _errorBox(),
        Reveal(
          delay: 140,
          child: Row(
            children: [
              card(
                'F',
                _forChild ? 'Fille' : 'Femme',
                Icons.female_rounded,
                AppColors.coral,
              ),
              const SizedBox(width: 14),
              card(
                'M',
                _forChild ? 'Garçon' : 'Homme',
                Icons.male_rounded,
                AppColors.primary,
              ),
            ],
          ),
        ),
        if (_serverError('gender') != null)
          _FieldError(_serverError('gender')!),
      ],
    );
  }

  Widget _phoneSlide() => Form(
    key: _form('phone'),
    autovalidateMode: _tried
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.disabled,
    child: SlideLayout(
      bottom: [
        SlideButton(label: 'Suivant', onPressed: () => _submitField('phone')),
      ],
      children: [
        const SizedBox(height: 8),
        Reveal(
          child: SlideTitle(
            _who == 'relative'
                ? 'Quel est son numéro de téléphone ?'
                : 'Quel est votre numéro de téléphone ?',
          ),
        ),
        const SizedBox(height: 10),
        Reveal(
          delay: 80,
          child: SlideText(switch (_who) {
            'child' =>
              'Le vôtre, en tant que parent : il sera le contact '
                  'd’urgence de votre enfant.',
            'relative' => 'Il lui servira à se connecter à APHYA.',
            _ => 'Il vous servira à vous connecter à APHYA.',
          }),
        ),
        const SizedBox(height: 28),
        _errorBox(),
        Reveal(
          delay: 140,
          child: PhoneField(
            controller: _c['phone']! as PhoneController,
            autofocus: true,
          ),
        ),
        if (_serverError('phone') != null) _FieldError(_serverError('phone')!),
      ],
    ),
  );

  Widget _passwordSlide() => Form(
    key: _form('password'),
    autovalidateMode: _tried
        ? AutovalidateMode.onUserInteraction
        : AutovalidateMode.disabled,
    child: SlideLayout(
      bottom: [
        SlideButton(
          label: _who == null || _who == 'self'
              ? 'Créer mon compte'
              : 'Créer son compte',
          busy: _busy,
          onPressed: () => _submitField('password'),
        ),
      ],
      children: [
        const SizedBox(height: 8),
        const Reveal(child: SlideTitle('Choisissez un mot de passe')),
        const SizedBox(height: 10),
        const Reveal(
          delay: 80,
          child: SlideText('Il protège le dossier et les données de santé.'),
        ),
        const SizedBox(height: 26),
        _errorBox(),
        PasswordField(
          controller: _c['password1']!,
          hint: 'Au moins 8 caractères',
          textInputAction: TextInputAction.next,
          newPassword: true,
          autofocus: true,
          errorText: _serverError('password1'),
        ),
        const SizedBox(height: 12),
        PasswordField(
          controller: _c['password2']!,
          hint: 'Le même mot de passe',
          newPassword: true,
          errorText: _serverError('password2'),
          onSubmitted: (_) => _submitField('password'),
        ),
        const SizedBox(height: 16),
        _Rule('8 caractères au minimum', _passwordLong, _tried),
        _Rule('Pas uniquement des chiffres', _passwordNotDigits, _tried),
        _Rule(
          'Les deux mots de passe sont identiques',
          _passwordsMatch,
          _tried,
        ),
      ],
    ),
  );
}

/// Barre de progression fine en haut des slides.
class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Progression',
    value: '${(value * 100).round()} %',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        height: 4,
        color: const Color(0xFFE5E7EB),
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: Duration(milliseconds: reduceMotion(context) ? 0 : 420),
          curve: Curves.easeOutCubic,
          widthFactor: value.clamp(0.02, 1.0),
          heightFactor: 1,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primary, AppColors.navy],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Premier écran : « Je suis APHYA », logo animé sur fond bleu.
class _Welcome extends StatefulWidget {
  const _Welcome({required this.onStart, required this.onLogin});

  final VoidCallback onStart;
  final VoidCallback onLogin;

  @override
  State<_Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<_Welcome>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF3B82F6), AppColors.primary, AppColors.navy],
      ),
    ),
    child: SafeArea(
      child: Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Retour',
              color: Colors.white,
              onPressed: widget.onLogin,
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
            ),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    SizedBox(
                      width: 230,
                      height: 230,
                      child: AnimatedBuilder(
                        animation: _pulse,
                        builder: (context, child) => CustomPaint(
                          painter: _Pulse(_pulse.value),
                          child: child,
                        ),
                        child: const Center(
                          child: BounceIn(from: 0.4, child: _LogoBadge()),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Reveal(
                      delay: 150,
                      child: Text(
                        'Je suis APHYA',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppTheme.titleFont,
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Reveal(
                      delay: 300,
                      child: Text(
                        'Votre dossier médical, vos traitements, vos '
                        'médicaments et votre cycle, au même endroit.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.86),
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Reveal(
              delay: 450,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Pressable(
                    child: SizedBox(
                      height: 56,
                      child: FilledButton(
                        onPressed: widget.onStart,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.primary,
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            fontFamily: AppTheme.bodyFont,
                          ),
                        ),
                        child: const Text('Commencer'),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onLogin,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                    ),
                    child: const Text(
                      'J’ai déjà un compte',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15.5,
                      ),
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
}

class _LogoBadge extends StatelessWidget {
  const _LogoBadge();

  @override
  Widget build(BuildContext context) => Container(
    width: 112,
    height: 112,
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: AppColors.ink.withValues(alpha: 0.25),
          blurRadius: 30,
          offset: const Offset(0, 12),
        ),
      ],
    ),
    alignment: Alignment.center,
    child: const HeartPulse(
      size: 64,
      color: AppColors.primary,
      line: Colors.white,
    ),
  );
}

/// Ondes qui s'élargissent autour du logo.
class _Pulse extends CustomPainter {
  _Pulse(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      final r = 56 + p * (size.shortestSide / 2 - 56);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: (1 - p) * 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_Pulse old) => old.t != t;
}

/// Grande carte de choix (Patient / Professionnel).
class _BigChoice extends StatelessWidget {
  const _BigChoice({
    required this.art,
    required this.icon,
    required this.title,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String art;
  final IconData icon;
  final String title;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Pressable(
      scale: 0.97,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.transparent,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.09),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            if (art.isEmpty)
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: AppColors.primary, size: 28),
              )
            else
              Illustration(art, size: 76, fallback: icon),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: AppTheme.titleFont,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: selected ? AppColors.primary : AppColors.textHint,
            ),
          ],
        ),
      ),
    ),
  );
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({
    required this.pro,
    required this.selected,
    required this.busy,
    required this.onTap,
  });

  final _Pro pro;
  final bool selected;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Pressable(
      scale: 0.95,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : Colors.white,
          borderRadius: BorderRadius.circular(18),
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
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 76,
              child: Center(
                child: busy
                    ? const AphyaLoader(size: 40)
                    : Opacity(
                        opacity: pro.available ? 1 : 0.5,
                        child: Illustration(
                          pro.art,
                          size: 76,
                          fallback: pro.icon,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              pro.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: !pro.available
                    ? AppColors.textSecondary
                    : selected
                    ? AppColors.navy
                    : AppColors.textPrimary,
              ),
            ),
            if (!pro.available) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Bientôt',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Après l'envoi : « Création de votre programme personnel… », puis le code e-mail.
class _CreatingProgram extends StatelessWidget {
  const _CreatingProgram({required this.step, required this.name});

  final LoginStep step;
  final String name;

  @override
  Widget build(BuildContext context) {
    final items = [
      'Vos réponses sont enregistrées',
      'Vos rappels se préparent',
      'Votre espace santé est presque prêt',
    ];
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFEFF4FF), Colors.white, Color(0xFFFFF1F3)],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    ProgressRing(
                      size: 170,
                      duration: const Duration(milliseconds: 3200),
                      onDone: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute(builder: (_) => CodeView(step: step)),
                      ),
                    ),
                    const SizedBox(height: 32),
                    Reveal(
                      child: SlideTitle(
                        name.isEmpty
                            ? 'Création de votre programme personnel…'
                            : '$name, création de votre programme personnel…',
                      ),
                    ),
                    const SizedBox(height: 22),
                    for (final (i, text) in items.indexed)
                      Reveal(
                        delay: 500 + i * 700,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.success,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  text,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    color: AppColors.textBody,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, left: 12),
    child: Text(
      text,
      style: const TextStyle(color: AppColors.danger, fontSize: 13),
    ),
  );
}

/// Règle du mot de passe, cochée quand elle est respectée.
class _Rule extends StatelessWidget {
  const _Rule(this.text, this.ok, this.tried);

  final String text;
  final bool ok;
  final bool tried;

  @override
  Widget build(BuildContext context) {
    final color = ok
        ? AppColors.success
        : tried
        ? AppColors.danger
        : AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Icon(
              ok
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              key: ValueKey(ok),
              size: 18,
              color: color,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13.5,
                color: ok ? AppColors.success : AppColors.textBody,
                fontWeight: ok ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Métiers des professionnels : leur inscription (avec agrément) se termine sur le site.
enum _Pro {
  doctor(
    'Médecin',
    Icons.medical_services_rounded,
    '/doctor/register/',
    'doctor',
    'doctor',
  ),
  pharmacy(
    'Pharmacie',
    Icons.local_pharmacy_rounded,
    '/pharmacy/register/',
    'pharmacy',
    'pharmacy',
  ),
  bloodBank(
    'Banque de sang',
    Icons.bloodtype_rounded,
    '/bloodbank/register/',
    'blood_bank',
    'blood',
    available: false,
  ),
  emergency(
    'Urgences',
    Icons.emergency_rounded,
    '/emergency/register/',
    'emergency',
    'emergency',
    available: false,
  );

  const _Pro(
    this.label,
    this.icon,
    this.path,
    this.role,
    this.art, {
    this.available = true,
  });

  /// Faux tant que l'inscription de ce métier n'est pas ouverte.
  final bool available;

  final String label;
  final IconData icon;
  final String path;

  /// Rôle du questionnaire (`?role=`).
  final String role;

  /// Illustration (`assets/illustrations/<art>.svg`).
  final String art;
}
