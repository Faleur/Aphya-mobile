import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Saisie des caractères faits avec AltGr dans le navigateur (Windows, AZERTY…).
///
/// Sur un clavier AZERTY, « @ » se tape avec AltGr + à, « # » avec AltGr + 3,
/// « | » avec AltGr + 6, « € » avec AltGr + E, etc. Le navigateur annonce AltGr
/// comme Ctrl + Alt : Flutter web le prend pour un raccourci clavier et le
/// caractère n'arrive jamais dans le champ. Ici, on l'insère nous-mêmes dans le
/// champ qui a le focus (en respectant ses filtres de saisie).
void enableAltGrInput() {
  HardwareKeyboard.instance.addHandler(_onKey);
}

/// Premier chiffre (zéro) des écritures courantes : arabe, persan, n'ko,
/// devanagari, bengali, gurmukhi, gujarati, oriya, tamoul, télougou, kannada,
/// malayalam, cingalais, thaï, lao, tibétain, birman (×2), khmer, mongol,
/// pleine chasse.
const _zeros = [
  0x0660, 0x06F0, 0x07C0, 0x0966, 0x09E6, 0x0A66, 0x0AE6, 0x0B66, 0x0BE6, //
  0x0C66, 0x0CE6, 0x0D66, 0x0DE6, 0x0E50, 0x0ED0, 0x0F20, 0x1040, 0x1090,
  0x17E0, 0x1810, 0xFF10,
];

/// « ٠١٢ », « ۰۱۲ », « ０１２ »… → « 012 » : un chiffre reste un chiffre,
/// quel que soit le clavier du téléphone ou de l'ordinateur.
String asciiDigits(String text) {
  if (!text.runes.any((r) => r > 0x7F)) return text;
  final out = StringBuffer();
  for (final r in text.runes) {
    var mapped = false;
    for (final zero in _zeros) {
      if (r >= zero && r <= zero + 9) {
        out.writeCharCode(0x30 + r - zero);
        mapped = true;
        break;
      }
    }
    if (!mapped) out.writeCharCode(r);
  }
  return out.toString();
}

/// Filtre de saisie : convertit les chiffres de toutes les écritures en 0-9.
class AsciiDigitsFormatter extends TextInputFormatter {
  const AsciiDigitsFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = asciiDigits(newValue.text);
    if (text == newValue.text) return newValue;
    // Chaque chiffre converti garde sa longueur en UTF-16 (1), sauf rares
    // écritures hors plan de base : on recale alors le curseur en fin.
    final sameLength = text.length == newValue.text.length;
    return TextEditingValue(
      text: text,
      selection: sameLength
          ? newValue.selection
          : TextSelection.collapsed(offset: text.length),
      composing: sameLength ? newValue.composing : TextRange.empty,
    );
  }
}

/// Touches de la rangée du haut (et du pavé) → chiffre, quel que soit le clavier.
final _digitKeys = <PhysicalKeyboardKey, String>{
  PhysicalKeyboardKey.digit1: '1',
  PhysicalKeyboardKey.digit2: '2',
  PhysicalKeyboardKey.digit3: '3',
  PhysicalKeyboardKey.digit4: '4',
  PhysicalKeyboardKey.digit5: '5',
  PhysicalKeyboardKey.digit6: '6',
  PhysicalKeyboardKey.digit7: '7',
  PhysicalKeyboardKey.digit8: '8',
  PhysicalKeyboardKey.digit9: '9',
  PhysicalKeyboardKey.digit0: '0',
};

bool _numericField(EditableText field) {
  final type = field.keyboardType;
  return type.index == TextInputType.phone.index ||
      type.index == TextInputType.number.index;
}

/// Sur un clavier AZERTY, la rangée du haut donne « & é " ' ( - è _ ç à » sans
/// Maj. Dans un champ téléphone ou numérique, ces caractères sont refusés et
/// rien ne s'écrit : on y tape directement le chiffre de la touche.
bool _onDigitRow(KeyEvent event, HardwareKeyboard keyboard) {
  final digit = _digitKeys[event.physicalKey];
  final char = event.character;
  if (digit == null || char == null || char.isEmpty || char == digit) {
    return false;
  }
  if (RegExp(r'\d').hasMatch(char)) return false;
  if (keyboard.isControlPressed ||
      keyboard.isAltPressed ||
      keyboard.isMetaPressed) {
    return false;
  }
  final editable = _focusedField();
  if (editable == null || !_numericField(editable.widget)) return false;
  _insert(editable, digit);
  return true;
}

EditableTextState? _focusedField() {
  final context = FocusManager.instance.primaryFocus?.context;
  final editable = context?.findAncestorStateOfType<EditableTextState>();
  if (editable == null || editable.widget.readOnly) return null;
  return editable;
}

void _insert(EditableTextState editable, String char) {
  final value = editable.textEditingValue;
  final selection = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: value.text.length);
  final text = value.text.replaceRange(selection.start, selection.end, char);
  editable.userUpdateTextEditingValue(
    TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: selection.start + char.length),
    ),
    SelectionChangedCause.keyboard,
  );
}

bool _onKey(KeyEvent event) {
  if (event is KeyUpEvent) return false;
  final keyboard = HardwareKeyboard.instance;
  // Raccourcis (Ctrl/Cmd + C, X, V, A, Z…) : jamais interceptés, le système
  // et le champ de texte s'en chargent, quelle que soit la disposition.
  if (keyboard.isMetaPressed) return false;
  if (_onDigitRow(event, keyboard)) return true;
  if (!kIsWeb) return false;
  final altGr = keyboard.logicalKeysPressed.contains(
    LogicalKeyboardKey.altGraph,
  );
  if (!altGr && !(keyboard.isControlPressed && keyboard.isAltPressed)) {
    return false;
  }
  final char = event.character;
  if (char == null ||
      char.isEmpty ||
      char.runes.any((r) => r < 0x20 || r == 0x7f) ||
      // AltGr ne donne jamais une simple lettre : Ctrl+Alt+lettre (ou une touche
      // Ctrl restée « collée ») est un raccourci, pas un caractère à écrire.
      RegExp(r'^[A-Za-z]$').hasMatch(char)) {
    return false;
  }
  final editable = _focusedField();
  if (editable == null) return false;
  _insert(editable, char);
  return true;
}
