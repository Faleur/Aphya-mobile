import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/session.dart';
import '../../components/pro_shell.dart';
import '../../components/ui.dart';
import '../../models/user_role.dart';
import '../../utils/app_colors.dart';
import 'care_link_views.dart';
import 'chat_common.dart';
import 'chat_view.dart';

/// Discussions : patient ↔ ses médecins (ordonnance ou suivi ajouté), et inversement.
/// Même API et mêmes fonctions que la messagerie du site.
class MessagesView extends StatefulWidget {
  const MessagesView({super.key, this.embedded = false});

  /// Dans un onglet (pas d'AppBar propre).
  final bool embedded;

  @override
  State<MessagesView> createState() => _MessagesViewState();
}

class _MessagesViewState extends State<MessagesView> {
  final _loader = GlobalKey<ApiLoaderState>();
  final _search = TextEditingController();
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _loader.currentState?.reload(),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final doctor = session.user?.role == UserRole.doctor;
    final title = doctor ? 'Mes patients' : 'Mes médecins';
    final body = ApiLoader(
      key: _loader,
      load: () => session.api.get('messages/'),
      builder: (context, data, reload) {
        final q = _search.text.trim().toLowerCase();
        final items = listOf(data['items'])
            .where((c) => (c['name'] as String).toLowerCase().contains(q))
            .toList();
        return ListView(
          padding: EdgeInsets.fromLTRB(0, widget.embedded ? 0 : 4, 0, 32),
          children: [
            if (widget.embedded)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TabHeader(title, eyebrow: 'Messagerie', padded: false),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: sheetInput(
                  'Rechercher',
                ).copyWith(prefixIcon: const Icon(Icons.search_rounded)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: OutlinedButton.icon(
                onPressed: () async {
                  if (doctor) {
                    if (await addPatientDialog(context)) reload();
                  } else {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DoctorsDirectoryView(),
                      ),
                    );
                    reload();
                  }
                },
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 19),
                label: Text(doctor ? 'Ajouter' : 'Mes médecins'),
              ),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: EmptyState(
                  icon: doctor
                      ? Icons.people_outline_rounded
                      : Icons.medical_services_outlined,
                  title: q.isNotEmpty ? 'Aucun résultat' : 'Aucune discussion',
                  message: q.isNotEmpty
                      ? null
                      : doctor
                      ? 'Ajoutez un patient avec son téléphone complet ou son N° de dossier pour lui écrire.'
                      : 'Ajoutez votre médecin pour lui écrire, ou donnez-lui votre téléphone : il pourra vous ajouter.',
                ),
              )
            else
              for (final c in items)
                _ContactTile(
                  c: c,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ChatView(
                          contactId: c['id'] as int,
                          name: c['name'] as String,
                        ),
                      ),
                    );
                    reload();
                  },
                ),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 18, 24, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: AppColors.textHint,
                  ),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Vos messages et fichiers sont chiffrés sur nos serveurs.',
                      style: TextStyle(fontSize: 12, color: AppColors.textHint),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
    if (widget.embedded) return SafeArea(child: body);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: body,
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({required this.c, required this.onTap});

  final Map<String, dynamic> c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = (c['unread'] ?? 0) as int;
    final last = (c['last'] ?? '') as String;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          children: [
            PersonAvatar(c, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c['name'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      Text(
                        (c['date'] ?? '') as String,
                        style: TextStyle(
                          fontSize: 12,
                          color: unread > 0
                              ? AppColors.primary
                              : AppColors.textHint,
                          fontWeight: unread > 0 ? FontWeight.w700 : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (c['last_mine'] == true) ...[
                        Icon(
                          Icons.done_all_rounded,
                          size: 16,
                          color: c['last_read'] == true
                              ? AppColors.primary
                              : AppColors.textHint,
                        ),
                        const SizedBox(width: 3),
                      ],
                      Expanded(
                        child: Text(
                          last.isEmpty ? (c['subtitle'] ?? '') as String : last,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (c['muted'] == true)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.notifications_off_outlined,
                            size: 16,
                            color: AppColors.textHint,
                          ),
                        ),
                      if (unread > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '$unread',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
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
