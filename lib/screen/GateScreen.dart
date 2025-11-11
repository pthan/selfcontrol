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
  String _pinValue = '';
  String _confirmValue = '';
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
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
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text('PIN', style: Theme.of(context).textTheme.labelLarge),
                      ),
                      const SizedBox(height: 8),
                      _PinBoxes(length: 6, onChanged: (v) => _pinValue = v),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Confirm PIN', style: Theme.of(context).textTheme.labelLarge),
                      ),
                      const SizedBox(height: 8),
                      _PinBoxes(length: 6, onChanged: (v) => _confirmValue = v),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving
                              ? null
                              : () async {
                                  final name = _name.text.trim();
                                  if (name.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Enter a name')),
                                    );
                                    return;
                                  }
                                  setState(() => _saving = true);
                                  final pin = _pinValue;
                                  final confirm = _confirmValue;
                                  if (pin.length != 6) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('PIN must be 6 digits')),
                                    );
                                    setState(() => _saving = false);
                                    return;
                                  }
                                  if (pin != confirm) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('PINs do not match')),
                                    );
                                    setState(() => _saving = false);
                                    return;
                                  }
                                  await AppDb.instance.saveAccount(
                                      name: name, pin: pin);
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
  String _pinValue = '';
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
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
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('PIN', style: Theme.of(context).textTheme.labelLarge),
                    ),
                    const SizedBox(height: 8),
                    _PinBoxes(
                      length: 6,
                      autofocus: true,
                      onChanged: (v) {
                        setState(() => _pinValue = v);
                        if (v.length == 6) _submit();
                      },
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ),
                    ],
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
    final ok = await AppDb.instance.verifyPin(_pinValue);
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

class _PinBoxes extends StatefulWidget {
  final int length;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  const _PinBoxes({required this.length, this.onChanged, this.autofocus = false});

  @override
  State<_PinBoxes> createState() => _PinBoxesState();
}

class _PinBoxesState extends State<_PinBoxes> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _nodes;
  String _value = '';

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(widget.length, (_) => TextEditingController());
    _nodes = List.generate(widget.length, (_) => FocusNode());
    if (widget.autofocus && _nodes.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _nodes.first.requestFocus());
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) c.dispose();
    for (final n in _nodes) n.dispose();
    super.dispose();
  }

  void _recomputeValue() {
    final buf = StringBuffer();
    for (final c in _controllers) {
      final t = c.text.trim();
      if (t.isNotEmpty) buf.write(t);
    }
    _value = buf.toString();
    widget.onChanged?.call(_value);
  }

  void _handlePaste(int index, String text) {
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;
    for (int i = 0; i < widget.length; i++) {
      final p = index + i;
      if (p >= widget.length) break;
      _controllers[p].text = i < digits.length ? digits[i] : '';
    }
    final next = (index + digits.length).clamp(0, widget.length - 1);
    _nodes[next].requestFocus();
    _recomputeValue();
  }

  @override
  Widget build(BuildContext context) {
    const boxSize = 48.0;
    final radius = BorderRadius.circular(10);
    final borderColor = Theme.of(context).colorScheme.outlineVariant;
    final activeColor = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(widget.length, (i) {
        return SizedBox(
          width: boxSize,
          height: boxSize + 6,
          child: TextField(
            controller: _controllers[i],
            focusNode: _nodes[i],
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            maxLength: 1,
            buildCounter: (_, {required currentLength, required isFocused, maxLength}) => const SizedBox.shrink(),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(1),
            ],
            decoration: InputDecoration(
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
              contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: borderColor)),
              enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: borderColor)),
              focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: activeColor, width: 2)),
            ),
            onChanged: (v) {
              if (v.length > 1) {
                _handlePaste(i, v);
                return;
              }
              if (v.isEmpty) {
                if (i > 0) {
                  _nodes[i - 1].requestFocus();
                  _controllers[i - 1].selection = TextSelection(baseOffset: 0, extentOffset: _controllers[i - 1].text.length);
                }
              } else {
                if (i < widget.length - 1) {
                  _nodes[i + 1].requestFocus();
                } else {
                  _nodes[i].unfocus();
                }
              }
              _recomputeValue();
            },
          ),
        );
      }),
    );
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
