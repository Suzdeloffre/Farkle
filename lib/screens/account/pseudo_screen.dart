import 'package:material_ui/material_ui.dart';

import '../../account/account_scope.dart';
import '../../account/account_service.dart';
import '../../theme/app_theme.dart';

/// Choix ou changement du pseudo, le nom visible par les autres joueurs.
class PseudoScreen extends StatefulWidget {
  const PseudoScreen({super.key, this.current});

  final String? current;

  @override
  State<PseudoScreen> createState() => _PseudoScreenState();
}

class _PseudoScreenState extends State<PseudoScreen> {
  final _form = GlobalKey<FormState>();
  late final _pseudo = TextEditingController(text: widget.current);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pseudo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AccountScope.of(context).setPseudo(_pseudo.text);
      if (mounted) Navigator.of(context).pop();
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: Text(
          widget.current == null ? 'Votre pseudo' : 'Changer de pseudo',
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'C’est le nom que verront vos amis et vos adversaires. '
                'Votre email, lui, reste privé.',
                style: TextStyle(fontSize: 13, color: MedColors.mid),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('pseudo'),
                controller: _pseudo,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: 'Pseudo',
                  helperText: 'Lettres sans accent, chiffres, - et _',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => validatePseudo(v ?? ''),
                onFieldSubmitted: (_) => _save(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: MedColors.red, fontSize: 13),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                style: filledStyle(MedColors.dark, fg: MedColors.gold),
                onPressed: _busy ? null : _save,
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
