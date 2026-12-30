import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../api/api_client.dart';
import '../../components/ui.dart';
import '../../utils/app_colors.dart';
import 'chat_common.dart';

/// Fichier choisi, prêt à être envoyé.
class PickedAttachment {
  const PickedAttachment(this.name, this.bytes);

  final String name;
  final Uint8List bytes;

  bool get isPdf => name.toLowerCase().endsWith('.pdf');
}

const maxAttachments = 10;
const _photoMax = 8 * 1024 * 1024;
const _documentMax = 15 * 1024 * 1024;
const documentExtensions = [
  'pdf',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'txt',
  'jpg',
  'jpeg',
  'png',
];

/// Photos (caméra ou galerie), dans l'application.
Future<List<PickedAttachment>> pickPhotos({required bool camera}) async {
  final picker = ImagePicker();
  final files = camera
      ? [
          ?await picker.pickImage(
            source: ImageSource.camera,
            maxWidth: 2200,
            imageQuality: 85,
          ),
        ]
      : await picker.pickMultiImage(
          maxWidth: 2200,
          imageQuality: 85,
          limit: maxAttachments,
        );
  final out = <PickedAttachment>[];
  for (final x in files) {
    var name = x.name;
    if (!RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false).hasMatch(name)) {
      name = '$name.jpg';
    }
    out.add(PickedAttachment(name, await x.readAsBytes()));
  }
  return out;
}

Future<List<PickedAttachment>> pickDocuments({
  List<String> extensions = documentExtensions,
}) async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: extensions,
  );
  final out = <PickedAttachment>[];
  for (final f in files) {
    out.add(PickedAttachment(f.name, await f.xFile.readAsBytes()));
  }
  return out;
}

/// Aperçu avant l'envoi, sans quitter l'application : retirer un fichier,
/// en ajouter d'autres, écrire une légende, puis Envoyer ou Annuler.
class AttachmentComposer extends StatefulWidget {
  const AttachmentComposer({
    super.key,
    required this.kind,
    required this.initial,
    required this.recipient,
    required this.send,
  });

  /// 'photo' ou 'document'.
  final String kind;
  final List<PickedAttachment> initial;
  final String recipient;

  /// Envoie un fichier (la légende accompagne le premier).
  final Future<void> Function(PickedAttachment file, String caption) send;

  @override
  State<AttachmentComposer> createState() => _AttachmentComposerState();
}

class _AttachmentComposerState extends State<AttachmentComposer> {
  late final List<PickedAttachment> _files = [...widget.initial];
  final _caption = TextEditingController();
  int _sent = 0;
  bool _sending = false;
  String? _error;

  bool get _photo => widget.kind == 'photo';
  int get _limit => _photo ? _photoMax : _documentMax;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    List<PickedAttachment> more = const [];
    try {
      if (_photo) {
        final camera = await showModalBottomSheet<bool>(
          context: context,
          showDragHandle: true,
          backgroundColor: Colors.white,
          builder: (c) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SheetChoice(
                  Icons.photo_camera_rounded,
                  'Prendre une photo',
                  onTap: () => Navigator.pop(c, true),
                ),
                SheetChoice(
                  Icons.photo_library_rounded,
                  'Choisir dans la galerie',
                  onTap: () => Navigator.pop(c, false),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
        if (camera == null) return;
        more = await pickPhotos(camera: camera);
      } else {
        more = await pickDocuments();
      }
    } catch (_) {
      if (mounted) showMessage(context, "Impossible d'ouvrir les fichiers.");
      return;
    }
    if (!mounted || more.isEmpty) return;
    final room = maxAttachments - _files.length;
    setState(() => _files.addAll(more.take(room)));
    if (more.length > room) {
      showMessage(context, '$maxAttachments fichiers au maximum par envoi.');
    }
  }

  Future<void> _send() async {
    final heavy = _files.where((f) => f.bytes.length > _limit).toList();
    if (heavy.isNotEmpty) {
      setState(
        () => _error =
            '« ${heavy.first.name} » est trop lourd (${fileSize(heavy.first.bytes.length)}). '
            'Retirez-le pour continuer.',
      );
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      while (_sent < _files.length) {
        await widget.send(
          _files[_sent],
          _sent == 0 ? _caption.text.trim() : '',
        );
        if (mounted) setState(() => _sent++);
      }
      if (mounted) Navigator.of(context).pop(_files.length);
    } on ApiException catch (e) {
      // Les fichiers déjà partis sont retirés : un nouvel essai reprend au suivant.
      if (mounted) {
        setState(() {
          _files.removeRange(0, _sent);
          _sent = 0;
          _sending = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _files.length;
    final title = _photo
        ? (count > 1 ? '$count photos' : 'Photo')
        : (count > 1 ? '$count documents' : 'Document');
    return PopScope(
      canPop: !_sending,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leadingWidth: 96,
          leading: TextButton(
            onPressed: _sending ? null : () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          title: Column(
            children: [
              Text(title),
              Text(
                'À ${widget.recipient}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          centerTitle: true,
          actions: [
            if (count < maxAttachments)
              TextButton.icon(
                onPressed: _sending ? null : _add,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Ajouter'),
              ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: count == 0
                  ? EmptyState(
                      icon: _photo
                          ? Icons.photo_library_outlined
                          : Icons.description_outlined,
                      title: 'Aucun fichier',
                      message: 'Touchez « Ajouter » pour en choisir.',
                    )
                  : _photo
                  ? GridView.builder(
                      padding: const EdgeInsets.all(14),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 220,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                          ),
                      itemCount: count + (count < maxAttachments ? 1 : 0),
                      itemBuilder: (_, i) => i == count
                          ? _AddTile(onTap: _sending ? null : _add)
                          : _PhotoTile(
                              file: _files[i],
                              tooBig: _files[i].bytes.length > _limit,
                              done: _sending && i < _sent,
                              onRemove: _sending
                                  ? null
                                  : () => setState(() => _files.removeAt(i)),
                            ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        for (final (i, f) in _files.indexed) ...[
                          _DocTile(
                            file: f,
                            tooBig: f.bytes.length > _limit,
                            done: _sending && i < _sent,
                            onRemove: _sending
                                ? null
                                : () => setState(() => _files.removeAt(i)),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (count < maxAttachments)
                          SizedBox(
                            height: 64,
                            child: _AddTile(onTap: _sending ? null : _add),
                          ),
                      ],
                    ),
            ),
            if (_error != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.dangerText),
                ),
              ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                color: Colors.white,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _caption,
                        enabled: !_sending,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: _photo
                              ? 'Ajouter une légende…'
                              : 'Ajouter un message…',
                          filled: true,
                          fillColor: AppColors.surfaceMuted,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _sending || count == 0 ? null : _send,
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        minimumSize: const Size(52, 50),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      child: _sending
                          ? Text('$_sent/$count')
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.send_rounded, size: 20),
                                if (count > 1) ...[
                                  const SizedBox(width: 6),
                                  Text('$count'),
                                ],
                              ],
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
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.file,
    required this.tooBig,
    required this.done,
    this.onRemove,
  });

  final PickedAttachment file;
  final bool tooBig;
  final bool done;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.memory(file.bytes, fit: BoxFit.cover),
        if (tooBig)
          Container(
            color: Colors.black54,
            alignment: Alignment.center,
            child: const Text(
              'Trop lourd',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (done)
          Container(
            color: Colors.black38,
            alignment: Alignment.center,
            child: const Icon(
              Icons.check_circle,
              color: Colors.white,
              size: 36,
            ),
          ),
        if (onRemove != null)
          Positioned(
            top: 6,
            right: 6,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(5),
                  child: Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.file,
    required this.tooBig,
    required this.done,
    this.onRemove,
  });

  final PickedAttachment file;
  final bool tooBig;
  final bool done;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
    decoration: BoxDecoration(
      color: tooBig ? AppColors.dangerSoft : Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: tooBig ? const Color(0xFFFECACA) : AppColors.border,
      ),
    ),
    child: Row(
      children: [
        Icon(
          file.isPdf ? Icons.picture_as_pdf_rounded : Icons.description_rounded,
          color: file.isPdf ? AppColors.danger : AppColors.primary,
          size: 34,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                file.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                tooBig
                    ? '${fileSize(file.bytes.length)} · trop lourd'
                    : fileSize(file.bytes.length),
                style: TextStyle(
                  fontSize: 12,
                  color: tooBig
                      ? AppColors.dangerText
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (done)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Icon(Icons.check_circle, color: AppColors.success),
          )
        else if (onRemove != null)
          IconButton(
            tooltip: 'Retirer',
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded),
          ),
      ],
    ),
  );
}

class _AddTile extends StatelessWidget {
  const _AddTile({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.primarySoft,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primaryLine, width: 1.5),
        ),
        alignment: Alignment.center,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, color: AppColors.primary),
            SizedBox(width: 6),
            Text(
              'Ajouter',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
