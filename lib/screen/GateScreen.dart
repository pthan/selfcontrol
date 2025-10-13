import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';

import '../helper/appdb.dart';

class GateScreen extends StatefulWidget {
  const GateScreen({super.key});
  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen> {
  bool _loading = true;
  bool _hasAccount = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final acc = await AppDb.instance.getAccount();
    if (!mounted) return;
    setState(() {
      _hasAccount = acc != null;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return _hasAccount ? const _PinUnlock() : const _RegisterAccount();
  }
}

class _RegisterAccount extends StatefulWidget {
  const _RegisterAccount();
  @override
  State<_RegisterAccount> createState() => _RegisterAccountState();
}

class _RegisterAccountState extends State<_RegisterAccount> {
  final _name = TextEditingController();
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Set Up Account')),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const _AppIcon(),
                            const SizedBox(height: 8),
                            Text(
                              'My Way',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      TextFormField(
                        controller: _name,
                        decoration:
                            const InputDecoration(labelText: 'Account name'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Enter a name'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _pin,
                        decoration: const InputDecoration(labelText: 'PIN'),
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        validator: (v) =>
                            (v == null || v.length < 4)
                                ? 'Enter at least 4 digits'
                                : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirm,
                        decoration:
                            const InputDecoration(labelText: 'Confirm PIN'),
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        validator: (v) =>
                            v != _pin.text ? 'PINs do not match' : null,
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving
                              ? null
                              : () async {
                                  if (!_formKey.currentState!.validate()) return;
                                  setState(() => _saving = true);
                                  await AppDb.instance.saveAccount(
                                      name: _name.text.trim(),
                                      pin: _pin.text);
                                  if (mounted) context.go('/home');
                                },
                          child: _saving
                              ? const SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2))
                              : const Text('Save and Continue'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinUnlock extends StatefulWidget {
  const _PinUnlock();
  @override
  State<_PinUnlock> createState() => _PinUnlockState();
}

class _PinUnlockState extends State<_PinUnlock> {
  final _pin = TextEditingController();
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enter PIN')),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _AppIcon(),
                          const SizedBox(height: 8),
                          Text(
                            'My Way',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    TextField(
                      controller: _pin,
                      decoration: InputDecoration(
                          labelText: 'PIN', errorText: _error),
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      onSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _checking ? null : _submit,
                        child: _checking
                            ? const SizedBox(
                                height: 16,
                                width: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Unlock'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    final ok = await AppDb.instance.verifyPin(_pin.text);
    if (!mounted) return;
    if (ok) {
      context.go('/home');
    } else {
      setState(() {
        _checking = false;
        _error = 'Incorrect PIN';
      });
    }
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon();

  Future<bool> _exists() async {
    try {
      await rootBundle.load('assets/app_icon.png');
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallback = CircleAvatar(
      radius: 64,
      backgroundColor: Theme.of(context).colorScheme.primary,
      child: const Icon(Icons.emoji_events, size: 64),
    );
    return FutureBuilder<bool>(
      future: _exists(),
      builder: (context, s) {
        final ok = s.data == true;
        if (!ok) return fallback;
        return ClipOval(
          child: Image.asset(
            'assets/app_icon.png',
            width: 128,
            height: 128,
            fit: BoxFit.cover,
          ),
        );
      },
    );
  }
}
