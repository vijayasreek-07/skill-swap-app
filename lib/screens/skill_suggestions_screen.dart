import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:skillswap/screens/profile_setup_screen.dart';

class SkillSuggestionsScreen extends StatefulWidget {
  final String name;
  final String phone;
  const SkillSuggestionsScreen({super.key, required this.name, required this.phone});

  @override
  State<SkillSuggestionsScreen> createState() => _SkillSuggestionsScreenState();
}

class _SkillSuggestionsScreenState extends State<SkillSuggestionsScreen>
    with TickerProviderStateMixin {
  static const _geminiKey = 'AIzaSyADUc9K9KwdrZNT5Yigv0RCIjpFyBqcZTc';
  static const _purple = Color(0xFF6C63FF);
  static const _pink = Color(0xFFFF6584);

  List<String> _suggestions = [];
  bool _isLoading = true;
  String _error = '';

  final List<AnimationController> _chipControllers = [];
  final List<Animation<double>> _chipAnims = [];

  @override
  void initState() {
    super.initState();
    _fetchSuggestions();
  }

  @override
  void dispose() {
    for (final c in _chipControllers) { c.dispose(); }
    super.dispose();
  }

  Future<void> _fetchSuggestions() async {
    try {
      final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: _geminiKey);
      final prompt =
          'Welcome ${widget.name} to SkillSwap! Based on their phone number region from ${widget.phone}, '
          'suggest exactly 3 popular skill categories they might be interested in. '
          'Reply with ONLY 3 skill category names separated by commas, nothing else. Example: Photography, Cooking, Guitar';

      final response = await model.generateContent([Content.text(prompt)]);
      final text = response.text ?? '';
      final skills = text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).take(3).toList();

      setState(() {
        _suggestions = skills.isNotEmpty ? skills : ['Photography', 'Cooking', 'Guitar'];
        _isLoading = false;
      });

      _animateChips();
    } catch (e) {
      setState(() {
        _suggestions = ['Photography', 'Cooking', 'Guitar'];
        _isLoading = false;
        _error = '';
      });
      _animateChips();
    }
  }

  void _animateChips() {
    for (int i = 0; i < _suggestions.length; i++) {
      final ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
      final anim = CurvedAnimation(parent: ctrl, curve: Curves.elasticOut);
      _chipControllers.add(ctrl);
      _chipAnims.add(anim);
      Future.delayed(Duration(milliseconds: 200 * i), () {
        if (mounted) ctrl.forward();
      });
    }
    setState(() {});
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
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 40),
                const Icon(Icons.auto_awesome, color: Colors.white, size: 64),
                const SizedBox(height: 16),
                Text(
                  'Welcome, ${widget.name}! 🎉',
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Based on your region, here are skill categories you might love:',
                  style: TextStyle(color: Colors.white70, fontSize: 15),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 48),

                if (_isLoading)
                  const CircularProgressIndicator(color: Colors.white)
                else
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    alignment: WrapAlignment.center,
                    children: List.generate(_suggestions.length, (i) {
                      if (i >= _chipAnims.length) return const SizedBox.shrink();
                      return ScaleTransition(
                        scale: _chipAnims[i],
                        child: _SuggestionChip(
                          label: _suggestions[i],
                          index: i,
                        ),
                      );
                    }),
                  ),

                const Spacer(),

                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Colors.white, Color(0xFFE8E6FF)]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ElevatedButton(
                      onPressed: () => Navigator.pushReplacement(
                        context, MaterialPageRoute(builder: (_) => const ProfileSetupScreen())),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent, shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Explore SkillSwap →',
                          style: TextStyle(color: _purple, fontWeight: FontWeight.bold, fontSize: 16)),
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

class _SuggestionChip extends StatelessWidget {
  final String label;
  final int index;
  const _SuggestionChip({required this.label, required this.index});

  static const _colors = [
    [Color(0xFF6C63FF), Color(0xFF9C8FFF)],
    [Color(0xFFFF6584), Color(0xFFFFB347)],
    [Color(0xFF11998E), Color(0xFF38EF7D)],
  ];

  static const _icons = [Icons.school, Icons.star, Icons.explore];

  @override
  Widget build(BuildContext context) {
    final colors = _colors[index % _colors.length];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(50),
        boxShadow: [BoxShadow(color: colors[0].withOpacity(0.4), blurRadius: 12, offset: const Offset(0, 6))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_icons[index % _icons.length], color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
        ],
      ),
    );
  }
}
