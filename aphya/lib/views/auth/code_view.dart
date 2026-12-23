import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api_client.dart';
import '../../api/session.dart';
import '../../components/auth_widgets.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../../utils/altgr_input.dart';

/// Deuxième étape de connexion : code reçu par e-mail
/// (vérification de l'adresse du patient ou connexion en deux étapes).
class CodeView extends StatefulWidget {
  const CodeView({super.key, required this.step});

  final LoginStep step;

  @override
  State<CodeView> createState() => _CodeViewState();
}

class _CodeViewState extends State<CodeView> {
  static const _length = 6;

  final _code = TextEditingController();
  final _focus = FocusNode();
  late LoginStep _step = widget.step;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _code.addListener(() {
      setState(() {});
      // Validation automatique dès le 6e chiffre.
      if (_code.text.length == _length && !_busy) _submit();
    });
  }

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_code.text.length != _length) {
      setState(() => _error = 'Le code contient 6 chiffres.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      final next = await SessionScope.read(
        context,
      ).verifyCode(_step, _code.text);
      if (next == null) {
        navigator.popUntil((r) => r.isFirst);
      } else {
        _code.clear();
        setState(() {
          _step = next;
          _info = next.message;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      final msg = await SessionScope.read(context).resendCode(_step);
      setState(() {
        _info = msg;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: _step.title,
      subtitle: _info ?? _step.message,
      showBack: true,
      header: const _MailHeader(),
      children: [
        _CodeBoxes(
          controller: _code,
          focus: _focus,
          length: _length,
          error: _error != null,
          onSubmitted: _submit,
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: NoticeBox(_error!),
                ),
        ),
        const SizedBox(height: 22),
        BusyButton(label: 'Valider', busy: _busy, onPressed: _submit),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Rien reçu ? ',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            TextButton(
              onPressed: _resend,
              child: const Text('Renvoyer un code'),
            ),
          ],
        ),
      ],
    );
  }
}

class _MailHeader extends StatelessWidget {
  const _MailHeader();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: const Icon(
        Icons.mark_email_read_rounded,
        color: Colors.white,
        size: 36,
      ),
    ),
  );
}

/// Six cases pour le code ; un vrai champ invisible reçoit la saisie
/// (collage et remplissage automatique compris).
class _CodeBoxes extends StatelessWidget {
  const _CodeBoxes({
    required this.controller,
    required this.focus,
    required this.length,
    required this.error,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final int length;
  final bool error;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final text = controller.text;
    return GestureDetector(
      onTap: focus.requestFocus,
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: focus,
            builder: (context, _) => Row(
              children: [
                for (var i = 0; i < length; i++) ...[
                  if (i > 0) SizedBox(width: i == length ~/ 2 ? 14 : 8),
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      height: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i < text.length
                            ? AppColors.primarySoft
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: error
                              ? AppColors.danger
                              : focus.hasFocus &&
                                    i == text.length.clamp(0, length - 1)
                              ? AppColors.primary
                              : AppColors.border,
                          width: focus.hasFocus && i == text.length ? 1.8 : 1,
                        ),
                      ),
                      child: Text(
                        i < text.length ? text[i] : '',
                        style: const TextStyle(
                          fontFamily: AppTheme.titleFont,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              // Invisible mais présent pour le navigateur et les lecteurs
              // d'écran : le champ reçoit le focus, Ctrl+V et « Coller ».
              alwaysIncludeSemantics: true,
              child: TextField(
                key: const ValueKey('code'),
                controller: controller,
                focusNode: focus,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: length,
                showCursor: false,
                // Laissé actif : Ctrl+V / Ctrl+C / Ctrl+X et « Coller » marchent.
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  const AsciiDigitsFormatter(),
                  FilteringTextInputFormatter.digitsOnly,
                ],
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
                onSubmitted: (_) => onSubmitted(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
