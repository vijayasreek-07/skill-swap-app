import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter/foundation.dart';
import 'package:skillswap/screens/home_screen.dart';
import 'package:skillswap/widgets/teach_skill_card.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> with TickerProviderStateMixin {
  static const _geminiKey = 'AIzaSyADUc9K9KwdrZNT5Yigv0RCIjpFyBqcZTc';
  static const _purple = Color(0xFF6C63FF);
  static const _pink = Color(0xFFFF6584);

  final _pageController = PageController();
  int _currentStep = 0;
  int get _totalSteps => _isTeacher ? 7 : 6;
  bool _isTeacher = false; // loaded from Firestore
  bool _isSaving = false;

  // Step controllers
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _bioController = TextEditingController();
  final _interestsController = TextEditingController();

  // State
  Uint8List? _photoBytes;
  String _usernameStatus = ''; // '', 'checking', 'available', 'taken'
  DateTime? _dob;
  String _gender = '';
  String _generatedBio = '';
  bool _isGeneratingBio = false;
  bool _showBioSuggestion = false;
  Timer? _usernameDebounce;

  // Location state
  bool _locationOptionA = true; // true=GPS, false=manual
  bool _isLocating = false;
  double? _lat, _lng;
  String _city = '', _state = '', _country = '';
  final _streetController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _pincodeController = TextEditingController();
  int _radiusKm = 10; // 5, 10, 25

  // Teacher skills state
  final List<TeachSkill> _teachSkills = [];

  static const _masterSkills = [
    'Flutter', 'Python', 'JavaScript', 'React', 'Node.js', 'Java', 'Swift', 'Kotlin',
    'UI/UX Design', 'Figma', 'Photoshop', 'Illustrator', 'Video Editing', 'Photography',
    'Guitar', 'Piano', 'Violin', 'Singing', 'Music Production',
    'Yoga', 'Fitness', 'Cooking', 'Baking', 'Drawing', 'Painting', 'Sketching',
    'English', 'French', 'Spanish', 'Hindi', 'Tamil', 'German', 'Japanese',
    'Data Science', 'Machine Learning', 'SQL', 'Excel', 'Finance', 'Investing',
    'Chess', 'Public Speaking', 'Digital Marketing', 'SEO', 'Content Writing',
  ];

  static const _categories = [
    'Technology', 'Design', 'Music', 'Fitness', 'Art', 'Language',
    'Cooking', 'Finance', 'Games', 'Photography', 'Dance', 'Other',
  ];

  late AnimationController _stepAnim;
  late Animation<double> _stepFade;

  final _genders = ['Male', 'Female', 'Other', 'Prefer not to say'];

  @override
  void initState() {
    super.initState();
    _stepAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _stepFade = CurvedAnimation(parent: _stepAnim, curve: Curves.easeIn);
    _stepAnim.forward();
    _loadExistingName();
  }

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _stepAnim.dispose();
    _pageController.dispose();
    _streetController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _pincodeController.dispose();
    super.dispose();
  }

  Future<void> _loadExistingName() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final data = doc.data() ?? {};
    final name = data['name'] ?? '';
    final role = data['role'] ?? 'Both';
    if (!mounted) return;
    setState(() {
      if (name.isNotEmpty) _nameController.text = name;
      _isTeacher = role == 'Teacher' || role == 'Both';
    });
  }

  // ── Username check ───────────────────────────────────────────
  void _onUsernameChanged(String val) {
    _usernameDebounce?.cancel();
    if (val.trim().isEmpty) { setState(() => _usernameStatus = ''); return; }
    setState(() => _usernameStatus = 'checking');
    _usernameDebounce = Timer(const Duration(milliseconds: 600), () => _checkUsername(val.trim()));
  }

  Future<void> _checkUsername(String username) async {
    if (username.length < 3) {
      setState(() => _usernameStatus = 'short');
      return;
    }
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .where('username', isEqualTo: username)
        .limit(1)
        .get();
    if (!mounted) return;
    setState(() => _usernameStatus = snap.docs.isEmpty ? 'available' : 'taken');
  }

  // ── Photo picker ─────────────────────────────────────────────
  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _photoBytes = bytes);
  }

  // ── DOB picker ───────────────────────────────────────────────
  Future<void> _pickDob() async {
    final now = DateTime.now();
    final minAge = DateTime(now.year - 13, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(2000),
      firstDate: DateTime(1920),
      lastDate: minAge,
      helpText: 'Select Date of Birth',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: _purple),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _dob = picked);
  }

  String get _dobDisplay {
    if (_dob == null) return 'Select date of birth';
    return '${_dob!.day}/${_dob!.month}/${_dob!.year}';
  }

  int? get _age {
    if (_dob == null) return null;
    final now = DateTime.now();
    int age = now.year - _dob!.year;
    if (now.month < _dob!.month || (now.month == _dob!.month && now.day < _dob!.day)) age--;
    return age;
  }

  // ── GPS Location ─────────────────────────────────────────────
  Future<void> _useMyLocation() async {
    setState(() => _isLocating = true);
    try {
      if (kIsWeb) {
        // Web geolocation via geolocator
        bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) { _showSnack('Location services are disabled.'); setState(() => _isLocating = false); return; }
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
          if (permission == LocationPermission.denied) { _showSnack('Location permission denied.'); setState(() => _isLocating = false); return; }
        }
      }
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium));
      _lat = pos.latitude;
      _lng = pos.longitude;

      // Reverse geocode
      try {
        final placemarks = await placemarkFromCoordinates(pos.latitude, pos.longitude);
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          setState(() {
            _city = p.locality ?? p.subAdministrativeArea ?? '';
            _state = p.administrativeArea ?? '';
            _country = p.country ?? '';
            _cityController.text = _city;
            _stateController.text = _state;
          });
        }
      } catch (_) {}
      setState(() => _isLocating = false);
    } catch (e) {
      _showSnack('Could not get location. Please enter manually.');
      setState(() { _isLocating = false; _locationOptionA = false; });
    }
  }

  String get _locationDisplay {
    if (_lat != null && _lng != null) {
      final parts = [_city, _state, _country].where((s) => s.isNotEmpty).toList();
      return parts.isNotEmpty ? parts.join(', ') : '${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)}';
    }
    return '';
  }

  // ── Gemini bio ───────────────────────────────────────────────
  Future<void> _generateBio() async {
    final name = _nameController.text.trim();
    final interests = _interestsController.text.trim();
    if (name.isEmpty) { _showSnack('Enter your name first'); return; }

    setState(() { _isGeneratingBio = true; _showBioSuggestion = false; });
    try {
      final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: _geminiKey);
      final prompt = 'Write a friendly 2-sentence SkillSwap profile bio for someone named $name'
          '${interests.isNotEmpty ? ' who is interested in $interests' : ''}. Keep it under 150 characters. No quotes, just plain text.';
      final response = await model.generateContent([Content.text(prompt)]);
      final bio = response.text?.trim() ?? '';
      setState(() {
        _generatedBio = bio.isNotEmpty ? bio : 'Passionate learner and teacher on SkillSwap. Always eager to share knowledge and grow!';
        _isGeneratingBio = false;
        _showBioSuggestion = true;
      });
    } catch (_) {
      setState(() {
        _generatedBio = 'Passionate learner and teacher on SkillSwap. Always eager to share knowledge and grow!';
        _isGeneratingBio = false;
        _showBioSuggestion = true;
      });
    }
  }

  // ── Navigation ───────────────────────────────────────────────
  void _nextStep() {
    if (!_validateCurrentStep()) return;
    if (_currentStep < _totalSteps - 1) {
      _pageController.nextPage(duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
      setState(() => _currentStep++);
      _stepAnim.reset();
      _stepAnim.forward();
    } else {
      _saveProfile();
    }
  }

  void _prevStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(duration: const Duration(milliseconds: 400), curve: Curves.easeInOut);
      setState(() => _currentStep--);
    }
  }

  bool _validateCurrentStep() {
    switch (_currentStep) {
      case 0:
        if (_nameController.text.trim().isEmpty) { _showSnack('Please enter your full name'); return false; }
        return true;
      case 1:
        if (_usernameController.text.trim().isEmpty) { _showSnack('Please enter a username'); return false; }
        if (_usernameStatus == 'taken') { _showSnack('Username is already taken'); return false; }
        if (_usernameStatus == 'short') { _showSnack('Username must be at least 3 characters'); return false; }
        if (_usernameStatus == 'checking') { _showSnack('Please wait while we check username availability'); return false; }
        return true;
      case 2: return true; // photo optional
      case 3:
        if (_dob == null) { _showSnack('Please select your date of birth'); return false; }
        if ((_age ?? 0) < 13) { _showSnack('You must be at least 13 years old'); return false; }
        if (_gender.isEmpty) { _showSnack('Please select your gender'); return false; }
        return true;
      case 4: return true; // bio optional
      case 5:
        if (_locationOptionA && _lat == null) { _showSnack('Please get your location or switch to manual entry'); return false; }
        if (!_locationOptionA && _cityController.text.trim().isEmpty) { _showSnack('Please enter your city'); return false; }
        return true;
      case 6: return true; // teacher skills optional
      default: return true;
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _isSaving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      String photoUrl = '';
      // On web, store base64 or skip Firebase Storage (no storage package added)
      // For now store as empty — can be extended with Firebase Storage
      if (_photoBytes != null) {
        // Store photo as base64 data URL for web
        // In production, upload to Firebase Storage
        photoUrl = 'data:image/jpeg;base64,${_encodeBase64(_photoBytes!)}';
      }

      // Resolve city from manual input if GPS not used
      final cityName = _locationOptionA ? _city : _cityController.text.trim();
      final stateName = _locationOptionA ? _state : _stateController.text.trim();

      // If manual, try to geocode to get lat/lng
      if (!_locationOptionA && _lat == null && cityName.isNotEmpty) {
        try {
          final locations = await locationFromAddress('$cityName, $stateName');
          if (locations.isNotEmpty) { _lat = locations.first.latitude; _lng = locations.first.longitude; }
        } catch (_) {}
      }

      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'name': _nameController.text.trim(),
        'username': _usernameController.text.trim(),
        'bio': _bioController.text.trim(),
        'dob': _dob?.toIso8601String(),
        'age': _age,
        'gender': _gender,
        'photoUrl': photoUrl,
        'location': cityName,
        'city': cityName,
        'state': stateName,
        'country': _country,
        'street': _streetController.text.trim(),
        'pincode': _pincodeController.text.trim(),
        'radiusKm': _radiusKm,
        if (_lat != null && _lng != null) 'geoPoint': GeoPoint(_lat!, _lng!),
        'profileComplete': true,
        if (_isTeacher) 'teachSkills': _teachSkills.map((s) => s.toMap()).toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
    } catch (e) {
      _showSnack('Failed to save profile: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _encodeBase64(Uint8List bytes) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    final result = StringBuffer();
    for (int i = 0; i < bytes.length; i += 3) {
      final b0 = bytes[i];
      final b1 = i + 1 < bytes.length ? bytes[i + 1] : 0;
      final b2 = i + 2 < bytes.length ? bytes[i + 2] : 0;
      result.write(chars[(b0 >> 2) & 0x3F]);
      result.write(chars[((b0 << 4) | (b1 >> 4)) & 0x3F]);
      result.write(i + 1 < bytes.length ? chars[((b1 << 2) | (b2 >> 6)) & 0x3F] : '=');
      result.write(i + 2 < bytes.length ? chars[b2 & 0x3F] : '=');
    }
    return result.toString();
  }

  void _showSnack(String msg) {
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
          child: Column(
            children: [
              _buildHeader(),
              _buildProgressBar(),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildStep0Name(),
                    _buildStep1Username(),
                    _buildStep2Photo(),
                    _buildStep3DobGender(),
                    _buildStep4Bio(),
                    _buildStep5Location(),
                    if (_isTeacher) _buildStep6TeacherSkills(),
                  ],
                ),
              ),
              _buildNavButtons(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final titles = ['Your Name', 'Choose Username', 'Profile Photo', 'About You', 'Your Bio', 'Your Location', 'Skills You Teach'];
    final subtitles = [
      'What should we call you?',
      'Pick a unique username',
      'Add a profile picture',
      'Tell us a bit about yourself',
      'Write a short bio',
      'Where are you based?',
      'Add up to 5 skills you can teach',
    ];
    final idx = _currentStep.clamp(0, titles.length - 1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: Column(
        children: [
          Row(
            children: [
              if (_currentStep > 0)
                GestureDetector(
                  onTap: _prevStep,
                  child: const Icon(Icons.arrow_back_ios, color: Colors.white, size: 20),
                ),
              const Spacer(),
              Text('${_currentStep + 1} / $_totalSteps',
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 8),
          FadeTransition(
            opacity: _stepFade,
            child: Column(
              children: [
                Text(titles[idx],
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 4),
                Text(subtitles[idx],
                    style: const TextStyle(color: Colors.white70, fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(
        children: List.generate(_totalSteps, (i) => Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            height: 4,
            decoration: BoxDecoration(
              color: i <= _currentStep ? Colors.white : Colors.white24,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        )),
      ),
    );
  }

  Widget _buildNavButtons() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: SizedBox(
        width: double.infinity,
        height: 52,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Colors.white, Color(0xFFE8E6FF)]),
            borderRadius: BorderRadius.circular(14),
          ),
          child: ElevatedButton(
            onPressed: _isSaving ? null : _nextStep,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent, shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: _isSaving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: _purple, strokeWidth: 2))
                : Text(_currentStep == _totalSteps - 1 ? 'Complete Setup ✓' : 'Continue →',
                    style: const TextStyle(color: _purple, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
      ),
    );
  }

  // ── Step 0: Name ─────────────────────────────────────────────
  Widget _buildStep0Name() {
    return _stepContainer(
      child: Column(
        children: [
          const Icon(Icons.person_rounded, color: Colors.white, size: 64),
          const SizedBox(height: 24),
          _glassField(_nameController, 'Full Name', Icons.person_outlined),
        ],
      ),
    );
  }

  // ── Step 1: Username ─────────────────────────────────────────
  Widget _buildStep1Username() {
    return _stepContainer(
      child: Column(
        children: [
          const Icon(Icons.alternate_email, color: Colors.white, size: 64),
          const SizedBox(height: 24),
          TextField(
            controller: _usernameController,
            onChanged: _onUsernameChanged,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Username',
              labelStyle: const TextStyle(color: Colors.white70),
              prefixIcon: const Icon(Icons.alternate_email, color: Colors.white70),
              suffixIcon: _buildUsernameIcon(),
              filled: true,
              fillColor: Colors.white.withOpacity(0.15),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 8),
          _buildUsernameStatus(),
        ],
      ),
    );
  }

  Widget _buildUsernameIcon() {
    switch (_usernameStatus) {
      case 'checking': return const SizedBox(width: 20, height: 20,
          child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70)));
      case 'available': return const Icon(Icons.check_circle, color: Colors.greenAccent);
      case 'taken': return const Icon(Icons.cancel, color: Colors.redAccent);
      default: return const SizedBox.shrink();
    }
  }

  Widget _buildUsernameStatus() {
    String msg = '';
    Color color = Colors.white70;
    switch (_usernameStatus) {
      case 'available': msg = '✓ Username is available!'; color = Colors.greenAccent; break;
      case 'taken': msg = '✗ Username is already taken'; color = Colors.redAccent; break;
      case 'short': msg = 'Username must be at least 3 characters'; color = Colors.orangeAccent; break;
      case 'checking': msg = 'Checking availability...'; break;
      default: return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(msg, style: TextStyle(color: color, fontSize: 13)),
    );
  }

  // ── Step 2: Photo ─────────────────────────────────────────────
  Widget _buildStep2Photo() {
    return _stepContainer(
      child: Column(
        children: [
          GestureDetector(
            onTap: _pickPhoto,
            child: Stack(
              children: [
                Container(
                  width: 140, height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.2),
                    border: Border.all(color: Colors.white, width: 3),
                    image: _photoBytes != null
                        ? DecorationImage(image: MemoryImage(_photoBytes!), fit: BoxFit.cover)
                        : null,
                  ),
                  child: _photoBytes == null
                      ? const Icon(Icons.person, color: Colors.white, size: 64)
                      : null,
                ),
                Positioned(
                  bottom: 4, right: 4,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: _purple, shape: BoxShape.circle),
                    child: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _outlineButton('Choose from Gallery', Icons.photo_library, _pickPhoto),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => _nextStep(),
            child: const Text('Skip for now', style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
    );
  }

  // ── Step 3: DOB + Gender ──────────────────────────────────────
  Widget _buildStep3DobGender() {
    return _stepContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.cake_rounded, color: Colors.white, size: 48),
          const SizedBox(height: 20),

          // DOB picker
          GestureDetector(
            onTap: _pickDob,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today, color: Colors.white70),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(_dobDisplay,
                        style: TextStyle(color: _dob != null ? Colors.white : Colors.white54, fontSize: 15)),
                  ),
                  if (_age != null)
                    Text('Age: $_age', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          const Text('Gender', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _genders.map((g) => GestureDetector(
              onTap: () => setState(() => _gender = g),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: _gender == g ? Colors.white : Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _gender == g ? Colors.white : Colors.white38),
                ),
                child: Text(g,
                    style: TextStyle(
                      color: _gender == g ? _purple : Colors.white,
                      fontWeight: FontWeight.bold, fontSize: 13,
                    )),
              ),
            )).toList(),
          ),
        ],
      ),
    );
  }

  // ── Step 4: Bio ───────────────────────────────────────────────
  Widget _buildStep4Bio() {
    return _stepContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.edit_note_rounded, color: Colors.white, size: 48),
          const SizedBox(height: 16),

          // Interests field (used for Gemini prompt)
          _glassField(_interestsController, 'Your interests (e.g. Flutter, Music, Cooking)', Icons.interests),
          const SizedBox(height: 12),

          // Bio field
          TextField(
            controller: _bioController,
            maxLines: 4,
            maxLength: 200,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Short Bio',
              labelStyle: const TextStyle(color: Colors.white70),
              prefixIcon: const Icon(Icons.info_outline, color: Colors.white70),
              counterStyle: const TextStyle(color: Colors.white54),
              filled: true,
              fillColor: Colors.white.withOpacity(0.15),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 8),

          // Generate with AI button
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton.icon(
              onPressed: _isGeneratingBio ? null : _generateBio,
              icon: _isGeneratingBio
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome, color: Colors.amber, size: 18),
              label: Text(_isGeneratingBio ? 'Generating...' : 'Generate with AI',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.amber),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),

          // AI suggestion card
          if (_showBioSuggestion) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.withOpacity(0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.auto_awesome, color: Colors.amber, size: 16),
                      SizedBox(width: 6),
                      Text('AI Suggestion', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(_generatedBio, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.5)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            setState(() { _bioController.text = _generatedBio; _showBioSuggestion = false; });
                          },
                          icon: const Icon(Icons.check, size: 16, color: Colors.greenAccent),
                          label: const Text('Accept', style: TextStyle(color: Colors.greenAccent, fontSize: 13)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.greenAccent),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _generateBio,
                          icon: const Icon(Icons.refresh, size: 16, color: Colors.white70),
                          label: const Text('Regenerate', style: TextStyle(color: Colors.white70, fontSize: 13)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.white38),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Step 5: Location ─────────────────────────────────────────────
  Widget _buildStep5Location() {
    return _stepContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_on_rounded, color: Colors.white, size: 48),
          const SizedBox(height: 16),

          // Option toggle
          Container(
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                _locTab('Use My Location', Icons.gps_fixed, _locationOptionA, () => setState(() => _locationOptionA = true)),
                _locTab('Enter Manually', Icons.edit_location_alt, !_locationOptionA, () => setState(() => _locationOptionA = false)),
              ],
            ),
          ),
          const SizedBox(height: 20),

          if (_locationOptionA) ...[
            // GPS option
            GestureDetector(
              onTap: _isLocating ? null : _useMyLocation,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _lat != null ? Colors.green.withOpacity(0.2) : Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _lat != null ? Colors.greenAccent : Colors.white38),
                ),
                child: Row(
                  children: [
                    _isLocating
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : Icon(_lat != null ? Icons.check_circle : Icons.gps_fixed,
                            color: _lat != null ? Colors.greenAccent : Colors.white, size: 28),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_isLocating ? 'Getting location...' : _lat != null ? 'Location detected!' : 'Tap to use GPS',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                          if (_locationDisplay.isNotEmpty)
                            Text(_locationDisplay, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            // Manual entry
            _glassField(_streetController, 'Street Address (optional)', Icons.home_outlined),
            const SizedBox(height: 10),
            _glassField(_cityController, 'City *', Icons.location_city),
            const SizedBox(height: 10),
            _glassField(_stateController, 'State / Province', Icons.map_outlined),
            const SizedBox(height: 10),
            _glassField(_pincodeController, 'Pincode / ZIP', Icons.pin_drop_outlined),
          ],

          const SizedBox(height: 24),

          // Radius preference
          const Text('Offline Session Radius', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 4),
          const Text('How far are you willing to travel for in-person sessions?',
              style: TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 12),
          Row(
            children: [5, 10, 25].map((km) => Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _radiusKm = km),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: _radiusKm == km ? Colors.white : Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _radiusKm == km ? Colors.white : Colors.white38),
                  ),
                  child: Column(
                    children: [
                      Text('${km}km', style: TextStyle(
                        color: _radiusKm == km ? const Color(0xFF6C63FF) : Colors.white,
                        fontWeight: FontWeight.bold, fontSize: 16,
                      )),
                      Text(km == 5 ? 'Nearby' : km == 10 ? 'Local' : 'Regional',
                          style: TextStyle(color: _radiusKm == km ? Colors.grey : Colors.white54, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            )).toList(),
          ),
        ],
      ),
    );
  }

  Widget _locTab(String label, IconData icon, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: active ? const Color(0xFF6C63FF) : Colors.white70),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(
                color: active ? const Color(0xFF6C63FF) : Colors.white70,
                fontWeight: FontWeight.bold, fontSize: 12,
              )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepContainer({required Widget child}) {
    return FadeTransition(
      opacity: _stepFade,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        child: child,
      ),
    );
  }

  Widget _glassField(TextEditingController ctrl, String label, IconData icon) {
    return TextField(
      controller: ctrl,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        prefixIcon: Icon(icon, color: Colors.white70),
        filled: true,
        fillColor: Colors.white.withOpacity(0.15),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
  }

  Widget _outlineButton(String label, IconData icon, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white),
        label: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Colors.white),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  // ── Step 6: Teacher Skills ───────────────────────────────────────
  Widget _buildStep6TeacherSkills() {
    return _stepContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${_teachSkills.length}/5 skills added',
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
              if (_teachSkills.length < 5)
                GestureDetector(
                  onTap: _addTeachSkill,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.add, color: _purple, size: 16),
                        SizedBox(width: 4),
                        Text('Add Skill', style: TextStyle(color: _purple, fontWeight: FontWeight.bold, fontSize: 13)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_teachSkills.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24),
              ),
              child: const Center(
                child: Column(
                  children: [
                    Icon(Icons.cast_for_education_outlined, color: Colors.white54, size: 48),
                    SizedBox(height: 12),
                    Text('No skills added yet', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text('Tap "Add Skill" to add skills you can teach',
                        style: TextStyle(color: Colors.white54, fontSize: 12), textAlign: TextAlign.center),
                  ],
                ),
              ),
            )
          else
            ...List.generate(_teachSkills.length, (i) => TeachSkillCard(
              key: ValueKey(i),
              skill: _teachSkills[i],
              index: i,
              categories: _categories,
              masterSkills: _masterSkills,
              geminiKey: _geminiKey,
              onDelete: () => setState(() => _teachSkills.removeAt(i)),
              onChanged: () => setState(() {}),
            )),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _nextStep,
            child: const Text('Skip for now →', style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
    );
  }

  void _addTeachSkill() {
    if (_teachSkills.length >= 5) { _showSnack('Maximum 5 skills allowed'); return; }
    setState(() => _teachSkills.add(TeachSkill()));
  }
}
