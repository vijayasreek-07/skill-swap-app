import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:skillswap/screens/learn_screen.dart';
import 'package:skillswap/screens/teach_screen.dart';
import 'package:skillswap/screens/profile_screen.dart';
import 'package:skillswap/screens/credits_screen.dart';
import 'package:skillswap/screens/notifications_screen.dart';
import 'package:skillswap/services/auth_service.dart';

const _purple = Color(0xFF6C63FF);
const _pink = Color(0xFFFF6584);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  List<Widget> get _pages => [
    const HomeContent(),
    const LearnScreen(),
    const TeachScreen(),
    const CreditsScreen(),
    const ProfileScreen(),
  ];

  Future<bool> _onWillPop() async {
    if (_currentIndex != 0) {
      setState(() => _currentIndex = 0);
      return false;
    }
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Exit App', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('Are you sure you want to exit SkillSwap?'),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: _purple, foregroundColor: Colors.white),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    if (exit == true) SystemNavigator.pop();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        body: _pages[_currentIndex],
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 20, offset: const Offset(0, -4))],
          ),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
            type: BottomNavigationBarType.fixed,
            selectedItemColor: _purple,
            unselectedItemColor: Colors.grey.shade400,
            backgroundColor: Colors.transparent,
            elevation: 0,
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.home_outlined), activeIcon: Icon(Icons.home), label: 'Home'),
              BottomNavigationBarItem(icon: Icon(Icons.school_outlined), activeIcon: Icon(Icons.school), label: 'Learn'),
              BottomNavigationBarItem(icon: Icon(Icons.cast_for_education_outlined), activeIcon: Icon(Icons.cast_for_education), label: 'Teach'),
              BottomNavigationBarItem(icon: Icon(Icons.account_balance_wallet_outlined), activeIcon: Icon(Icons.account_balance_wallet), label: 'Credits'),
              BottomNavigationBarItem(icon: Icon(Icons.person_outlined), activeIcon: Icon(Icons.person), label: 'Profile'),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeContent extends StatefulWidget {
  const HomeContent({super.key});

  @override
  State<HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends State<HomeContent> with TickerProviderStateMixin {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  List<String> _citySkills = [];
  List<AnimationController> _chipControllers = [];
  List<Animation<double>> _chipAnims = [];
  bool _citySkillsLoaded = false;

  static const _geminiKey = 'AIzaSyADUc9K9KwdrZNT5Yigv0RCIjpFyBqcZTc';

  @override
  void initState() {
    super.initState();
    _loadCitySkills();
  }

  @override
  void dispose() {
    _searchController.dispose();
    for (final c in _chipControllers) { c.dispose(); }
    super.dispose();
  }

  Future<void> _loadCitySkills() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final city = doc.data()?['city'] ?? doc.data()?['location'] ?? '';
      if (city.isEmpty) return;

      final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: _geminiKey);
      final response = await model.generateContent([
        Content.text('What are 3 popular skills being learned in $city? Reply with ONLY 3 skill names separated by commas, nothing else.'),
      ]);
      final text = response.text ?? '';
      final skills = text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).take(3).toList();
      if (!mounted) return;
      setState(() { _citySkills = skills; _citySkillsLoaded = true; });
      _animateCityChips();
    } catch (_) {}
  }

  void _animateCityChips() {
    for (final c in _chipControllers) { c.dispose(); }
    _chipControllers = [];
    _chipAnims = [];
    for (int i = 0; i < _citySkills.length; i++) {
      final ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
      final anim = CurvedAnimation(parent: ctrl, curve: Curves.elasticOut);
      _chipControllers.add(ctrl);
      _chipAnims.add(anim);
      Future.delayed(Duration(milliseconds: 150 * i), () { if (mounted) ctrl.forward(); });
    }
    setState(() {});
  }

  static const _popularSkills = [
    'Flutter', 'Python', 'UI Design', 'Photography',
    'Music', 'Cooking', 'English', 'Data Science',
    'Drawing', 'Guitar', 'Finance', 'Gaming',
  ];

  List<String> get _filteredSkills => _searchQuery.isEmpty
      ? []
      : _popularSkills.where((s) => s.toLowerCase().contains(_searchQuery.toLowerCase())).toList();

  Widget _skillCard(BuildContext context, String label, IconData icon, List<Color> colors) {
    return GestureDetector(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => LearnScreen(filterCategory: label))),
      child: Container(
        width: 80,
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: colors[0].withOpacity(0.35), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.25),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = AuthService().currentUser?.uid;

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      body: StreamBuilder<DocumentSnapshot>(
        stream: uid != null
            ? FirebaseFirestore.instance.collection('users').doc(uid).snapshots()
            : null,
        builder: (context, snapshot) {
          final data = snapshot.data?.data() as Map<String, dynamic>? ?? {};
          final name = data['name'] ?? 'User';
          final credits = data['credits'] ?? 0;
          final role = data['role'] ?? 'Both';
          final initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [_purple, Color(0xFF9C8FFF), _pink],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(32),
                      bottomRight: Radius.circular(32),
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Welcome back! 👋',
                                      style: TextStyle(fontSize: 13, color: Colors.white70)),
                                  Text(name,
                                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                                ],
                              ),
                              Row(
                                children: [
                                  // Notification bell
                                  GestureDetector(
                                    onTap: () => Navigator.push(context,
                                        MaterialPageRoute(builder: (_) => const NotificationsScreen())),
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.2),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Stack(
                                        children: [
                                          const Icon(Icons.notifications_outlined, color: Colors.white, size: 24),
                                          Positioned(
                                            right: 0, top: 0,
                                            child: Container(
                                              width: 8, height: 8,
                                              decoration: const BoxDecoration(color: _pink, shape: BoxShape.circle),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  GestureDetector(
                                    onTap: () => Navigator.push(context,
                                        MaterialPageRoute(builder: (_) => const ProfileScreen())),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                      child: CircleAvatar(
                                        radius: 22,
                                        backgroundColor: Colors.white.withOpacity(0.3),
                                        child: Text(initial,
                                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Search bar
                          TextField(
                            controller: _searchController,
                            onChanged: (v) => setState(() => _searchQuery = v),
                            style: const TextStyle(color: Colors.black87),
                            decoration: InputDecoration(
                              hintText: 'Search skills or teachers...',
                              hintStyle: const TextStyle(color: Colors.grey),
                              prefixIcon: const Icon(Icons.search, color: Colors.grey),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close, color: Colors.grey),
                                      onPressed: () => setState(() {
                                        _searchController.clear();
                                        _searchQuery = '';
                                      }),
                                    )
                                  : null,
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),

                          // Search results dropdown
                          if (_filteredSkills.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: _filteredSkills.map((s) => ListTile(
                                  leading: const Icon(Icons.search, color: _purple),
                                  title: Text(s, style: const TextStyle(color: Colors.black87)),
                                  onTap: () {
                                    setState(() { _searchController.clear(); _searchQuery = ''; });
                                    Navigator.push(context, MaterialPageRoute(
                                        builder: (_) => LearnScreen(filterCategory: s)));
                                  },
                                )).toList(),
                              ),
                            ),
                          ],

                          const SizedBox(height: 16),

                          // Credit card
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white.withOpacity(0.3)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text('Credit Balance', style: TextStyle(color: Colors.white70, fontSize: 13)),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(Icons.diamond, color: Colors.white, size: 26),
                                          const SizedBox(width: 8),
                                          Text('$credits Credits',
                                              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                                        ],
                                      ),
                                      if (role == 'Teach')
                                        const Text('Teach more to earn credits!',
                                            style: TextStyle(color: Colors.white70, fontSize: 12)),
                                      if (credits < 20) ...[
                                        const SizedBox(height: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: Colors.red.withOpacity(0.3),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            role == 'Learn'
                                                ? '⚠️ Buy credits to continue learning.'
                                                : role == 'Teach'
                                                    ? '⚠️ Teach more to earn credits.'
                                                    : '⚠️ Teach more or buy credits.',
                                            style: const TextStyle(color: Colors.white, fontSize: 11),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => Navigator.push(context,
                                      MaterialPageRoute(builder: (_) => const CreditsScreen())),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                                    child: const Text('Top Up', style: TextStyle(color: _purple, fontWeight: FontWeight.bold, fontSize: 13)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              SliverPadding(
                padding: const EdgeInsets.all(20),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([

                    // Action cards
                    if (role == 'Learn' || role == 'Both' || role == 'Teach') ...[
                      const Text('What do you want to do?',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (role == 'Learn' || role == 'Both')
                            Expanded(
                              child: GestureDetector(
                                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LearnScreen())),
                                child: Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: [BoxShadow(color: _purple.withOpacity(0.1), blurRadius: 12, offset: const Offset(0, 4))],
                                  ),
                                  child: Column(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(color: _purple.withOpacity(0.1), shape: BoxShape.circle),
                                        child: const Icon(Icons.school, color: _purple, size: 32),
                                      ),
                                      const SizedBox(height: 10),
                                      const Text('Learn', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _purple)),
                                      const SizedBox(height: 4),
                                      const Text('Browse sessions', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.grey)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          if (role == 'Both') const SizedBox(width: 16),
                          if (role == 'Teach' || role == 'Both')
                            Expanded(
                              child: GestureDetector(
                                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeachScreen())),
                                child: Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [_purple, _pink], begin: Alignment.topLeft, end: Alignment.bottomRight),
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: [BoxShadow(color: _purple.withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 4))],
                                  ),
                                  child: Column(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), shape: BoxShape.circle),
                                        child: const Icon(Icons.cast_for_education, color: Colors.white, size: 32),
                                      ),
                                      const SizedBox(height: 10),
                                      const Text('Teach', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                                      const SizedBox(height: 4),
                                      const Text('Share & earn', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.white70)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 28),
                    ],

                    // Popular Skills
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Popular Skills', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
                        GestureDetector(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LearnScreen())),
                          child: const Text('See all', style: TextStyle(color: _purple, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 110,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _skillCard(context, 'Flutter', Icons.phone_android, [Color(0xFF6C63FF), Color(0xFF9C8FFF)]),
                          _skillCard(context, 'Python', Icons.code, [Color(0xFF11998E), Color(0xFF38EF7D)]),
                          _skillCard(context, 'UI Design', Icons.design_services, [Color(0xFFFF6584), Color(0xFFFFB347)]),
                          _skillCard(context, 'Photography', Icons.camera_alt, [Color(0xFFf953c6), Color(0xFFb91d73)]),
                          _skillCard(context, 'Music', Icons.music_note, [Color(0xFF4776E6), Color(0xFF8E54E9)]),
                          _skillCard(context, 'Cooking', Icons.restaurant, [Color(0xFFFF8008), Color(0xFFFFC837)]),
                          _skillCard(context, 'English', Icons.record_voice_over, [Color(0xFF1FA2FF), Color(0xFF12D8FA)]),
                          _skillCard(context, 'Data Science', Icons.bar_chart, [Color(0xFF834D9B), Color(0xFFD04ED6)]),
                          _skillCard(context, 'Drawing', Icons.brush, [Color(0xFFFF416C), Color(0xFFFF4B2B)]),
                          _skillCard(context, 'Guitar', Icons.queue_music, [Color(0xFF56CCF2), Color(0xFF2F80ED)]),
                          _skillCard(context, 'Finance', Icons.attach_money, [Color(0xFF43E97B), Color(0xFF38F9D7)]),
                          _skillCard(context, 'Gaming', Icons.sports_esports, [Color(0xFFFA709A), Color(0xFFFEE140)]),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),

                    // City skill suggestions from Gemini
                    if (_citySkillsLoaded && _citySkills.isNotEmpty) ...[
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome, color: _purple, size: 18),
                          const SizedBox(width: 6),
                          const Text('Trending in Your City', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: List.generate(_citySkills.length, (i) {
                          if (i >= _chipAnims.length) return const SizedBox.shrink();
                          return ScaleTransition(
                            scale: _chipAnims[i],
                            child: GestureDetector(
                              onTap: () => Navigator.push(context, MaterialPageRoute(
                                  builder: (_) => LearnScreen(filterCategory: _citySkills[i]))),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: [
                                    [_purple, const Color(0xFF9C8FFF)],
                                    [const Color(0xFFFF6584), const Color(0xFFFFB347)],
                                    [const Color(0xFF11998E), const Color(0xFF38EF7D)],
                                  ][i % 3]),
                                  borderRadius: BorderRadius.circular(50),
                                  boxShadow: [BoxShadow(
                                    color: _purple.withOpacity(0.3),
                                    blurRadius: 8, offset: const Offset(0, 4),
                                  )],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.trending_up, color: Colors.white, size: 16),
                                    const SizedBox(width: 6),
                                    Text(_citySkills[i],
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 28),
                    ],

                    // Recent Sessions
                    const Text('Recent Sessions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
                    const SizedBox(height: 12),
                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('sessions')
                          .where('learnerId', isEqualTo: uid)
                          .orderBy('createdAt', descending: true)
                          .limit(5)
                          .snapshots(),
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        if (!snap.hasData || snap.data!.docs.isEmpty) {
                          return Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 8)],
                            ),
                            child: const Column(
                              children: [
                                Icon(Icons.school_outlined, color: Colors.grey, size: 48),
                                SizedBox(height: 12),
                                Text('No sessions yet', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
                                SizedBox(height: 4),
                                Text('Browse skills and request your first session!',
                                    textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 13)),
                              ],
                            ),
                          );
                        }
                        return Column(
                          children: snap.data!.docs.map((doc) {
                            final s = doc.data() as Map<String, dynamic>;
                            final status = s['status'] ?? 'Pending';
                            final statusColor = status == 'Accepted' ? Colors.green
                                : status == 'Completed' ? Colors.blue
                                : status == 'Rejected' ? Colors.red : Colors.orange;
                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 3))],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(color: _purple.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                                    child: const Icon(Icons.school, color: _purple, size: 22),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(s['skillTitle'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                        Text('${s['credits']} credits', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(color: statusColor.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                                    child: Text(status, style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                  ]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
