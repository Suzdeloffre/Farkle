import 'package:material_ui/material_ui.dart';

import '../../account/account_scope.dart';
import '../../account/account_service.dart';
import '../../theme/app_theme.dart';

/// Connexion ou création de compte (email et mot de passe, ou Google).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _signUp = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(AccountService s) action) async {
    final service = AccountScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(service);
      if (mounted) Navigator.of(context).pop();
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    _run(
      (s) => _signUp
          ? s.signUp(email: _email.text, password: _password.text)
          : s.signIn(email: _email.text, password: _password.text),
    );
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Saisissez d’abord votre email.');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AccountScope.of(context).sendPasswordReset(email);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Si un compte existe pour cet email, un lien de réinitialisation a été envoyé.',
          ),
        ),
      );
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: Text(_signUp ? 'Créer un compte' : 'Se connecter'),
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                key: const ValueKey('email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v ?? '').trim().contains('@')
                    ? null
                    : 'Adresse email invalide.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('password'),
                controller: _password,
                obscureText: true,
                autofillHints: [
                  _signUp ? AutofillHints.newPassword : AutofillHints.password,
                ],
                decoration: InputDecoration(
                  labelText: 'Mot de passe',
                  helperText: _signUp ? '8 caractères minimum' : null,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) => _signUp && (v ?? '').length < 8
                    ? '8 caractères minimum.'
                    : (v ?? '').isEmpty
                    ? 'Saisissez votre mot de passe.'
                    : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: MedColors.red, fontSize: 13),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                style: filledStyle(MedColors.dark, fg: MedColors.gold),
                onPressed: _busy ? null : _submit,
                child: Text(_signUp ? 'Créer mon compte' : 'Se connecter'),
              ),
              if (!_signUp)
                TextButton(
                  onPressed: _busy ? null : _resetPassword,
                  child: const Text('Mot de passe oublié ?'),
                ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _signUp = !_signUp;
                        _error = null;
                      }),
                child: Text(
                  _signUp
                      ? 'J’ai déjà un compte'
                      : 'Pas encore de compte ? En créer un',
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(child: Divider()),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'ou',
                        style: TextStyle(color: MedColors.textMuted),
                      ),
                    ),
                    Expanded(child: Divider()),
                  ],
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _busy
                    ? null
                    : () => _run((s) => s.signInWithGoogle()),
                child: const Text('Continuer avec Google'),
              ),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
