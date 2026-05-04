import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:skillswap/services/auth_service.dart';
import 'package:skillswap/screens/login_screen.dart';
import 'package:skillswap/screens/certification_screen.dart';
import 'package:skillswap/screens/identity_verification_screen.dart';
import 'package:skillswap/widgets/teach_skill_card.dart';

const _purple = Color(0xFF6C63FF);
const _pink = Color(0xFFFF6584);

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _auth = AuthService();
  final _db = FirebaseFirestore.instance;
  bool _isEditing = false;
  bool _isLoading = true;
  String _role = 'Both';
  List<Map<String, dynamic>> _skills = [];
  List<TeachSkill> _teachSkills = [];
  bool _isSavingTeachSkills = false;
  String _verificationStatus = '';

  static const _geminiKey = 'AIzaSyADUc9K9KwdrZNT5Yigv0RCIjpFyBqcZTc';
  static const _masterSkills = [
    'Flutter', 'Python', 'JavaScript', 'React', 'Node.js', 'Java', 'Swift', 'Kotlin',
    'UI/UX Design', 'Figma', 'Photoshop', 'Video Editing', 'Photography',
    'Guitar', 'Piano', 'Singing', 'Music Production', 'Yoga', 'Fitness',
    'Cooking', 'Baking', 'Drawing', 'Painting', 'English', 'French', 'Spanish',
    'Data Science', 'Machine Learning', 'SQL', 'Excel', 'Finance', 'Chess',
    'Public Speaking', 'Digital Marketing', 'SEO', 'Content Writing',
  ];
  static const _categories = [
    'Technology', 'Design', 'Music', 'Fitness', 'Art', 'Language',
    'Cooking', 'Finance', 'Games', 'Photography', 'Dance', 'Other',
  ];

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  final _bioController = TextEditingController();

  final List<Map<String, dynamic>> _stats = [
    {'label': 'Sessions\nTaught', 'value': '3', 'icon': Icons.cast_for_education},
    {'label': 'Sessions\nLearned', 'value': '2', 'icon': Icons.school},
    {'label': 'Credits\nBalance', 'value': '15', 'icon': Icons.diamond},
    {'label': 'Rating', 'value': '4.5', 'icon': Icons.star},
  ];

  final List<Color> _skillColors = [Colors.blue, Colors.purple, Colors.orange, Colors.green, Colors.red, Colors.teal];

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    final doc = await _db.collection('users').doc(uid).get();
    if (!mounted) return;
    final data = doc.data() ?? {};
    setState(() {
      _nameController.text = data['name'] ?? '';
      _emailController.text = data['email'] ?? '';
      _phoneController.text = data['phone'] ?? '';
      _locationController.text = data['location'] ?? '';
      _bioController.text = data['bio'] ?? '';
      _stats[2]['value'] = '${data['credits'] ?? 0}';
      _role = data['role'] ?? 'Both';
      _verificationStatus = data['verificationStatus'] ?? '';
      _skills = List<Map<String, dynamic>>.from(data['skills'] ?? []);
      // Load teach skills
      final rawTeachSkills = List<Map<String, dynamic>>.from(data['teachSkills'] ?? []);
      _teachSkills = rawTeachSkills.map((m) {
        final s = TeachSkill();
        s.name = m['name'] ?? '';
        s.categories = List<String>.from(m['categories'] ?? []);
        s.experienceLevel = (['Beginner', 'Intermediate', 'Expert'].indexOf(m['level'] ?? 'Intermediate')).toDouble().clamp(0, 2);
        s.yearsOfExperience = m['yearsOfExperience'] ?? 1;
        s.description = m['description'] ?? '';
        return s;
      }).toList();
      _isLoading = false;
    });
  }

  Future<void> _saveProfile() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    await _db.collection('users').doc(uid).update({
      'name': _nameController.text.trim(),
      'phone': _phoneController.text.trim(),
      'location': _locationController.text.trim(),
      'bio': _bioController.text.trim(),
      'skills': _skills,
    });
  }

  Future<void> _saveTeachSkills() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    setState(() => _isSavingTeachSkills = true);
    await _db.collection('users').doc(uid).update({
      'teachSkills': _teachSkills.map((s) => s.toMap()).toList(),
    });
    setState(() => _isSavingTeachSkills = false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teaching skills saved! ✅'), backgroundColor: _purple),
      );
    }
  }

  void _showAddSkillDialog() {
    final skillController = TextEditingController();
    String selectedLevel = 'Beginner';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Add Skill', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: skillController,
                decoration: InputDecoration(
                  labelText: 'Skill Name',
                  prefixIcon: const Icon(Icons.star_outline),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: selectedLevel,
                decoration: InputDecoration(
                  labelText: 'Level',
                  prefixIcon: const Icon(Icons.bar_chart),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: ['Beginner', 'Intermediate', 'Expert']
                    .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                    .toList(),
                onChanged: (val) => setDialogState(() => selectedLevel = val!),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final name = skillController.text.trim();
                if (name.isEmpty) return;
                final newSkill = {'name': name, 'level': selectedLevel};
                setState(() => _skills.add(newSkill));
                final uid = _auth.currentUser?.uid;
                if (uid != null) await _db.collection('users').doc(uid).update({'skills': _skills});
                if (ctx.mounted) Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(backgroundColor: _purple, foregroundColor: Colors.white),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteSkill(int index) async {
    setState(() => _skills.removeAt(index));
    final uid = _auth.currentUser?.uid;
    if (uid != null) await _db.collection('users').doc(uid).update({'skills': _skills});
  }

  double _levelProgress(String level) {
    switch (level) {
      case 'Beginner': return 0.3;
      case 'Intermediate': return 0.65;
      case 'Expert': return 1.0;
      default: return 0.3;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      body: CustomScrollView(
        slivers: [
          // Cover + Avatar
          SliverToBoxAdapter(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Cover
                Container(
                  height: 160,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [_purple, Color(0xFF9C8FFF), _pink],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('My Profile',
                              style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                          IconButton(
                            icon: Icon(_isEditing ? Icons.check_circle : Icons.edit, color: Colors.white, size: 28),
                            onPressed: () async {
                              if (_isEditing) await _saveProfile();
                              setState(() => _isEditing = !_isEditing);
                              if (!_isEditing && mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Profile updated! ✅'), backgroundColor: _purple),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Avatar
                Positioned(
                  bottom: -50,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: [BoxShadow(color: _purple.withOpacity(0.3), blurRadius: 16)],
                      ),
                      child: CircleAvatar(
                        radius: 50,
                        backgroundColor: _purple,
                        child: Text(
                          _nameController.text.isNotEmpty ? _nameController.text[0].toUpperCase() : '?',
                          style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          SliverToBoxAdapter(child: const SizedBox(height: 60)),

          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Name & location
                if (!_isEditing) ...[
                  Center(
                    child: Text(_nameController.text,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87)),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on, color: Colors.grey, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          _locationController.text.isNotEmpty ? _locationController.text : 'No location set',
                          style: const TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Role badge
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [_purple, _pink]),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(_role,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Verification badge
                  if (_role == 'Teacher' || _role == 'Both')
                    Center(
                      child: GestureDetector(
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => const IdentityVerificationScreen())),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: _verificationStatus == 'verified'
                                ? Colors.green.withOpacity(0.1)
                                : _verificationStatus == 'pending'
                                    ? Colors.orange.withOpacity(0.1)
                                    : Colors.grey.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _verificationStatus == 'verified'
                                  ? Colors.green
                                  : _verificationStatus == 'pending'
                                      ? Colors.orange
                                      : Colors.grey.shade400,
                            ),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(
                              _verificationStatus == 'verified'
                                  ? Icons.verified_user
                                  : _verificationStatus == 'pending'
                                      ? Icons.hourglass_top
                                      : Icons.verified_user_outlined,
                              size: 16,
                              color: _verificationStatus == 'verified'
                                  ? Colors.green
                                  : _verificationStatus == 'pending'
                                      ? Colors.orange
                                      : Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _verificationStatus == 'verified'
                                  ? 'Identity Verified'
                                  : _verificationStatus == 'pending'
                                      ? 'Verification Pending'
                                      : 'Verify Identity',
                              style: TextStyle(
                                color: _verificationStatus == 'verified'
                                    ? Colors.green
                                    : _verificationStatus == 'pending'
                                        ? Colors.orange
                                        : Colors.grey,
                                fontWeight: FontWeight.bold, fontSize: 13,
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 20),

                // Stats
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 12, offset: const Offset(0, 4))],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: _stats.where((stat) {
                      if (stat['label'] == 'Sessions\nTaught' && _role == 'Learn') return false;
                      if (stat['label'] == 'Sessions\nLearned' && _role == 'Teach') return false;
                      return true;
                    }).map((stat) {
                      return Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: _purple.withOpacity(0.1), shape: BoxShape.circle),
                            child: Icon(stat['icon'] as IconData, color: _purple, size: 22),
                          ),
                          const SizedBox(height: 6),
                          Text(stat['value'] as String,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _purple)),
                          Text(stat['label'] as String,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.grey, fontSize: 10)),
                        ],
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 20),

                // Edit fields
                if (_isEditing) ...[
                  _buildEditField('Full Name', _nameController, Icons.person_outlined),
                  _buildEditField('Phone', _phoneController, Icons.phone_outlined),
                  _buildEditField('Location', _locationController, Icons.location_on_outlined),
                  _buildEditField('Bio', _bioController, Icons.info_outlined, maxLines: 3),
                  const SizedBox(height: 8),
                ],

                // About
                if (!_isEditing) ...[
                  _sectionCard(
                    title: 'About Me',
                    child: Text(
                      _bioController.text.isNotEmpty ? _bioController.text : 'No bio yet. Tap edit to add.',
                      style: const TextStyle(color: Colors.grey, fontSize: 14, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _sectionCard(
                    title: 'Contact Info',
                    child: Column(
                      children: [
                        _infoRow(Icons.email_outlined, _emailController.text),
                        _infoRow(Icons.phone_outlined, _phoneController.text),
                        _infoRow(Icons.location_on_outlined, _locationController.text),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Skills
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 4))],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('My Skills', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                          GestureDetector(
                            onTap: _showAddSkillDialog,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(colors: [_purple, _pink]),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.add, color: Colors.white, size: 16),
                                  SizedBox(width: 4),
                                  Text('Add', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_skills.isEmpty)
                        const Text('No skills added yet.', style: TextStyle(color: Colors.grey, fontSize: 13)),
                      ..._skills.asMap().entries.map((entry) {
                        final i = entry.key;
                        final skill = entry.value;
                        final color = _skillColors[i % _skillColors.length];
                        final progress = _levelProgress(skill['level'] ?? 'Beginner');
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 8, height: 8,
                                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(skill['name'] ?? '',
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: color.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(skill['level'] ?? '',
                                            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
                                      ),
                                      const SizedBox(width: 8),
                                      GestureDetector(
                                        onTap: () => _deleteSkill(i),
                                        child: const Icon(Icons.close, size: 16, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  backgroundColor: color.withOpacity(0.1),
                                  valueColor: AlwaysStoppedAnimation<Color>(color),
                                  minHeight: 6,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Skills I Teach (Teacher/Both only)
                if (_role == 'Teacher' || _role == 'Both') ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 4))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Skills I Teach', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            Row(
                              children: [
                                if (_teachSkills.length < 5)
                                  GestureDetector(
                                    onTap: () => setState(() => _teachSkills.add(TeachSkill())),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: _purple.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Row(children: [
                                        Icon(Icons.add, color: _purple, size: 14),
                                        SizedBox(width: 4),
                                        Text('Add', style: TextStyle(color: _purple, fontWeight: FontWeight.bold, fontSize: 12)),
                                      ]),
                                    ),
                                  ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: _isSavingTeachSkills ? null : _saveTeachSkills,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(colors: [_purple, _pink]),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: _isSavingTeachSkills
                                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                        : const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_teachSkills.isEmpty)
                          GestureDetector(
                            onTap: () => setState(() => _teachSkills.add(TeachSkill())),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: _purple.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _purple.withOpacity(0.2), style: BorderStyle.solid),
                              ),
                              child: const Column(
                                children: [
                                  Icon(Icons.cast_for_education_outlined, color: _purple, size: 36),
                                  SizedBox(height: 8),
                                  Text('Add skills you can teach', style: TextStyle(color: _purple, fontWeight: FontWeight.bold)),
                                  SizedBox(height: 4),
                                  Text('Tap to add your first teaching skill', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                ],
                              ),
                            ),
                          )
                        else
                          // Use a dark background wrapper since TeachSkillCard is designed for dark theme
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF2A1F6E),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: List.generate(_teachSkills.length, (i) => Column(
                                children: [
                                  TeachSkillCard(
                                    key: ValueKey('teach_$i'),
                                    skill: _teachSkills[i],
                                    index: i,
                                    categories: _categories,
                                    masterSkills: _masterSkills,
                                    geminiKey: _geminiKey,
                                    onDelete: () => setState(() => _teachSkills.removeAt(i)),
                                    onChanged: () => setState(() {}),
                                  ),
                                  if (_teachSkills[i].name.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: SizedBox(
                                        width: double.infinity,
                                        child: OutlinedButton.icon(
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(builder: (_) =>
                                                CertificationScreen(skillName: _teachSkills[i].name)),
                                          ),
                                          icon: const Icon(Icons.workspace_premium, color: Colors.amber, size: 16),
                                          label: const Text('Upload Certificate',
                                              style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 13)),
                                          style: OutlinedButton.styleFrom(
                                            side: const BorderSide(color: Colors.amber),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              )),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // Logout
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await _auth.logout();
                      if (!mounted) return;
                      Navigator.pushAndRemoveUntil(context,
                          MaterialPageRoute(builder: (_) => const LoginScreen()), (route) => false);
                    },
                    icon: const Icon(Icons.logout, color: Colors.red),
                    label: const Text('Logout',
                        style: TextStyle(color: Colors.red, fontSize: 16, fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.red),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _buildEditField(String label, TextEditingController controller, IconData icon, {int maxLines = 1}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          filled: true,
          fillColor: Colors.white,
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: _purple, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(text.isNotEmpty ? text : 'Not set',
              style: const TextStyle(color: Colors.black87, fontSize: 14))),
        ],
      ),
    );
  }
}
