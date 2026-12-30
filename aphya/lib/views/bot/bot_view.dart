import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../api/api_client.dart';
import '../../api/api_config.dart';
import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/sos_sheet.dart';
import '../../components/ui.dart';
import '../../models/user_role.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../core/dossier_view.dart';
import '../doctor/doctor_views.dart';
import '../find/find_view.dart';
import '../messages/attachment_composer.dart';
import '../messages/chat_common.dart' show SheetChoice;
import '../messages/messages_view.dart';
import '../orders/orders_view.dart';
import '../pharma/pharma_view.dart';
import '../prescriptions/prescriptions_view.dart';
import 'bot_text.dart';

/// Rond foncé avec le robot d'Aphya Bot.
class BotMark extends StatelessWidget {
  const BotMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppColors.ink,
      shape: BoxShape.circle,
    ),
    child: ShaderMask(
      shaderCallback: (r) => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF93C5FD), Color(0xFFC4B5FD)],
      ).createShader(r),
      child: Icon(Icons.smart_toy_rounded, color: Colors.white, size: size / 2),
    ),
  );
}

/// Petit bouton flottant qui ouvre Aphya Bot depuis tous les onglets.
class BotButton extends StatelessWidget {
  const BotButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 54,
    height: 54,
    child: FloatingActionButton(
      heroTag: null,
      tooltip: 'Aphya Bot',
      onPressed: onPressed,
      backgroundColor: AppColors.ink,
      elevation: 4,
      shape: const CircleBorder(),
      child: const BotMark(size: 54),
    ),
  );
}

/// Aphya Bot : une messagerie. Les conversations sont les mêmes que sur le site.
class BotView extends StatefulWidget {
  const BotView({super.key});

  @override
  State<BotView> createState() => _BotViewState();
}

/// Un message affiché : reçu du serveur, ou en cours d'écriture.
class _Msg {
  _Msg.user(this.text, [this.sent = const []]) : mine = true;
  _Msg.answering() : mine = false, text = '', sent = const [], live = true;
  _Msg.fromJson(Map<String, dynamic> d)
    : mine = d['role'] == 'user',
      sent = const [],
      text = '' {
    fill(d);
  }

  final bool mine;
  String text;
  int? id;
  int rating = 0;
  bool stopped = false;
  List<Map<String, dynamic>> files = const [];
  List<Map<String, dynamic>> sources = const [];
  List<Map<String, dynamic>> actions = const [];

  /// Fichiers choisis sur le téléphone, avant la réponse du serveur.
  final List<PickedAttachment> sent;

  /// Réponse en cours, ce que fait le bot, et problème éventuel.
  bool live = false;
  String status = 'Réfléchit';
  String? error;

  void fill(Map<String, dynamic> d) {
    id = d['id'] as int;
    text = '${d['text']}';
    rating = d['rating'] as int? ?? 0;
    stopped = d['stopped'] == true;
    files = listOf(d['files']);
    sources = listOf(d['sources']);
    actions = listOf(d['actions']);
  }
}

/// Conversation à voix haute : le bot écoute, répond, puis écoute de nouveau.
enum _Talk { off, listening, thinking, speaking, paused }

class _BotViewState extends State<BotView> {
  static const _root = 'bot/';

  /// Icônes des idées envoyées par le serveur (mêmes noms que sur le site).
  static const _ideaIcons = {
    'pills': Icons.medication_outlined,
    'temperature-high': Icons.thermostat_rounded,
    'clock': Icons.schedule_rounded,
    'file-medical': Icons.assignment_outlined,
    'folder-open': Icons.folder_open_rounded,
    'file-prescription': Icons.description_outlined,
    'box': Icons.inventory_2_outlined,
    'triangle-exclamation': Icons.warning_amber_rounded,
    'bag-shopping': Icons.shopping_bag_outlined,
    'chart-line': Icons.show_chart_rounded,
  };

  final _scaffold = GlobalKey<ScaffoldState>();
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _speech = SpeechToText();
  final _voice = FlutterTts();

  Map<String, dynamic> _state = const {};
  List<Map<String, dynamic>> _items = const [];
  List<_Msg> _messages = [];
  List<PickedAttachment> _files = [];
  int? _current;
  String _title = '';
  _Msg? _editing;
  StreamSubscription<Map<String, dynamic>>? _running;
  bool _listening = false;
  _Msg? _reading;
  _Talk _talk = _Talk.off;
  String _heard = '';
  bool _talkSos = false;
  bool _opening = false;

  /// La vue suit la fin de la réponse tant que l'utilisateur ne remonte pas.
  bool _follow = true;

  /// Change à chaque conversation ouverte : une réponse en retard est ignorée.
  int _seen = 0;

  ApiClient get _api => SessionScope.read(context).api;
  bool get _ai => _state['active'] == true;

  @override
  void initState() {
    super.initState();
    _api.record('bot_open');
    _input.addListener(() => setState(() {}));
    _scroll.addListener(() {
      final p = _scroll.position;
      final end = p.maxScrollExtent - p.pixels < 90;
      if (end != _follow) setState(() => _follow = end);
    });
    _voice.setLanguage('fr-FR');
    void silent() {
      if (!mounted) return;
      setState(() => _reading = null);
      if (_talk == _Talk.speaking) _hear();
    }

    _voice.setCompletionHandler(silent);
    _voice.setErrorHandler((_) => silent());
    _load(first: true);
  }

  @override
  void dispose() {
    _running?.cancel();
    _speech.cancel();
    _voice.stop();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _say(Object e) {
    if (mounted) showMessage(context, '$e');
  }

  // ---------------------------------------------------------- Conversations
  Future<void> _load({bool first = false}) async {
    try {
      final data = await _api.get('${_root}chats/');
      if (!mounted) return;
      setState(() {
        _state = data;
        _items = listOf(data['items']);
      });
    } catch (e) {
      if (first) _say(e);
    }
  }

  void _leave() {
    _seen++;
    _running?.cancel();
    _running = null;
    _talkEnd();
    _voice.stop();
    _reading = null;
    _stopEdit();
  }

  void _fresh() {
    _leave();
    setState(() {
      _current = null;
      _title = '';
      _messages = [];
    });
  }

  Future<void> _open(int id, {bool quiet = false}) async {
    if (!quiet) {
      _leave();
      setState(() {
        _opening = true;
        _messages = [];
      });
    }
    final me = _seen;
    try {
      final c = await _api.get('${_root}chats/$id/');
      if (!mounted || me != _seen || _running != null) return;
      setState(() {
        _current = c['id'] as int;
        _title = '${c['title']}';
        _messages = [for (final m in listOf(c['messages'])) _Msg.fromJson(m)];
      });
      _toEnd(jump: true);
    } catch (e) {
      _say(e);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _change(int id, Map<String, dynamic> body) async {
    try {
      final c = await _api.post('${_root}chats/$id/', body);
      if (!mounted) return;
      if (id == _current) {
        if (c['deleted'] == true) {
          _fresh();
        } else {
          setState(() => _title = '${c['title']}');
        }
      }
      await _load();
    } catch (e) {
      _say(e);
    }
  }

  // ---------------------------------------------------------- Question
  void _toEnd({bool jump = false}) {
    _follow = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (jump) {
        _scroll.jumpTo(end);
      } else {
        _scroll.animateTo(
          end,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _ask([String? preset]) {
    final text = (preset ?? _input.text).trim();
    if (_running != null || (text.isEmpty && _files.isEmpty)) return;
    if (_talk == _Talk.off) _speech.stop();
    _send(text: text);
  }

  void _send({String text = '', bool again = false}) {
    final before = _messages;
    final files = _files;
    final edited = _editing;
    final question = again ? null : _Msg.user(text, files);
    final answer = _Msg.answering();
    final me = _seen;
    var started = false;

    var kept = [...before];
    if (again) {
      while (kept.isNotEmpty && !kept.last.mine) {
        kept.removeLast();
      }
    } else if (edited != null) {
      kept = kept.sublist(0, kept.indexOf(edited));
    }
    setState(() {
      _messages = [...kept, ?question, answer];
      if (!again) {
        _input.clear();
        _files = [];
        _editing = null;
      }
    });
    _toEnd();

    void end() {
      if (!mounted || me != _seen) return;
      setState(() {
        answer.live = false;
        _running = null;
      });
      if (_follow) _toEnd(jump: true);
      _load();
      if (_talk == _Talk.thinking) _speak(answer);
    }

    _running = _api
        .stream(
          '${_root}send/',
          {
            'text': text,
            if (_current != null) 'conversation': '$_current',
            if (again) 'again': '1',
            if (_talk != _Talk.off) 'voice': '1',
            if (edited?.id != null) 'edit': '${edited!.id}',
          },
          [for (final f in files) UploadFile('files', f.name, f.bytes)],
        )
        .listen(
          (e) {
            if (!mounted || me != _seen) return;
            setState(() {
              switch (e['t']) {
                case 'start':
                  started = true;
                  final c = e['conversation'] as Map<String, dynamic>;
                  _current = c['id'] as int;
                  _title = '${c['title']}';
                  question?.fill(e['question'] as Map<String, dynamic>);
                case 'status':
                  answer.status = '${e['d']}';
                case 'text':
                  answer.status = '';
                  answer.text += '${e['d']}';
                case 'done' || 'error':
                  final m = e['message'];
                  if (m is Map<String, dynamic>) answer.fill(m);
                  if (e['t'] == 'error') answer.error = '${e['d']}';
                  answer.live = false;
              }
            });
            if (_follow) _toEnd(jump: true);
          },
          onError: (Object e) {
            if (!mounted || me != _seen) return;
            if (started) {
              answer.error = 'Connexion coupée.';
            } else {
              // Refusée : la question revient dans le champ.
              _messages = before;
              if (!again) {
                _input.text = text;
                _files = files;
                _editing = edited;
              }
              _say(e);
            }
            end();
          },
          onDone: end,
          cancelOnError: true,
        );
  }

  void _stop() {
    final answer = _messages.last;
    final id = _current;
    final me = _seen;
    _running?.cancel();
    setState(() {
      _running = null;
      answer
        ..live = false
        ..stopped = true;
      if (answer.text.isEmpty) _messages = [..._messages]..removeLast();
    });
    // Le serveur enregistre le début de la réponse : on relit pour le retrouver.
    if (id != null) {
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (mounted && me == _seen && _running == null) _open(id, quiet: true);
      });
    }
    _load();
  }

  void _edit(_Msg m) {
    if (_running != null) return;
    setState(() {
      _editing = m;
      _files = [];
      _input.text = m.text;
    });
    _focus.requestFocus();
  }

  void _stopEdit() {
    if (_editing == null) return;
    _input.clear();
    setState(() => _editing = null);
  }

  // ---------------------------------------------------------- Fichiers, voix
  Future<void> _attach() async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (icon, label, value) in const [
                (Icons.photo_camera_rounded, 'Prendre une photo', 'camera'),
                (Icons.photo_library_rounded, 'Galerie', 'gallery'),
                (Icons.picture_as_pdf_rounded, 'PDF', 'pdf'),
              ])
                SheetChoice(icon, label, onTap: () => Navigator.pop(c, value)),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (kind == null) return;
    List<PickedAttachment> more;
    try {
      more = kind == 'pdf'
          ? await pickDocuments(extensions: const ['pdf'])
          : await pickPhotos(camera: kind == 'camera');
    } catch (_) {
      return _say("Impossible d'ouvrir les fichiers.");
    }
    if (!mounted) return;
    final max = _state['files_max'] as int? ?? 4;
    if (_files.length + more.length > max) _say('$max fichiers au maximum.');
    setState(() => _files = [..._files, ...more].take(max).toList());
  }

  // Le micro sert à la dictée et à la conversation : une seule préparation pour les deux.
  Future<bool> _micReady() async {
    final ready = await _speech.initialize(
      onStatus: (s) {
        if (!mounted) return;
        setState(() => _listening = s == 'listening' && _talk == _Talk.off);
        if (s == 'done') _heardAll();
      },
      onError: (_) {
        if (!mounted) return;
        setState(() => _listening = false);
        _heardAll();
      },
    );
    if (!ready) _say('Micro indisponible : autorisez-le dans les réglages.');
    return ready;
  }

  // ---------------------------------------------------------- Conversation à voix haute
  Future<void> _talkStart() async {
    if (_running != null) return;
    FocusScope.of(context).unfocus();
    await _voice.stop();
    if (_listening) await _speech.cancel();
    if (!await _micReady() || !mounted) return;
    _talkSos = false;
    await _hear();
  }

  Future<void> _hear() async {
    setState(() {
      _talk = _Talk.listening;
      _heard = '';
    });
    try {
      await _speech.listen(
        onResult: (r) {
          if (!mounted || _talk != _Talk.listening) return;
          setState(() => _heard = r.recognizedWords);
          if (r.finalResult) _heardAll();
        },
        listenOptions: SpeechListenOptions(
          localeId: 'fr_FR',
          pauseFor: const Duration(seconds: 3),
        ),
      );
    } catch (_) {
      _heardAll();
    }
  }

  /// Fin de l'écoute : la question part, ou le bot attend un geste s'il n'a rien entendu.
  void _heardAll() {
    if (!mounted || _talk != _Talk.listening) return;
    final text = _heard.trim();
    setState(() => _talk = text.isEmpty ? _Talk.paused : _Talk.thinking);
    if (text.isEmpty) return;
    _stopEdit();
    _files = [];
    _send(text: text);
  }

  Future<void> _speak(_Msg m) async {
    final text = BotText.spoken(m.text);
    setState(() {
      _talk = _Talk.speaking;
      _heard = text.isEmpty
          ? m.error ?? "Je n'ai pas pu répondre. Réessayez."
          : text;
      _talkSos = m.actions.any((a) => a['kind'] == 'sos');
    });
    await _voice.speak(_heard);
  }

  Future<void> _talkTap() async {
    switch (_talk) {
      case _Talk.listening:
        await _speech.stop();
      case _Talk.speaking:
        // En pause d'abord : la fin de la lecture ne doit pas relancer l'écoute deux fois.
        _talk = _Talk.paused;
        await _voice.stop();
        if (mounted) await _hear();
      case _Talk.paused:
        await _hear();
      case _Talk.off || _Talk.thinking:
        break;
    }
  }

  void _talkEnd() {
    if (_talk == _Talk.off) return;
    _talk = _Talk.off;
    _speech.cancel();
    _voice.stop();
    if (mounted) setState(() {});
  }

  Widget _talkView() => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _talkEnd();
    },
    child: ColoredBox(
      color: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: _icon(Icons.close_rounded, 'Terminer', _talkEnd),
            ),
            const Spacer(),
            Semantics(
              button: true,
              label: 'Parler ou interrompre',
              child: GestureDetector(
                onTap: _talkTap,
                child: _TalkOrb(state: _talk),
              ),
            ),
            const SizedBox(height: 28),
            Text(
              switch (_talk) {
                _Talk.listening => 'Je vous écoute',
                _Talk.thinking => 'Réfléchit',
                _Talk.speaking => 'Touchez pour interrompre',
                _Talk.paused || _Talk.off => 'Touchez pour parler',
              },
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            const SizedBox(height: 14),
            Expanded(
              flex: 2,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Text(
                  _heard,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
              ),
            ),
            if (_talkSos)
              Padding(
                padding: const EdgeInsets.all(20),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.danger,
                  ),
                  onPressed: () {
                    _talkEnd();
                    showSosSheet(context);
                  },
                  child: const Text('SOS'),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Future<void> _dictate() async {
    if (_listening) {
      await _speech.stop();
      return;
    }
    if (!await _micReady()) return;
    final before = _input.text.isEmpty ? '' : '${_input.text.trimRight()} ';
    await _speech.listen(
      onResult: (r) {
        if (mounted && _running == null) {
          _input.text = before + r.recognizedWords;
        }
      },
      listenOptions: SpeechListenOptions(localeId: 'fr_FR'),
    );
  }

  Future<void> _read(_Msg m) async {
    final same = _reading == m;
    await _voice.stop();
    if (!mounted) return;
    setState(() => _reading = same ? null : m);
    if (!same) await _voice.speak(BotText.spoken(m.text));
  }

  Future<void> _rate(_Msg m, int value) async {
    try {
      final res = await _api.post('${_root}messages/${m.id}/', {
        'rating': m.rating == value ? 0 : value,
      });
      if (mounted) setState(() => m.rating = res['rating'] as int);
    } catch (e) {
      _say(e);
    }
  }

  void _copy(_Msg m) {
    Clipboard.setData(
      ClipboardData(text: m.mine ? m.text : BotText.plain(m.text)),
    );
    _say('Copié');
  }

  /// Écran d'un bouton, selon l'espace de l'utilisateur. Un texte : onglet du médecin ou de la pharmacie.
  Object? _target(Map<String, dynamic> a) {
    final value = '${a['value']}';
    return switch ((SessionScope.read(context).user?.role, a['kind'])) {
      (UserRole.doctor, 'patient') => DossierView(
        patientId: int.tryParse(value) ?? 0,
      ),
      (UserRole.doctor, 'patients') => 'Patients',
      (UserRole.doctor, 'prescriptions') => 'Ordonnances',
      (UserRole.doctor, 'adherence') => 'Suivi',
      (UserRole.doctor, 'prescribe') => const NewPrescriptionView(),
      (UserRole.pharmacy, 'stock' || 'expiry') => 'Stock',
      (UserRole.pharmacy, 'orders') => 'Commandes',
      (UserRole.pharmacy, 'pos') => 'Caisse',
      (UserRole.patient, 'dossier') => const RecordOpen(
        'dossier',
        child: DossierView(standalone: true),
      ),
      (UserRole.patient, 'prescriptions') => const PrescriptionsView(),
      (UserRole.patient, 'pharma') => AppPage(
        title: 'Chercher',
        body: PharmaView(query: ValueNotifier(value)),
      ),
      (UserRole.patient, 'find') => const RecordOpen(
        'find',
        child: FindView(standalone: true),
      ),
      (UserRole.patient, 'messages') => const RecordOpen(
        'messages',
        child: MessagesView(),
      ),
      (UserRole.patient, 'orders') => const OrdersView(),
      _ => null,
    };
  }

  void _go(Map<String, dynamic> a) {
    if (a['kind'] == 'sos') {
      showSosSheet(context);
      return;
    }
    switch (_target(a)) {
      case final String tab:
        Navigator.of(context).pop(tab);
      case final Widget page:
        Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => page));
    }
  }

  // ---------------------------------------------------------- Réglages
  Future<void> _options() async {
    var ai = _state['use_ai'] != false;
    var record = _state['use_record'] != false;
    final texts = _state['record'] as Map<String, dynamic>;
    final save = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Réglages'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text("Réponses de l'IA"),
                subtitle: const Text('Claude, de la société Anthropic'),
                value: ai,
                onChanged: (v) => set(() => ai = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${texts['label']}'),
                subtitle: Text('${texts['hint']}'),
                value: record,
                onChanged: (v) => set(() => record = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (save != true) return;
    try {
      await _api.post('${_root}chats/', {'use_ai': ai, 'use_record': record});
      await _load();
    } catch (e) {
      _say(e);
    }
  }

  // ---------------------------------------------------------- Affichage
  @override
  Widget build(BuildContext context) {
    final name = '${_state['name'] ?? ''}';
    final page = Scaffold(
      key: _scaffold,
      backgroundColor: Colors.white,
      drawer: _Conversations(
        items: _items,
        current: _current,
        api: _api,
        onNew: _fresh,
        onOpen: _open,
        onChange: _change,
      ),
      onDrawerChanged: (open) {
        if (open) FocusScope.of(context).unfocus();
      },
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
                children: [
                  _icon(
                    Icons.arrow_back_rounded,
                    'Retour',
                    () => Navigator.of(context).maybePop(),
                  ),
                  _icon(
                    Icons.menu_rounded,
                    'Conversations',
                    () => _scaffold.currentState?.openDrawer(),
                  ),
                  Expanded(
                    child: Text(
                      _title.isEmpty ? 'Aphya Bot' : _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (_state['ai'] == true)
                    _icon(Icons.tune_rounded, 'Réglages', _options),
                  _icon(
                    Icons.edit_square,
                    'Nouvelle conversation',
                    _messages.isEmpty ? null : _fresh,
                  ),
                ],
              ),
            ),
            Expanded(
              child: _opening
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty
                  ? _hello(name)
                  : Stack(
                      children: [
                        SelectionArea(
                          child: PageList(
                            controller: _scroll,
                            top: 12,
                            bottom: 16,
                            children: [
                              for (final m in _messages)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 18),
                                  child: m.mine ? _mine(m) : _answer(m),
                                ),
                            ],
                          ),
                        ),
                        if (!_follow)
                          Positioned(
                            bottom: 8,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: FloatingActionButton.small(
                                heroTag: null,
                                tooltip: 'Aller en bas',
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.textPrimary,
                                elevation: 2,
                                shape: const CircleBorder(),
                                onPressed: _toEnd,
                                child: const Icon(Icons.arrow_downward_rounded),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            PageBody(child: _composer()),
          ],
        ),
      ),
    );
    return Stack(
      children: [
        page,
        if (_talk != _Talk.off)
          Positioned.fill(child: Material(child: _talkView())),
      ],
    );
  }

  Widget _icon(
    IconData icon,
    String tip,
    VoidCallback? onPressed, {
    Color? color,
    double size = 23,
  }) => IconButton(
    icon: Icon(icon, size: size),
    tooltip: tip,
    color: color ?? AppColors.textPrimary,
    onPressed: onPressed,
  );

  Widget _hello(String name) => Column(
    children: [
      Expanded(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              children: [
                const BotMark(size: 68),
                const SizedBox(height: 16),
                Text(
                  name.isEmpty ? 'Bonjour' : 'Bonjour, $name',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppTheme.titleFont,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final idea in listOf(_state['ideas']))
              ActionChip(
                avatar: Icon(
                  _ideaIcons[idea['icon']] ?? Icons.chat_bubble_outline_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
                label: Text('${idea['label']}'),
                backgroundColor: Colors.white,
                shape: const StadiumBorder(
                  side: BorderSide(color: AppColors.border),
                ),
                onPressed: () {
                  final text = '${idea['text']}';
                  if (idea['fill'] != true) {
                    _ask(text);
                    return;
                  }
                  // Question à compléter : nom du patient ou du produit.
                  _input.value = TextEditingValue(
                    text: text,
                    selection: TextSelection.collapsed(offset: text.length),
                  );
                  _focus.requestFocus();
                },
              ),
          ],
        ),
      ),
    ],
  );

  Widget _mine(_Msg m) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      if (m.files.isNotEmpty || m.sent.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 6,
            runSpacing: 6,
            children: [
              if (m.sent.isNotEmpty)
                for (final f in m.sent)
                  f.isPdf
                      ? _pdf(f.name)
                      : _photo(Image.memory(f.bytes, fit: BoxFit.cover))
              else
                for (final f in m.files)
                  f['image'] == true
                      ? _photo(
                          Image.network(
                            ApiConfig.uri(
                              '${_root}files/${f['id']}/',
                            ).toString(),
                            headers: _api.imageHeaders,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_outlined),
                          ),
                        )
                      : _pdf('${f['name']}'),
            ],
          ),
        ),
      if (m.text.isNotEmpty)
        Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .8,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            m.text,
            style: const TextStyle(fontSize: 15.5, height: 1.4),
          ),
        ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (m.text.isNotEmpty)
            _small(Icons.copy_rounded, 'Copier', () => _copy(m)),
          if (m.id != null)
            _small(Icons.edit_outlined, 'Modifier', () => _edit(m)),
        ],
      ),
    ],
  );

  Widget _photo(Widget image) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: SizedBox(width: 150, height: 150, child: image),
  );

  Widget _pdf(String name) => Container(
    constraints: const BoxConstraints(maxWidth: 210),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.picture_as_pdf_rounded, color: AppColors.danger),
        const SizedBox(width: 8),
        Flexible(
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    ),
  );

  Widget _small(
    IconData icon,
    String tip,
    VoidCallback? onPressed, {
    bool on = false,
  }) => IconButton(
    icon: Icon(icon, size: 18),
    tooltip: tip,
    visualDensity: VisualDensity.compact,
    color: on ? AppColors.primary : AppColors.textSecondary,
    onPressed: onPressed,
  );

  Widget _answer(_Msg m) {
    final last = identical(m, _messages.last);
    Widget pill(String label, VoidCallback onTap, {bool sos = false}) =>
        ActionChip(
          label: Text(label, overflow: TextOverflow.ellipsis),
          labelStyle: TextStyle(
            fontWeight: FontWeight.w600,
            color: sos ? Colors.white : AppColors.textPrimary,
          ),
          backgroundColor: sos ? AppColors.danger : Colors.white,
          shape: StadiumBorder(
            side: BorderSide(color: sos ? AppColors.danger : AppColors.border),
          ),
          onPressed: onTap,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (m.text.isNotEmpty) BotText(m.text),
        if (m.live && m.status.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text(
                  m.status,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        if (m.error != null) ...[
          const SizedBox(height: 6),
          Text(m.error!, style: const TextStyle(color: AppColors.danger)),
          if (last) pill('Réessayer', () => _send(again: true)),
        ] else if (m.stopped)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Réponse interrompue',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ),
        if (m.sources.isNotEmpty || m.actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              children: [
                for (final s in m.sources)
                  pill('${s['label']}', () => openLink('${s['url']}')),
                for (final a in m.actions)
                  if (a['kind'] == 'sos' || _target(a) != null)
                    pill(
                      '${a['label']}',
                      () => _go(a),
                      sos: a['kind'] == 'sos',
                    ),
              ],
            ),
          ),
        if (!m.live && m.id != null)
          Transform.translate(
            offset: const Offset(-10, 0),
            child: Row(
              children: [
                _small(Icons.copy_rounded, 'Copier', () => _copy(m)),
                _small(
                  m.rating == 1 ? Icons.thumb_up : Icons.thumb_up_outlined,
                  'Utile',
                  () => _rate(m, 1),
                  on: m.rating == 1,
                ),
                _small(
                  m.rating == -1 ? Icons.thumb_down : Icons.thumb_down_outlined,
                  'Pas utile',
                  () => _rate(m, -1),
                  on: m.rating == -1,
                ),
                _small(
                  _reading == m
                      ? Icons.stop_circle_outlined
                      : Icons.volume_up_outlined,
                  _reading == m ? 'Arrêter la lecture' : 'Écouter',
                  () => _read(m),
                  on: _reading == m,
                ),
                if (last && _running == null)
                  _small(
                    Icons.refresh_rounded,
                    'Refaire',
                    () => _send(again: true),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _composer() {
    final busy = _running != null;
    final ready = _input.text.trim().isNotEmpty || _files.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_editing != null)
                  Row(
                    children: [
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Modifier la question',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                      _small(Icons.close_rounded, 'Annuler', _stopEdit),
                    ],
                  ),
                if (_files.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final f in _files)
                          InputChip(
                            avatar: f.isPdf
                                ? const Icon(Icons.picture_as_pdf_rounded)
                                : CircleAvatar(
                                    backgroundImage: MemoryImage(f.bytes),
                                  ),
                            label: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 130),
                              child: Text(
                                f.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            deleteButtonTooltipMessage: 'Retirer',
                            onDeleted: () =>
                                setState(() => _files = [..._files]..remove(f)),
                          ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _input,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Votre question',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.fromLTRB(12, 10, 12, 4),
                  ),
                ),
                Row(
                  children: [
                    if (_ai && _editing == null)
                      _icon(
                        Icons.add_rounded,
                        'Joindre une photo ou un PDF',
                        _attach,
                      ),
                    const Spacer(),
                    _icon(
                      _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                      _listening ? 'Arrêter la dictée' : 'Dicter',
                      _dictate,
                      color: _listening ? AppColors.danger : null,
                    ),
                    _icon(
                      Icons.headset_mic_outlined,
                      'Parler avec Aphya Bot',
                      busy ? null : _talkStart,
                    ),
                    IconButton.filled(
                      tooltip: busy ? 'Arrêter' : 'Envoyer',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: const Color(0xFFCBD5E1),
                        disabledForegroundColor: Colors.white,
                      ),
                      onPressed: busy ? _stop : (ready ? _ask : null),
                      icon: Icon(
                        busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '${_state['care'] ?? ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Rond du bot pendant la conversation : bleu et animé quand il écoute, il bat quand il parle.
class _TalkOrb extends StatefulWidget {
  const _TalkOrb({required this.state});

  final _Talk state;

  @override
  State<_TalkOrb> createState() => _TalkOrbState();
}

class _TalkOrbState extends State<_TalkOrb>
    with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listening = widget.state == _Talk.listening;
    final still =
        widget.state == _Talk.paused || MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _beat,
      builder: (context, child) {
        final v = still ? 0.0 : _beat.value;
        return Container(
          width: 210,
          height: 210,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.primary.withValues(
              alpha: listening ? 0.06 + v * 0.12 : 0,
            ),
          ),
          child: Opacity(
            opacity: widget.state == _Talk.thinking ? 1 - v * 0.45 : 1,
            child: Transform.scale(
              scale: widget.state == _Talk.speaking ? 1 + v * 0.07 : 1,
              child: child,
            ),
          ),
        );
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 150,
        height: 150,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: listening ? AppColors.primary : AppColors.ink,
        ),
        child: const Icon(
          Icons.smart_toy_rounded,
          size: 72,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Volet de gauche : nouvelle conversation, recherche et conversations.
class _Conversations extends StatefulWidget {
  const _Conversations({
    required this.items,
    required this.current,
    required this.api,
    required this.onNew,
    required this.onOpen,
    required this.onChange,
  });

  final List<Map<String, dynamic>> items;
  final int? current;
  final ApiClient api;
  final VoidCallback onNew;
  final ValueChanged<int> onOpen;
  final Future<void> Function(int id, Map<String, dynamic> body) onChange;

  @override
  State<_Conversations> createState() => _ConversationsState();
}

class _ConversationsState extends State<_Conversations> {
  Timer? _typing;
  String _query = '';
  List<Map<String, dynamic>>? _found;

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  void _search(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300), () async {
      _query = text.trim();
      if (_query.isEmpty) return setState(() => _found = null);
      final asked = _query;
      try {
        final data = await widget.api.get('bot/chats/', query: {'q': asked});
        if (mounted && asked == _query) {
          setState(() => _found = listOf(data['items']));
        }
      } catch (e) {
        if (mounted) showMessage(context, '$e');
      }
    });
  }

  Future<void> _options(Map<String, dynamic> c) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (s) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SheetChoice(
                Icons.push_pin_outlined,
                c['pinned'] == true ? 'Détacher' : 'Épingler',
                onTap: () => Navigator.pop(s, 'pin'),
              ),
              SheetChoice(
                Icons.edit_outlined,
                'Renommer',
                onTap: () => Navigator.pop(s, 'rename'),
              ),
              SheetChoice(
                Icons.delete_outline_rounded,
                'Supprimer',
                color: AppColors.danger,
                onTap: () => Navigator.pop(s, 'delete'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final body = <String, dynamic>{'action': choice};
    if (choice != 'pin') {
      var title = '${c['title']}';
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(
            choice == 'rename' ? 'Renommer' : 'Supprimer cette conversation ?',
          ),
          content: choice == 'rename'
              ? TextFormField(
                  initialValue: title,
                  autofocus: true,
                  maxLength: 60,
                  onChanged: (v) => title = v,
                )
              : Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: Text(
                choice == 'rename' ? 'Enregistrer' : 'Supprimer',
                style: TextStyle(
                  color: choice == 'delete' ? AppColors.danger : null,
                ),
              ),
            ),
          ],
        ),
      );
      if (ok != true) return;
      if (choice == 'rename') body['title'] = title;
    }
    await widget.onChange(c['id'] as int, body);
    if (mounted && _found != null) _search(_query);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _found ?? widget.items;
    return Drawer(
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: ListTile(
                tileColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: const Icon(
                  Icons.edit_square,
                  color: AppColors.primary,
                ),
                title: const Text(
                  'Nouvelle conversation',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () {
                  Navigator.pop(context);
                  widget.onNew();
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                onChanged: _search,
                decoration: const InputDecoration(
                  hintText: 'Rechercher',
                  prefixIcon: Icon(Icons.search_rounded),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
            Expanded(
              child: rows.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _found == null
                            ? 'Aucune conversation'
                            : 'Aucun résultat',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        for (final c in rows)
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.only(left: 16),
                            selected: c['id'] == widget.current,
                            selectedTileColor: Colors.white,
                            selectedColor: AppColors.textPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            title: Row(
                              children: [
                                if (c['pinned'] == true)
                                  const Padding(
                                    padding: EdgeInsets.only(right: 6),
                                    child: Icon(
                                      Icons.push_pin_rounded,
                                      size: 14,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    '${c['title']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 15),
                                  ),
                                ),
                              ],
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.more_horiz_rounded),
                              tooltip: 'Options',
                              onPressed: () => _options(c),
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              widget.onOpen(c['id'] as int);
                            },
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
