import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

/// Clean modal dialog to name and persist the user's current equalizer curve.
class SaveEqualizerPresetDialog extends StatefulWidget {
  const SaveEqualizerPresetDialog({super.key});

  static Future<String?> show(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (_) => const SaveEqualizerPresetDialog(),
    );
  }

  @override
  State<SaveEqualizerPresetDialog> createState() =>
      _SaveEqualizerPresetDialogState();
}

class _SaveEqualizerPresetDialogState extends State<SaveEqualizerPresetDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'Lütfen bir profil adı girin.');
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Profili Kaydet'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 32,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_errorText != null) setState(() => _errorText = null);
        },
        decoration: InputDecoration(
          labelText: 'Profil adı',
          hintText: 'Örn. Gece Bası, Kulaklık',
          errorText: _errorText,
          counterStyle: const TextStyle(color: AppColors.textMuted),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('İptal'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
