import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme.dart';
import '../../core/lock_service.dart';
import '../../core/models.dart';
import '../attendance/attendance_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _supabase = Supabase.instance.client;
  final _lockService = LockService();

  bool _initializing = true;
  bool _unlocked = false;
  LockMode _enrolledMode = LockMode.none;
  bool _biometricAvailable = false;
  ClassInfo? _activeClass;
  String? _error;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _initializing = true;
      _error = null;
    });

    try {
      final session = _supabase.auth.currentSession;
      if (session == null) {
        if (!mounted) return;
        setState(() {
          _activeClass = null;
          _unlocked = false;
          _initializing = false;
        });
        return;
      }

      final memberships = await _supabase
          .from('class_memberships')
          .select('class_id, classes(*)')
          .eq('user_id', session.user.id)
          .eq('role', 'cr');

      if (memberships.isEmpty) {
        if (!mounted) return;
        setState(() {
          _activeClass = null;
          _error = 'No CR class membership found for this account.';
          _initializing = false;
        });
        return;
      }

      final firstClassMap =
          memberships.first['classes'] as Map<String, dynamic>;
      final classInfo = ClassInfo.fromMap(firstClassMap);
      final mode = await _lockService.getEnrolledMode();
      final bioAvail = await _lockService.isBiometricAvailable();

      if (!mounted) return;
      setState(() {
        _activeClass = classInfo;
        _enrolledMode = mode;
        _biometricAvailable = bioAvail;
        _initializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Bootstrap error: $e';
        _initializing = false;
      });
    }
  }

  Future<void> _signOut() async {
    await _lockService.clearLock();
    await _supabase.auth.signOut();
    setState(() {
      _activeClass = null;
      _unlocked = false;
      _enrolledMode = LockMode.none;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_activeClass == null) {
      return _OnboardingAuthScreen(
        initialError: _error,
        onAuthenticated: _bootstrap,
      );
    }

    if (_enrolledMode == LockMode.none) {
      return _EnrollLockScreen(
        biometricAvailable: _biometricAvailable,
        lockService: _lockService,
        onEnrolled: (mode) {
          setState(() {
            _enrolledMode = mode;
            _unlocked = true;
          });
        },
        onSignOut: _signOut,
      );
    }

    if (!_unlocked) {
      return _UnlockScreen(
        mode: _enrolledMode,
        email: _supabase.auth.currentUser?.email ?? '',
        lockService: _lockService,
        onUnlocked: () => setState(() => _unlocked = true),
        onSignOut: _signOut,
      );
    }

    return AttendanceScreen(
      initialClass: _activeClass!,
      onSignOut: _signOut,
      onLockApp: () => setState(() => _unlocked = false),
    );
  }
}

class _OnboardingAuthScreen extends StatefulWidget {
  const _OnboardingAuthScreen({
    required this.onAuthenticated,
    this.initialError,
  });

  final VoidCallback onAuthenticated;
  final String? initialError;

  @override
  State<_OnboardingAuthScreen> createState() => _OnboardingAuthScreenState();
}

class _OnboardingAuthScreenState extends State<_OnboardingAuthScreen> {
  final _supabase = Supabase.instance.client;
  final _yearCtrl = TextEditingController();
  final _deptCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _isSignup = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
  }

  @override
  void dispose() {
    _yearCtrl.dispose();
    _deptCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      if (_isSignup) {
        if (_yearCtrl.text.trim().isEmpty ||
            _deptCtrl.text.trim().isEmpty ||
            _nameCtrl.text.trim().isEmpty) {
          throw Exception('Year, Department, and Full Name are required.');
        }

        final res = await _supabase.auth.signUp(
          email: _emailCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
        if (res.user == null) {
          throw Exception('Sign up failed. Please check your details.');
        }

        await _supabase.rpc(
          'claim_cr_seat',
          params: {
            'p_year': _yearCtrl.text.trim(),
            'p_department': _deptCtrl.text.trim(),
            'p_full_name': _nameCtrl.text.trim(),
          },
        );
      } else {
        await _supabase.auth.signInWithPassword(
          email: _emailCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
      }
      widget.onAuthenticated();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Class Attendance · CR Setup'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('First-Time Signup')),
                    ButtonSegment(value: false, label: Text('Returning CR')),
                  ],
                  selected: {_isSignup},
                  onSelectionChanged: (v) =>
                      setState(() => _isSignup = v.first),
                ),
                const SizedBox(height: 16),
                if (_isSignup) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _yearCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Year (e.g. 2)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _deptCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Department (e.g. CSE)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Your Full Name (shown in Teacher Overview)',
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: AppColors.absentText,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _submitting ? null : _submit,
                  child: Text(
                    _submitting
                        ? 'Please wait...'
                        : _isSignup
                            ? 'Create CR Account & Claim Class'
                            : 'Sign In',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EnrollLockScreen extends StatefulWidget {
  const _EnrollLockScreen({
    required this.biometricAvailable,
    required this.lockService,
    required this.onEnrolled,
    required this.onSignOut,
  });

  final bool biometricAvailable;
  final LockService lockService;
  final ValueChanged<LockMode> onEnrolled;
  final VoidCallback onSignOut;

  @override
  State<_EnrollLockScreen> createState() => _EnrollLockScreenState();
}

class _EnrollLockScreenState extends State<_EnrollLockScreen> {
  final _pinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _enrollFingerprint() async {
    final ok = await widget.lockService.enrollBiometric();
    if (ok) {
      widget.onEnrolled(LockMode.biometric);
    } else if (mounted) {
      setState(
        () => _error = 'Fingerprint verification failed. You can use a 4-digit PIN instead.',
      );
    }
  }

  Future<void> _enrollPin() async {
    final pin = _pinCtrl.text.trim();
    final confirm = _confirmPinCtrl.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      setState(() => _error = 'Enter a 4-digit numeric PIN.');
      return;
    }
    if (pin != confirm) {
      setState(() => _error = 'PINs do not match.');
      return;
    }
    await widget.lockService.enrollPin(pin);
    widget.onEnrolled(LockMode.pin);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Secure App Lock')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.biometricAvailable) ...[
                  const Icon(
                    Icons.fingerprint,
                    size: 48,
                    color: AppColors.cobalt,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Enroll Fingerprint Unlock',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Use your device fingerprint to unlock CR attendance on future opens.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _enrollFingerprint,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Enroll Fingerprint'),
                  ),
                  const Divider(height: 32, color: AppColors.border),
                  const Text(
                    'Or create a 4-digit PIN instead:',
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                ] else ...[
                  const Text(
                    'Create a 4-Digit App PIN',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Fingerprint hardware is unavailable on this device. Set a 4-digit PIN to lock your CR session.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: '4-Digit PIN'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _confirmPinCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Confirm PIN'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: AppColors.absentText,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _enrollPin,
                  child: const Text('Save 4-Digit PIN'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: widget.onSignOut,
                  child: const Text('Sign Out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnlockScreen extends StatefulWidget {
  const _UnlockScreen({
    required this.mode,
    required this.email,
    required this.lockService,
    required this.onUnlocked,
    required this.onSignOut,
  });

  final LockMode mode;
  final String email;
  final LockService lockService;
  final VoidCallback onUnlocked;
  final VoidCallback onSignOut;

  @override
  State<_UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<_UnlockScreen> {
  final _pinCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.mode == LockMode.biometric) {
      _unlockBiometric();
    }
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _unlockBiometric() async {
    final ok = await widget.lockService.authenticateBiometric();
    if (ok) {
      widget.onUnlocked();
    } else if (mounted) {
      setState(() => _error = 'Fingerprint not recognized. Try again.');
    }
  }

  Future<void> _unlockPin() async {
    final ok = await widget.lockService.verifyPin(_pinCtrl.text.trim());
    if (ok) {
      widget.onUnlocked();
    } else if (mounted) {
      setState(() => _error = 'Incorrect 4-digit PIN.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Class Attendance · CR Portal')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: const Color(0xFFEFF6FF),
                    child: Icon(
                      widget.mode == LockMode.biometric
                          ? Icons.fingerprint
                          : Icons.pin_outlined,
                      size: 32,
                      color: AppColors.cobalt,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Unlock CR Session',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Signed in as ${widget.email}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 20),
                  if (widget.mode == LockMode.biometric)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _unlockBiometric,
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Unlock with Fingerprint'),
                      ),
                    )
                  else ...[
                    TextField(
                      controller: _pinCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      obscureText: true,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        labelText: 'Enter 4-Digit PIN',
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _unlockPin,
                        child: const Text('Unlock'),
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.absentText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: widget.onSignOut,
                    child: const Text('Forgot PIN / Switch Account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
