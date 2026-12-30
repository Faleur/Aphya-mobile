import 'package:flutter/material.dart';

import '../../components/logout_dialog.dart';

import '../../api/api_config.dart';
import '../../api/session.dart';
import '../../components/menu_list.dart';
import '../../components/page.dart';
import '../../models/app_user.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_theme.dart';
import '../core/dossier_view.dart';
import '../find/find_view.dart';
import '../main_shell.dart';
import '../messages/messages_view.dart';
import '../prescriptions/prescriptions_view.dart';
import '../profile/notifications_view.dart';
import '../profile/profile_view.dart';
import '../accounts/accounts_view.dart';
import 'devices_view.dart';
import 'help_view.dart';
import 'invite_view.dart';

/// Onglet « Moi » : carte d'identité, raccourcis, compte et déconnexion.
class MeView extends StatelessWidget {
  const MeView({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user;
    if (user == null) return const SizedBox.shrink();
    void push(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    return PageList(
      top: 0,
      bottom: 96,
      children: [
        _ProfileCard(user: user),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _Quick(
                icon: Icons.folder_shared_rounded,
                label: 'Mon dossier',
                onTap: () => push(
                  const RecordOpen(
                    'dossier',
                    child: DossierView(standalone: true),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Quick(
                icon: Icons.description_rounded,
                label: 'Ordonnances',
                onTap: () => push(const PrescriptionsView()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Quick(
                icon: Icons.shopping_bag_rounded,
                label: 'Commandes',
                onTap: () => MainShell.requestTab(3),
              ),
            ),
          ],
        ),
        MenuGroup(
          title: 'Raccourcis',
          items: [
            MenuItem(
              Icons.notifications_rounded,
              'Notifications',
              onTap: () => push(const NotificationsView()),
            ),
            MenuItem(
              Icons.medical_services_rounded,
              'Mes médecins',
              subtitle: 'Discussions, appels, rendez-vous',
              color: AppColors.success,
              onTap: () =>
                  push(const RecordOpen('messages', child: MessagesView())),
            ),
            MenuItem(
              Icons.near_me_rounded,
              'Aphya Find',
              subtitle: 'Médecins et pharmacies proches',
              onTap: () => push(
                const RecordOpen('find', child: FindView(standalone: true)),
              ),
            ),
          ],
        ),
        MenuGroup(
          title: 'Mon compte',
          items: [
            MenuItem(
              Icons.switch_account_rounded,
              'Se connecter à un autre compte',
              subtitle: 'Mon enfant ou un proche',
              onTap: () => push(const AccountsView()),
            ),
            if (user.email.isNotEmpty)
              MenuItem(
                Icons.mail_outline_rounded,
                'E-mail',
                subtitle: user.email,
                color: AppColors.textSecondary,
                trailing: const SizedBox.shrink(),
              ),
            MenuItem(
              Icons.manage_accounts_rounded,
              'Modifier mon profil',
              subtitle: 'Identité, contact, santé, photo',
              onTap: () => push(const ProfileView()),
            ),
            MenuItem(
              Icons.devices_rounded,
              'Appareils connectés',
              subtitle: 'Téléphones et navigateurs, déconnexion à distance',
              onTap: () => push(const DevicesView()),
            ),
          ],
        ),
        MenuGroup(
          title: 'Aide',
          items: [
            MenuItem(
              Icons.help_outline_rounded,
              'Aide et commentaires',
              subtitle: 'Questions, assistance, votre avis',
              color: AppColors.warning,
              onTap: () => push(const HelpView()),
            ),
            MenuItem(
              Icons.person_add_alt_1_rounded,
              'Inviter un contact',
              subtitle: 'WhatsApp, SMS, e-mail',
              color: AppColors.success,
              onTap: () => push(const InviteView()),
            ),
          ],
        ),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          onPressed: () => confirmLogout(context),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: Color(0xFFFECACA)),
            backgroundColor: AppColors.surface,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: const Icon(Icons.logout_rounded, size: 20),
          label: const Text(
            'Se déconnecter',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 16),
        const Center(
          child: Text(
            'APHYA · Sauver du temps, sauver des vies',
            style: TextStyle(color: AppColors.textHint, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

/// Carte d'identité bleue : photo ou initiales, nom, rôle, téléphone, groupe.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.user});

  final AppUser user;

  String? get _photoUrl {
    final p = user.photo.trim();
    if (p.isEmpty) return null;
    return p.startsWith('http')
        ? p
        : '${ApiConfig.baseUrl}${p.startsWith('/') ? '' : '/'}$p';
  }

  @override
  Widget build(BuildContext context) {
    final initials = Text(
      user.initials,
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontSize: 28,
      ),
    );
    final photo = _photoUrl;
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            alignment: Alignment.center,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.18),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.65),
                width: 3,
              ),
            ),
            child: photo == null
                ? initials
                : Image.network(
                    photo,
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => initials,
                  ),
          ),
          const SizedBox(height: 12),
          Text(
            user.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppTheme.titleFont,
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _Chip(Icons.verified_user_rounded, user.role.label),
              if (user.phone.isNotEmpty) _Chip(Icons.phone_rounded, user.phone),
              if (user.bloodType.isNotEmpty)
                _Chip(Icons.bloodtype_rounded, user.bloodType),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: Colors.white),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
          ),
        ),
      ],
    ),
  );
}

class _Quick extends StatelessWidget {
  const _Quick({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: AppColors.border),
    ),
    child: InkWell(
      customBorder: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Column(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: AppColors.primary, size: 22),
            ),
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
  );
}
