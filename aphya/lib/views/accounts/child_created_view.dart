import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../components/page.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import '../auth/login_view.dart';
import 'parent_code.dart';

/// Fin de l'inscription d'un enfant : le code parent n'est affiché qu'ici.
class ChildCreatedView extends StatelessWidget {
  const ChildCreatedView({super.key, required this.data});

  /// Réponse de `register/` : `child`, `parent_code`, `username`, `linked`.
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final name = '${(data['child'] as Map)['first_name']}';
    final id = (data['child'] as Map)['id'] as int;
    final linked = data['linked'] == true;
    void home() => Navigator.of(context).popUntil((r) => r.isFirst);
    return AppPage(
      title: 'Le compte de $name est créé',
      body: PageList(
        children: [
          ParentCodeCard('${data['parent_code']}'),
          const SizedBox(height: 14),
          const Text(
            'Notez-le maintenant : il ne sera plus affiché.',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            linked
                ? '$name est déjà dans votre liste de comptes. Le code servira '
                      'à ouvrir son compte depuis un autre, par exemple celui '
                      'de l’autre parent.'
                : 'Connectez-vous à votre propre compte, touchez « Se connecter '
                      'à un autre compte », puis saisissez ce code pour ouvrir '
                      'le compte de $name.',
            style: const TextStyle(height: 1.4),
          ),
          const SizedBox(height: 20),
          if (linked) ...[
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () async {
                try {
                  await session.switchProfile(id);
                  home();
                } on Exception catch (e) {
                  if (context.mounted) showMessage(context, '$e');
                }
              },
              child: Text('Ouvrir le compte de $name'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: home,
              child: const Text('Rester sur mon compte'),
            ),
          ] else
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () {
                home();
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const LoginView()));
              },
              child: const Text('Me connecter à mon compte'),
            ),
          const SizedBox(height: 18),
          Text(
            'Code perdu ? Le nom d’utilisateur ${data['username']} et le mot '
            'de passe choisi ouvrent aussi ce compte, où vous pourrez créer un '
            'nouveau code.',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
