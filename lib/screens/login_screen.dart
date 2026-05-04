import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';
import 'package:skillswap/screens/home_screen.dart';
import 'package:skillswap/screens/register_screen.dart';
import 'package:skillswap/services/auth_service.dart';
import 'package:skillswap/services/seed_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  // Controllers
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();

  // State
  bool _isEmailMode = true; // toggle: email vs phone
  bool _isPasswordVisible = false;
  bool _isLoading = false;
  bool _rememberMe = false;
  bool _otpSent = false;
  bool _biometricAvailable = false;
  String _verificationId = '';
  int _otpCountdown = 60;
  Timer? _timer;

  // Error states
  String _emailError = '';
  String _phoneError = '';
  String _passwordError = '';

  late AnimationController _animController;
  late Animation<Offset> _slideAnim;
  late Animation<double> _fadeAnim;

  static const _purple = Color(0xFF6C63FF);
  static const _pink = Color(0xFFFF6584);
  static const _prefEmail = 'saved_email';
  static const _prefRemember = 'remember_me';

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
    _slideAnim = Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero)
        .animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));
    _fadeAnim = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _animController, curve: Curves.easeIn));
    _animController.forward();
    _loadSavedCredentials();
    _checkBiometric();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _animController.dispose();
    super.dispose();
  }

  // ── Remember Me ──────────────────────────────────────────────
  Future<void> _loadSavedCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(const Duration(seconds: 2));
      final savedEmail = prefs.getString(_prefEmail) ?? '';
      final remember = prefs.getBool(_prefRemember) ?? false;
      if (remember && savedEmail.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() {
              _emailController.text = savedEmail;
              _emailController.selection = TextSelection.fromPosition(
                TextPosition(offset: savedEmail.length),
              );
              _rememberMe = true;
            });
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _saveCredentials(String email) async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(const Duration(seconds: 2));
      if (_rememberMe) {
        await prefs.setString(_prefEmail, email);
        await prefs.setBool(_prefRemember, true);
      } else {
        await prefs.remove(_prefEmail);
        await prefs.setBool(_prefRemember, false);
      }
    } catch (_) {}
  }

  // ── Biometric ────────────────────────────────────────────────
  Future<void> _checkBiometric() async {
    if (kIsWeb) return; // biometric not supported on web
    try {
      final auth = LocalAuthentication();
      final available = await auth.canCheckBiometrics;
      final supported = await auth.isDeviceSupported();
      setState(() => _biometricAvailable = available && supported);
    } catch (_) {}
  }

  Future<void> _loginWithBiometric() async {
    if (kIsWeb) {
      _showError('Biometric login is not supported on web browsers.');
      return;
    }
    try {
      final auth = LocalAuthentication();
      final authenticated = await auth.authenticate(
        localizedReason: 'Authenticate to login to SkillSwap',
      );
      if (!authenticated) return;

      // Use saved email to sign in silently via Firebase
      final prefs = await SharedPreferences.getInstance();
      final savedEmail = prefs.getString(_prefEmail) ?? '';
      if (savedEmail.isEmpty) {
        _showError('No saved account found. Please login with email first.');
        return;
      }
      // Firebase doesn't support passwordless biometric re-auth directly,
      // so we check if user is already signed in
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await _onLoginSuccess();
      } else {
        _showError('Please login with email/password first to enable biometric login.');
      }
    } catch (e) {
      _showError('Biometric authentication failed.');
    }
  }

  // ── Email Login ──────────────────────────────────────────────
  Future<void> _loginWithEmail() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty) { setState(() => _emailError = 'Enter your email'); return; }
    if (!RegExp(r'^[\w.-]+@[\w.-]+\.\w{2,}$').hasMatch(email)) {
      setState(() => _emailError = 'Enter a valid email'); return;
    }
    if (password.isEmpty) { setState(() => _passwordError = 'Enter your password'); return; }

    setState(() { _emailError = ''; _passwordError = ''; _isLoading = true; });
    try {
      await AuthService().login(email, password);
      await _saveCredentials(email);
      await SeedService.seedSkillsIfEmpty();
      await _onLoginSuccess();
    } on FirebaseAuthException catch (e) {
      setState(() {
        switch (e.code) {
          case 'user-not-found': _emailError = 'No account found with this email'; break;
          case 'wrong-password': _passwordError = 'Incorrect password'; break;
          case 'invalid-email': _emailError = 'Invalid email format'; break;
          case 'user-disabled': _emailError = 'This account has been disabled'; break;
          case 'too-many-requests': _passwordError = 'Too many attempts. Try again later'; break;
          default: _passwordError = e.message ?? 'Login failed';
        }
      });
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Phone OTP Login ──────────────────────────────────────────
  Future<void> _sendOtp() async {
    final phone = _phoneController.text.trim();
    if (phone.isEmpty) { setState(() => _phoneError = 'Enter your phone number'); return; }
    if (!RegExp(r'^\+?[0-9]{10,13}$').hasMatch(phone)) {
      setState(() => _phoneError = 'Enter valid phone (e.g. +919876543210)'); return;
    }
    setState(() { _phoneError = ''; _isLoading = true; });
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone.startsWith('+') ? phone : '+91$phone',
        verificationCompleted: (credential) async {
          await FirebaseAuth.instance.signInWithCredential(credential);
          await _onLoginSuccess();
        },
        verificationFailed: (e) {
          _showError(e.message ?? 'Phone verification failed');
          setState(() => _isLoading = false);
        },
        codeSent: (verificationId, _) {
          setState(() { _verificationId = verificationId; _otpSent = true; _isLoading = false; });
          _startCountdown();
        },
        codeAutoRetrievalTimeout: (verificationId) => _verificationId = verificationId,
      );
    } catch (e) {
      _showError(e.toString());
      setState(() => _isLoading = false);
    }
  }

  Future<void> _verifyOtp() async {
    final otp = _otpController.text.trim();
    if (otp.length != 6) { _showError('Enter 6-digit OTP'); return; }
    setState(() => _isLoading = true);
    try {
      final credential = PhoneAuthProvider.credential(verificationId: _verificationId, smsCode: otp);
      await FirebaseAuth.instance.signInWithCredential(credential);
      await SeedService.seedSkillsIfEmpty();
      await _onLoginSuccess();
    } on FirebaseAuthException catch (e) {
      _showError(e.code == 'invalid-verification-code' ? 'Invalid OTP. Please try again.' : e.message ?? 'OTP verification failed');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _otpCountdown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_otpCountdown == 0) t.cancel();
      else setState(() => _otpCountdown--);
    });
  }

  // ── Google Login ─────────────────────────────────────────────
  Future<void> _loginWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final googleUser = await GoogleSignIn(
        clientId: '56570106988-ssejrirma6vcm982b5kim0nnm2t4v43a.apps.googleusercontent.com',
        scopes: ['email'],
      ).signIn();
      if (googleUser == null) { setState(() => _isLoading = false); return; }
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
      final user = userCred.user!;
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (!doc.exists) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'name': user.displayName ?? 'User',
          'email': user.email ?? '',
          'phone': user.phoneNumber ?? '',
          'role': 'Both',
          'credits': 300,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await SeedService.seedSkillsIfEmpty();
      await _onLoginSuccess();
    } on FirebaseAuthException catch (e) {
      _showError(e.message ?? 'Google sign-in failed');
    } catch (e) {
      _showError('Google sign-in failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Forgot Password ──────────────────────────────────────────
  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _emailError = 'Enter your email first');
      return;
    }
    if (!RegExp(r'^[\w.-]+@[\w.-]+\.\w{2,}$').hasMatch(email)) {
      setState(() => _emailError = 'Enter a valid email');
      return;
    }
    setState(() => _isLoading = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Email Sent! ✉️'),
          content: Text('Password reset link sent to $email. Check your inbox.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
        ),
      );
    } on FirebaseAuthException catch (e) {
      _showError(e.code == 'user-not-found' ? 'No account found with this email.' : e.message ?? 'Failed to send reset email');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── On Login Success: fetch Gemini history ───────────────────
  Future<void> _onLoginSuccess() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      // Fetch Gemini conversation history from Firestore
      try {
        final historySnap = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('ai_history')
            .orderBy('createdAt', descending: false)
            .limit(20)
            .get();

        final history = historySnap.docs.map((d) => d.data()).toList();
        debugPrint('[Gemini] Restored ${history.length} messages from history');
        // History is available for use in AI chat screen
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
    );
  }

  // ── Build ────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_purple, Color(0xFF9C8FFF), _pink],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: Column(
                    children: [
                      const SizedBox(height: 20),
                      // Logo
                      Container(
                        height: 90, width: 90,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: Colors.white.withOpacity(0.4), width: 2),
                        ),
                        child: const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 52),
                      ),
                      const SizedBox(height: 12),
                      const Text('SkillSwap', style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.white)),
                      const Text('Learn. Teach. Grow.', style: TextStyle(fontSize: 15, color: Colors.white70)),
                      const SizedBox(height: 28),

                      // Email / Phone toggle
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            _toggleTab('Email', Icons.email_outlined, _isEmailMode, () => setState(() { _isEmailMode = true; _otpSent = false; })),
                            _toggleTab('Phone', Icons.phone_outlined, !_isEmailMode, () => setState(() { _isEmailMode = false; _otpSent = false; })),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Form card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white.withOpacity(0.3)),
                        ),
                        child: _isEmailMode ? _buildEmailForm() : _buildPhoneForm(),
                      ),
                      const SizedBox(height: 16),

                      // Google button
                      _outlineButton('Continue with Google', Icons.g_mobiledata, _isLoading ? null : _loginWithGoogle),
                      const SizedBox(height: 12),

                      // Biometric button (hidden on web)
                      if (!kIsWeb && _biometricAvailable)
                        _outlineButton('Login with Biometric', Icons.fingerprint, _isLoading ? null : _loginWithBiometric),

                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text("Don't have an account? ", style: TextStyle(color: Colors.white70)),
                          GestureDetector(
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                            child: const Text('Register', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, decoration: TextDecoration.underline)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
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

  Widget _buildEmailForm() {
    return Column(
      children: [
        _field(_emailController, 'Email', Icons.email_outlined,
            keyboard: TextInputType.emailAddress,
            error: _emailError,
            onChanged: (_) => setState(() => _emailError = '')),
        const SizedBox(height: 12),
        TextField(
          controller: _passwordController,
          obscureText: !_isPasswordVisible,
          onChanged: (_) => setState(() => _passwordError = ''),
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Password',
            labelStyle: const TextStyle(color: Colors.white70),
            prefixIcon: const Icon(Icons.lock_outlined, color: Colors.white70),
            suffixIcon: IconButton(
              icon: Icon(_isPasswordVisible ? Icons.visibility : Icons.visibility_off, color: Colors.white70),
              onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
            ),
            errorText: _passwordError.isEmpty ? null : _passwordError,
            errorStyle: const TextStyle(color: Colors.yellow),
            filled: true,
            fillColor: Colors.white.withOpacity(0.15),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 8),

        // Remember Me + Forgot Password row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 24, height: 24,
                  child: Checkbox(
                    value: _rememberMe,
                    onChanged: (v) => setState(() => _rememberMe = v ?? false),
                    fillColor: WidgetStateProperty.resolveWith((s) =>
                        s.contains(WidgetState.selected) ? Colors.white : Colors.transparent),
                    checkColor: _purple,
                    side: const BorderSide(color: Colors.white70),
                  ),
                ),
                const SizedBox(width: 6),
                const Text('Remember Me', style: TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            ),
            TextButton(
              onPressed: _isLoading ? null : _forgotPassword,
              child: const Text('Forgot Password?', style: TextStyle(color: Colors.white70, fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _gradientButton('Login', _isLoading ? null : _loginWithEmail),
      ],
    );
  }

  Widget _buildPhoneForm() {
    if (!_otpSent) {
      return Column(
        children: [
          _field(_phoneController, 'Phone (+91XXXXXXXXXX)', Icons.phone_outlined,
              keyboard: TextInputType.phone,
              error: _phoneError,
              onChanged: (_) => setState(() => _phoneError = '')),
          const SizedBox(height: 16),
          _gradientButton('Send OTP', _isLoading ? null : _sendOtp),
        ],
      );
    }
    return Column(
      children: [
        Text('OTP sent to ${_phoneController.text}', style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 12),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 8),
          decoration: InputDecoration(
            hintText: '------',
            hintStyle: TextStyle(color: Colors.white.withOpacity(0.4), letterSpacing: 8),
            counterText: '',
            filled: true,
            fillColor: Colors.white.withOpacity(0.15),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 12),
        _gradientButton('Verify OTP', _isLoading ? null : _verifyOtp),
        const SizedBox(height: 8),
        _otpCountdown > 0
            ? Text('Resend OTP in ${_otpCountdown}s', style: const TextStyle(color: Colors.white70, fontSize: 13))
            : TextButton(
                onPressed: _sendOtp,
                child: const Text('Resend OTP', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
        TextButton(
          onPressed: () => setState(() { _otpSent = false; _otpController.clear(); }),
          child: const Text('← Change Number', style: TextStyle(color: Colors.white70)),
        ),
      ],
    );
  }

  Widget _toggleTab(String label, IconData icon, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: active ? _purple : Colors.white70),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: active ? _purple : Colors.white70, fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController ctrl, String label, IconData icon, {
    TextInputType keyboard = TextInputType.text,
    String error = '',
    Function(String)? onChanged,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboard,
      onChanged: onChanged,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        prefixIcon: Icon(icon, color: Colors.white70),
        errorText: error.isEmpty ? null : error,
        errorStyle: const TextStyle(color: Colors.yellow),
        filled: true,
        fillColor: Colors.white.withOpacity(0.15),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
  }

  Widget _gradientButton(String label, VoidCallback? onTap) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: onTap == null
              ? const LinearGradient(colors: [Colors.grey, Colors.grey])
              : const LinearGradient(colors: [Colors.white, Color(0xFFE8E6FF)]),
          borderRadius: BorderRadius.circular(14),
        ),
        child: ElevatedButton(
          onPressed: onTap,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent, shadowColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: _isLoading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: _purple, strokeWidth: 2))
              : Text(label, style: const TextStyle(color: _purple, fontWeight: FontWeight.bold, fontSize: 16)),
        ),
      ),
    );
  }

  Widget _outlineButton(String label, IconData icon, VoidCallback? onTap) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white),
        label: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Colors.white),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}
