import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../api/api_config.dart';
import '../../api/session.dart';
import '../../components/auth_widgets.dart';
import '../../utils/app_colors.dart';
import 'code_view.dart';
import 'register_view.dart';

class LoginView extends StatefulWidget {
  const LoginView({super.key, this.adding = false, this.identifier = ''});

  /// Ajout d'un autre compte : celui déjà ouvert reste connecté.
  final bool adding;

  /// Identifiant déjà connu (compte à rouvrir).
  final String identifier;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _formKey = GlobalKey<FormState>();
  late final _identifier = TextEditingController(text: widget.identifier);
  final _phone = PhoneController();
  final _password = TextEditingController();

  late bool _useEmail = widget.identifier.isNotEmpty;
  bool _busy = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) => (value ?? '').trim().isEmpty
      ? "Entrez votre e-mail ou nom d'utilisateur"
      : null;

  String? _validatePassword(String? value) =>
      (value == null || value.isEmpty) ? 'Entrez votre mot de passe' : null;

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final identifier = _useEmail
        ? _identifier.text.trim()
        : _phone.international;
    final navigator = Navigator.of(context);
    try {
      // En cas de succès, l'accueil remplace cet écran (voir _Gate dans main.dart).
      final step = await SessionScope.read(
        context,
      ).login(identifier: identifier, password: _password.text);
      if (step == null && widget.adding) {
        navigator.popUntil((r) => r.isFirst);
      } else if (step != null && mounted) {
        _password.clear();
        await Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => CodeView(step: step)));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openSite(String path) => launchUrl(
    Uri.parse('${ApiConfig.baseUrl}$path'),
    mode: LaunchMode.inAppBrowserView,
  );

  void _toggleIdentifier() => setState(() {
    _useEmail = !_useEmail;
    _identifier.clear();
    _phone.clear();
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: widget.adding ? 'Ajouter un compte' : 'Connexion',
      subtitle: widget.adding
          ? 'Votre compte actuel reste ouvert.'
          : 'Heureux de vous revoir.',
      showBack: widget.adding,
      children: [
        Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FieldLabel(
                  _useEmail
                      ? "E-mail ou nom d'utilisateur"
                      : 'Numéro de téléphone',
                  action: _useEmail
                      ? 'Utiliser mon téléphone'
                      : 'Utiliser mon e-mail',
                  onAction: _toggleIdentifier,
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: _useEmail
                      ? TextFormField(
                          key: const ValueKey('email'),
                          controller: _identifier,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [
                            AutofillHints.email,
                            AutofillHints.username,
                          ],
                          validator: _validateEmail,
                          style: const TextStyle(fontSize: 16),
                          decoration: const InputDecoration(
                            hintText: 'nom@exemple.cd',
                            prefixIcon: Icon(
                              Icons.alternate_email_rounded,
                              size: 20,
                            ),
                          ),
                        )
                      : PhoneField(
                          key: const ValueKey('phone'),
                          controller: _phone,
                        ),
                ),
                const SizedBox(height: 18),
                const FieldLabel('Mot de passe'),
                PasswordField(
                  controller: _password,
                  validator: _validatePassword,
                  onSubmitted: (_) => _submit(),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: TextButton(
                      onPressed: () => _openSite('/password-reset/'),
                      child: const Text('Mot de passe oublié ?'),
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  child: _error == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: NoticeBox(_error!),
                        ),
                ),
                const SizedBox(height: 20),
                BusyButton(
                  label: 'Se connecter',
                  busy: _busy,
                  onPressed: _submit,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Pas encore de compte ? ',
              style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
            ),
            TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const RegisterView())),
              style: TextButton.styleFrom(
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: const Text('Créer un compte'),
            ),
          ],
        ),
      ],
    );
  }
}
