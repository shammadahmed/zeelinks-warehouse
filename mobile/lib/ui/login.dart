import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import 'common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({required this.api, this.notice, super.key});
  final WarehouseApi api;
  final ApiError? notice;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  ApiError? error;
  Map<String, String> fields = {};
  bool busy = false;
  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
      fields = {};
    });
    try {
      await widget.api.login(_username.text, _password.text);
      if (!mounted) return;
      _password.clear();
      if (mounted) TextInput.finishAutofillContext();
    } catch (failure) {
      if (mounted) {
        setState(() {
          error = displayError(failure);
          fields = error!.fields;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Container(
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: line),
                borderRadius: BorderRadius.circular(4),
              ),
              foregroundDecoration: const BoxDecoration(
                border: Border(top: BorderSide(color: primary, width: 4)),
              ),
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Brand(),
                      const SizedBox(height: 28),
                      const Text(
                        'Sign in',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Use your warehouse operator account.',
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                      const SizedBox(height: 24),
                      const Text('Username'),
                      const SizedBox(height: 10),
                      TextFormField(
                        key: const Key('username'),
                        controller: _username,
                        enabled: !busy,
                        autofillHints: const [AutofillHints.username],
                        textInputAction: TextInputAction.next,
                        maxLength: 50,
                        decoration: InputDecoration(
                          counterText: '',
                          errorText: fields['username'],
                        ),
                        onChanged: (_) =>
                            setState(() => fields.remove('username')),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'Enter your username.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      const Text('Password'),
                      const SizedBox(height: 10),
                      TextFormField(
                        key: const Key('password'),
                        controller: _password,
                        enabled: !busy,
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        autocorrect: false,
                        enableSuggestions: false,
                        maxLength: 256,
                        decoration: InputDecoration(
                          counterText: '',
                          errorText: fields['password'],
                        ),
                        onChanged: (_) =>
                            setState(() => fields.remove('password')),
                        validator: (value) => value == null || value.isEmpty
                            ? 'Enter your password.'
                            : null,
                        onFieldSubmitted: (_) {
                          if (!busy) submit();
                        },
                      ),
                      const SizedBox(height: 16),
                      ErrorNotice(error ?? widget.notice),
                      FilledButton(
                        onPressed: busy ? null : submit,
                        child: Text(busy ? 'Signing in…' : 'Sign in'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
