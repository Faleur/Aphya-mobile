import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../utils/app_colors.dart';
import 'aphya_logo.dart';
import 'auth_widgets.dart';
import '../utils/altgr_input.dart';

/// Champ décrit par le serveur (mêmes formulaires que le site).
class FieldSpec {
  FieldSpec.fromJson(Map<String, dynamic> j)
    : name = j['name'] as String,
      label = (j['label'] ?? '') as String,
      kind = (j['kind'] ?? 'text') as String,
      required = (j['required'] ?? false) as bool,
      help = (j['help'] ?? '') as String,
      value = j['value'],
      choices = ((j['choices'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map((c) => (c['value'] as String, c['label'] as String))
          .toList(),
      errors = ((j['errors'] as List?) ?? const []).cast<String>();

  final String name;
  final String label;
  final String kind;
  final bool required;
  final String help;
  final dynamic value;
  final List<(String, String)> choices;
  final List<String> errors;
}

/// Formulaire construit à partir de la description du serveur.
/// Les contrôles (champs obligatoires, formats) sont refaits par le serveur.
class DynamicForm extends StatefulWidget {
  const DynamicForm({
    super.key,
    required this.fields,
    required this.onSubmit,
    this.submitLabel = 'Enregistrer',
  });

  final List<FieldSpec> fields;
  final Future<void> Function(
    Map<String, dynamic> values,
    List<UploadFile> files,
  )
  onSubmit;
  final String submitLabel;

  @override
  State<DynamicForm> createState() => DynamicFormState();
}

class DynamicFormState extends State<DynamicForm> {
  final _text = <String, TextEditingController>{};
  final _values = <String, dynamic>{};
  final _files = <String, PlatformFile>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load(widget.fields);
  }

  @override
  void didUpdateWidget(DynamicForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fields != widget.fields) _load(widget.fields, keep: true);
  }

  void _load(List<FieldSpec> fields, {bool keep = false}) {
    for (final f in fields) {
      if (keep && (_values.containsKey(f.name) || _text.containsKey(f.name))) {
        continue;
      }
      switch (f.kind) {
        case 'bool':
          _values[f.name] = f.value == true;
        case 'choice':
        case 'date':
        case 'time':
          final v = '${f.value ?? ''}';
          _values[f.name] = v.isEmpty ? null : v;
        case 'file':
          break;
        default:
          _text[f.name] = TextEditingController(text: '${f.value ?? ''}');
      }
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final values = <String, dynamic>{
      for (final e in _text.entries) e.key: e.value.text.trim(),
      for (final e in _values.entries)
        if (e.value != null) e.key: e.value,
    };
    final files = [
      for (final e in _files.entries)
        UploadFile(e.key, e.value.name, await e.value.xFile.readAsBytes()),
    ];
    try {
      await widget.onSubmit(values, files);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate(FieldSpec f) async {
    final current = DateTime.tryParse('${_values[f.name] ?? ''}');
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(DateTime.now().year + 10),
    );
    if (picked != null) {
      setState(
        () => _values[f.name] = picked.toIso8601String().substring(0, 10),
      );
    }
  }

  Future<void> _pickTime(FieldSpec f) async {
    final parts = '${_values[f.name] ?? '08:00'}'.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 8,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
      ),
    );
    if (picked != null) {
      setState(
        () => _values[f.name] =
            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
      );
    }
  }

  Future<void> _pickFile(FieldSpec f) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (file != null) setState(() => _files[f.name] = file);
  }

  Widget _label(FieldSpec f) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text.rich(
      TextSpan(
        text: f.label,
        children: [
          if (f.required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: AppColors.danger),
            ),
        ],
      ),
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
    ),
  );

  Widget _field(FieldSpec f) {
    final error = f.errors.isEmpty ? null : f.errors.first;
    final help = f.help.isEmpty ? null : f.help;
    switch (f.kind) {
      case 'bool':
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label, style: const TextStyle(fontSize: 14.5)),
          subtitle: error != null
              ? Text(error, style: const TextStyle(color: AppColors.danger))
              : null,
          value: _values[f.name] == true,
          onChanged: (v) => setState(() => _values[f.name] = v),
        );
      case 'choice':
        final selected = _values[f.name] as String?;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(f),
            DropdownButtonFormField<String>(
              initialValue: f.choices.any((c) => c.$1 == selected)
                  ? selected
                  : null,
              isExpanded: true,
              decoration: InputDecoration(
                hintText: 'Choisir…',
                errorText: error,
                helperText: help,
                helperMaxLines: 3,
              ),
              items: [
                for (final c in f.choices)
                  DropdownMenuItem(value: c.$1, child: Text(c.$2)),
              ],
              onChanged: (v) => setState(() => _values[f.name] = v),
            ),
          ],
        );
      case 'date':
      case 'time':
        final v = _values[f.name] as String?;
        String shown = v ?? '';
        if (f.kind == 'date' && v != null && v.length >= 10) {
          shown =
              '${v.substring(8, 10)}/${v.substring(5, 7)}/${v.substring(0, 4)}';
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(f),
            InkWell(
              onTap: () => f.kind == 'date' ? _pickDate(f) : _pickTime(f),
              borderRadius: BorderRadius.circular(14),
              child: InputDecorator(
                decoration: InputDecoration(
                  errorText: error,
                  helperText: help,
                  suffixIcon: Icon(
                    f.kind == 'date'
                        ? Icons.calendar_today_outlined
                        : Icons.schedule_outlined,
                    size: 20,
                  ),
                ),
                child: Text(
                  shown.isEmpty ? 'Choisir' : shown,
                  style: TextStyle(
                    color: shown.isEmpty ? AppColors.textHint : null,
                  ),
                ),
              ),
            ),
          ],
        );
      case 'file':
        final file = _files[f.name];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(f),
            OutlinedButton.icon(
              onPressed: () => _pickFile(f),
              icon: const Icon(Icons.attach_file_rounded),
              label: Text(
                file?.name ?? 'Joindre un fichier (PDF, JPG, PNG)',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (help != null || error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  error ?? help!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: error != null
                        ? AppColors.danger
                        : AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(f),
            TextField(
              controller: _text[f.name],
              minLines: f.kind == 'textarea' ? 3 : 1,
              maxLines: f.kind == 'textarea' ? 6 : 1,
              obscureText: f.kind == 'password',
              autocorrect: f.kind != 'email',
              enableSuggestions: f.kind != 'email',
              inputFormatters: const [AsciiDigitsFormatter()],
              keyboardType: switch (f.kind) {
                'number' => const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                'email' => TextInputType.emailAddress,
                'textarea' => TextInputType.multiline,
                _ => TextInputType.text,
              },
              decoration: InputDecoration(
                errorText: error,
                helperText: help,
                helperMaxLines: 3,
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in widget.fields) ...[
          _field(f),
          const SizedBox(height: 16),
        ],
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : Text(widget.submitLabel),
        ),
      ],
    );
  }
}

/// Écran « formulaire du serveur » : charge les champs, envoie, affiche les erreurs.
class ServerFormView extends StatefulWidget {
  const ServerFormView({
    super.key,
    required this.title,
    required this.load,
    required this.save,
    this.intro,
    this.submitLabel = 'Enregistrer',
  });

  final String title;
  final String? intro;
  final Future<Map<String, dynamic>> Function() load;
  final Future<Map<String, dynamic>> Function(
    Map<String, dynamic> values,
    List<UploadFile> files,
  )
  save;
  final String submitLabel;

  @override
  State<ServerFormView> createState() => _ServerFormViewState();
}

class _ServerFormViewState extends State<ServerFormView> {
  List<FieldSpec>? _fields;
  String? _intro;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final data = await widget.load();
      setState(() {
        _fields = _parse(data['fields']);
        _intro = (data['intro'] as String?) ?? widget.intro;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  List<FieldSpec> _parse(dynamic list) => ((list as List?) ?? const [])
      .cast<Map<String, dynamic>>()
      .map(FieldSpec.fromJson)
      .toList();

  Future<void> _save(
    Map<String, dynamic> values,
    List<UploadFile> files,
  ) async {
    try {
      final res = await widget.save(values, files);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((res['detail'] ?? 'Enregistré.') as String)),
      );
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        if (e.data['fields'] != null) _fields = _parse(e.data['fields']);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _fields == null
          ? Center(
              child: _error == null
                  ? const AphyaLoader()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if ((_intro ?? '').isNotEmpty) ...[
                  Text(
                    _intro!,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_error != null) ...[
                  ErrorBox(_error!),
                  const SizedBox(height: 14),
                ],
                DynamicForm(
                  fields: _fields!,
                  onSubmit: _save,
                  submitLabel: widget.submitLabel,
                ),
              ],
            ),
    );
  }
}

class ErrorBox extends StatelessWidget {
  const ErrorBox(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => NoticeBox(text);
}
