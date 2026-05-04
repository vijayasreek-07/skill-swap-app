import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:skillswap/screens/login_screen.dart';
import 'package:skillswap/screens/role_selection_screen.dart';
import 'package:skillswap/services/auth_service.dart';
import 'package:skillswap/services/seed_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with SingleTickerProviderStateMixin {
  final _pageController = PageController();
  int _currentPage = 0; // 0=email form, 1=phone OTP

  // Form fields
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isLoading = false;
  String _selectedRole = 'Both';
  String _verificationId = '';
  int _otpCountdown = 60;
  Timer? _timer;
  bool _otpSent = false;

  // Validation state
  String _emailError = '';
  String _phoneError = '';
  String _passwordError = '';

  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  static const _purple = Color(0xFF6C63FF);
  static const _pink = Color(0xFFFF6584);

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = Tween<double>(begin: 0, end: 1).animate(_animController);
    _animController.forward();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _animController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  // ── Validation ──────────────────────────────────────────────
  bool _validateEmail(String v) {
    final ok = RegExp(r'^[\w.-]+@[\w.-]+\.\w{2,}$').hasMatch(v);
    setState(() => _emailError = ok ? '' : 'Enter a valid email address');
    return ok;
  }

  bool _validatePhone(String v) {
    final ok = RegExp(r'^\+?[0-9]{10,13}$').hasMatch(v);
    setState(() => _phoneError = ok ? '' : 'Enter valid phone (10-13 digits, optional +)');
    return ok;
  }

  // Password strength: 0-4
  int _passwordStrength(String p) {
    int score = 0;
    if (p.length >= 8) score++;
    if (p.contains(RegExp(r'[A-Z]'))) score++;
    if (p.contains(RegExp(r'[0-9]'))) score++;
    if (p.contains(RegExp(r'[!@#\$%^&*(),.?":{}|<>]'))) score++;
    return score;
  }

  String _strengthLabel(int s) => ['Weak', 'Fair', 'Good', 'Strong', 'Very Strong'][s];
  Color _strengthColor(int s) => [Colors.red, Colors.orange, Colors.yellow.shade700, Colors.lightGreen, Colors.green][s];

  bool _validatePassword(String p) {
    final strength = _passwordStrength(p);
    if (p.length < 8) {
      setState(() => _passwordError = 'Minimum 8 characters');
      return false;
    }
    if (strength < 3) {
      setState(() => _passwordError = 'Add uppercase, number & symbol');
      return false;
    }
    setState(() => _passwordError = '');
    return true;
  }

  // ── Email/Password Register ──────────────────────────────────
  Future<void> _registerWithEmail() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    final password = _passwordController.text;

    if (name.isEmpty) { _showError('Please enter your name'); return; }
    if (!_validateEmail(email)) return;
    if (!_validatePhone(phone)) return;
    if (!_validatePassword(password)) return;

    setState(() => _isLoading = true);
    try {
      await AuthService().register(name: name, email: email, phone: phone, password: password, role: _selectedRole);
      await SeedService.seedSkillsIfEmpty();
      if (!mounted) return;
      _goToSuggestions(name, phone);
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Google Sign-In ───────────────────────────────────────────
  Future<void> _registerWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final googleUser = await GoogleSignIn(clientId: '56570106988-ssejrirma6vcm982b5kim0nnm2t4v43a.apps.googleusercontent.com', scopes: ['email']).signIn();
      if (googleUser == null) { setState(() => _isLoading = false); return; }
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
      final user = userCred.user!;

      // Save to Firestore if new user
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (!doc.exists) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'name': user.displayName ?? 'User',
          'email': user.email ?? '',
          'phone': user.phoneNumber ?? '',
          'role': _selectedRole,
          'credits': 300,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      await SeedService.seedSkillsIfEmpty();
      if (!mounted) return;
      _goToSuggestions(user.displayName ?? 'User', user.phoneNumber ?? '+91');
    } catch (e) {
      _showError(e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Phone OTP ────────────────────────────────────────────────
  Future<void> _sendOtp() async {
    final phone = _phoneController.text.trim();
    if (!_validatePhone(phone)) return;

    setState(() => _isLoading = true);
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone.startsWith('+') ? phone : '+91$phone',
        verificationCompleted: (PhoneAuthCredential credential) async {
          await _linkPhoneCredential(credential);
        },
        verificationFailed: (FirebaseAuthException e) {
          _showError(e.message ?? 'OTP verification failed');
          setState(() => _isLoading = false);
        },
        codeSent: (String verificationId, int? resendToken) {
          setState(() {
            _verificationId = verificationId;
            _otpSent = true;
            _isLoading = false;
          });
          _startCountdown();
          _pageController.nextPage(duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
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
      await _linkPhoneCredential(credential);
    } catch (e) {
      _showError('Invalid OTP. Please try again.');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _linkPhoneCredential(PhoneAuthCredential credential) async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();

    // Sign in with phone
    final userCred = await FirebaseAuth.instance.signInWithCredential(credential);
    final user = userCred.user!;

    await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
      'name': name.isNotEmpty ? name : 'User',
      'email': email,
      'phone': phone,
      'role': _selectedRole,
      'credits': 300,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await SeedService.seedSkillsIfEmpty();
    if (!mounted) return;
    _goToSuggestions(name.isNotEmpty ? name : 'User', phone);
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _otpCountdown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_otpCountdown == 0) {
        t.cancel();
      } else {
        setState(() => _otpCountdown--);
      }
    });
  }

  void _goToSuggestions(String name, String phone) {
    Navigator.pushReplacement(context, MaterialPageRoute(
      builder: (_) => RoleSelectionScreen(name: name, phone: phone),
    ));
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
          child: FadeTransition(
            opacity: _fadeAnim,
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (i) => setState(() => _currentPage = i),
              children: [_buildRegisterPage(), _buildOtpPage()],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegisterPage() {
    final password = _passwordController.text;
    final strength = _passwordStrength(password);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        children: [
          // Header
          const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 48),
          const SizedBox(height: 8),
          const Text('Create Account', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
          const Text('Join the SkillSwap community', style: TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 24),

          // Form card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _field(_nameController, 'Full Name', Icons.person_outlined),
                const SizedBox(height: 12),
                _field(_emailController, 'Email', Icons.email_outlined,
                    keyboard: TextInputType.emailAddress,
                    error: _emailError,
                    onChanged: (v) => _validateEmail(v)),
                const SizedBox(height: 12),
                _field(_phoneController, 'Phone (+91XXXXXXXXXX)', Icons.phone_outlined,
                    keyboard: TextInputType.phone,
                    error: _phoneError,
                    onChanged: (v) => _validatePhone(v)),
                const SizedBox(height: 12),

                // Password field
                TextField(
                  controller: _passwordController,
                  obscureText: !_isPasswordVisible,
                  onChanged: (v) { _validatePassword(v); setState(() {}); },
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

                // Password strength bar
                if (password.isNotEmpty) ...[ 
                  const SizedBox(height: 8),
                  Row(
                    children: List.generate(4, (i) => Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(right: 4),
                        height: 4,
                        decoration: BoxDecoration(
                          color: i < strength ? _strengthColor(strength) : Colors.white24,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    )),
                  ),
                  const SizedBox(height: 4),
                  Text(_strengthLabel(strength),
                      style: TextStyle(color: _strengthColor(strength), fontSize: 12, fontWeight: FontWeight.bold)),
                ],

                const SizedBox(height: 16),

                // Role selector
                const Text('I want to:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: ['Learn', 'Teach', 'Both'].map((role) => Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedRole = role),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _selectedRole == role ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white),
                        ),
                        child: Text(role,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _selectedRole == role ? _purple : Colors.white,
                            fontWeight: FontWeight.bold, fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  )).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Register button
          _gradientButton('Create Account', _isLoading ? null : _registerWithEmail),
          const SizedBox(height: 12),

          // Phone OTP button
          _outlineButton('Continue with Phone OTP', Icons.phone, _isLoading ? null : _sendOtp),
          const SizedBox(height: 12),

          // Google button
          _outlineButton('Continue with Google', Icons.g_mobiledata, _isLoading ? null : _registerWithGoogle),
          const SizedBox(height: 16),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Already have an account? ', style: TextStyle(color: Colors.white70)),
              GestureDetector(
                onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                child: const Text('Login', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, decoration: TextDecoration.underline)),
              ),
            ],
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildOtpPage() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.sms_outlined, color: Colors.white, size: 64),
          const SizedBox(height: 16),
          const Text('Verify Phone', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 8),
          Text('OTP sent to ${_phoneController.text}', style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 32),

          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.3)),
            ),
            child: Column(
              children: [
                TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(color: Colors.white, fontSize: 24, letterSpacing: 8),
                  decoration: InputDecoration(
                    hintText: '------',
                    hintStyle: TextStyle(color: Colors.white.withOpacity(0.4), letterSpacing: 8),
                    counterText: '',
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.15),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 16),
                _gradientButton('Verify OTP', _isLoading ? null : _verifyOtp),
                const SizedBox(height: 12),
                _otpCountdown > 0
                    ? Text('Resend OTP in ${_otpCountdown}s', style: const TextStyle(color: Colors.white70))
                    : TextButton(
                        onPressed: _sendOtp,
                        child: const Text('Resend OTP', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: () => _pageController.previousPage(duration: const Duration(milliseconds: 400), curve: Curves.easeInOut),
            icon: const Icon(Icons.arrow_back, color: Colors.white70),
            label: const Text('Back', style: TextStyle(color: Colors.white70)),
          ),
        ],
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
