import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:skillswap/screens/skill_suggestions_screen.dart';

class RoleSelectionScreen extends StatefulWidget {
  final String name;
  final String phone;
  const RoleSelectionScreen({super.key, required this.name, required this.phone});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> with TickerProviderStateMixin {
  static const _geminiKey = 'AIzaSyADUc9K9KwdrZNT5Yigv0RCIjpFyBqcZTc';
  static const _purple = Color(0xFF6C63FF);
  static const _pink = Color(0xFFFF6584);

  String? _selectedRole;
  String _geminiMessage = '';
  bool _isLoadingMessage = false;
  bool _isSaving = false;
  String _typewriterText = '';
  Timer? _typewriterTimer;

  // Card animation controllers
  late List<AnimationController> _cardControllers;
  late List<Animation<double>> _cardAnims;

  final _roles = [
    _RoleData(
      role: 'Learner',
      icon: Icons.school_rounded,
      colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)],
      benefits: ['Access 20+ skills', 'Learn at your pace', 'Book sessions easily', '300 starter credits'],
    ),
    _RoleData(
      role: 'Teacher',
      icon: Icons.cast_for_education_rounded,
      colors: [Color(0xFFFF6584), Color(0xFFFFB347)],
      benefits: ['Earn credits by teaching', 'Set your schedule', 'Build your reputation', 'Grow your network'],
    ),
    _RoleData(
      role: 'Both',
      icon: Icons.swap_horiz_rounded,
      colors: [Color(0xFF11998E), Color(0xFF38EF7D)],
      benefits: ['Learn & teach', 'Maximum flexibility', 'Double the opportunities', 'Full platform access'],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _cardControllers = List.generate(3, (i) =>
        AnimationController(vsync: this, duration: const Duration(milliseconds: 600)));
    _cardAnims = _cardControllers.map((c) =>
        CurvedAnimation(parent: c, curve: Curves.elasticOut)).toList();

    // Stagger card animations
    for (int i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: 200 * i), () {
        if (mounted) _cardControllers[i].forward();
      });
    }
  }

  @override
  void dispose() {
    for (final c in _cardControllers) { c.dispose(); }
    _typewriterTimer?.cancel();
    super.dispose();
  }

  Future<void> _onRoleSelected(String role) async {
    setState(() {
      _selectedRole = role;
      _geminiMessage = '';
      _typewriterText = '';
      _isLoadingMessage = true;
    });
    _typewriterTimer?.cancel();

    try {
      final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: _geminiKey);
      final response = await model.generateContent([
        Content.text(
          'The user selected $role on SkillSwap. Give a 2-sentence motivational message for this role. Be warm and encouraging. No formatting, just plain text.',
        ),
      ]);
      final message = response.text?.trim() ?? _fallbackMessage(role);
      setState(() => _isLoadingMessage = false);
      _startTypewriter(message);
    } catch (_) {
      setState(() => _isLoadingMessage = false);
      _startTypewriter(_fallbackMessage(role));
    }
  }

  String _fallbackMessage(String role) {
    switch (role) {
      case 'Learner': return 'Every expert was once a beginner. Your journey to mastering new skills starts today — embrace every lesson with curiosity!';
      case 'Teacher': return 'Sharing knowledge is one of the most powerful gifts you can give. Your expertise can change someone\'s life today!';
      default: return 'You\'re the complete package — a lifelong learner and an inspiring teacher. The SkillSwap community is lucky to have you!';
    }
  }

  void _startTypewriter(String text) {
    _typewriterTimer?.cancel();
    setState(() => _typewriterText = '');
    int index = 0;
    _typewriterTimer = Timer.periodic(const Duration(milliseconds: 30), (t) {
      if (index < text.length) {
        setState(() => _typewriterText += text[index]);
        index++;
      } else {
        t.cancel();
      }
    });
  }

  Future<void> _confirmRole() async {
    if (_selectedRole == null) return;
    setState(() => _isSaving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        await FirebaseFirestore.instance.collection('users').doc(uid).update({
          'role': _selectedRole,
        });
      }
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(
        builder: (_) => SkillSuggestionsScreen(name: widget.name, phone: widget.phone),
      ));
    } catch (_) {
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(
        builder: (_) => SkillSuggestionsScreen(name: widget.name, phone: widget.phone),
      ));
    }
  }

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
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const SizedBox(height: 16),
                const Icon(Icons.person_pin_rounded, color: Colors.white, size: 56),
                const SizedBox(height: 12),
                Text('Hi ${widget.name}! 👋',
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 6),
                const Text('How do you want to use SkillSwap?',
                    style: TextStyle(color: Colors.white70, fontSize: 15), textAlign: TextAlign.center),
                const SizedBox(height: 32),

                // Role cards
                ...List.generate(3, (i) => ScaleTransition(
                  scale: _cardAnims[i],
                  child: _RoleCard(
                    data: _roles[i],
                    isSelected: _selectedRole == _roles[i].role,
                    onTap: () => _onRoleSelected(_roles[i].role),
                  ),
                )),

                // Gemini message
                if (_selectedRole != null) ...[
                  const SizedBox(height: 20),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withOpacity(0.3)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.auto_awesome, color: Colors.amber, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _isLoadingMessage
                              ? const SizedBox(
                                  height: 20,
                                  child: LinearProgressIndicator(
                                    backgroundColor: Colors.white24,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _typewriterText,
                                  style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.5),
                                ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 28),

                // Continue button
                AnimatedOpacity(
                  opacity: _selectedRole != null ? 1.0 : 0.4,
                  duration: const Duration(milliseconds: 300),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Colors.white, Color(0xFFE8E6FF)]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ElevatedButton(
                        onPressed: (_selectedRole == null || _isSaving) ? null : _confirmRole,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: _isSaving
                            ? const SizedBox(width: 20, height: 20,
                                child: CircularProgressIndicator(color: _purple, strokeWidth: 2))
                            : const Text('Continue →',
                                style: TextStyle(color: _purple, fontWeight: FontWeight.bold, fontSize: 16)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatefulWidget {
  final _RoleData data;
  final bool isSelected;
  final VoidCallback onTap;
  const _RoleCard({required this.data, required this.isSelected, required this.onTap});

  @override
  State<_RoleCard> createState() => _RoleCardState();
}

class _RoleCardState extends State<_RoleCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected || _hovered;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: active
                ? LinearGradient(colors: widget.data.colors)
                : LinearGradient(colors: [Colors.white.withOpacity(0.15), Colors.white.withOpacity(0.1)]),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active ? Colors.white : Colors.white.withOpacity(0.3),
              width: active ? 2 : 1,
            ),
            boxShadow: active
                ? [BoxShadow(color: widget.data.colors[0].withOpacity(0.4), blurRadius: 16, offset: const Offset(0, 8))]
                : [],
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: active ? Colors.white.withOpacity(0.25) : Colors.white.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(widget.data.icon, color: Colors.white, size: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(widget.data.role,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        if (widget.isSelected) ...[
                          const SizedBox(width: 8),
                          const Icon(Icons.check_circle, color: Colors.white, size: 18),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: widget.data.benefits.map((b) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(b, style: const TextStyle(color: Colors.white, fontSize: 11)),
                      )).toList(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleData {
  final String role;
  final IconData icon;
  final List<Color> colors;
  final List<String> benefits;
  const _RoleData({required this.role, required this.icon, required this.colors, required this.benefits});
}
