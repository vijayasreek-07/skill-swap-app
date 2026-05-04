import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:skillswap/screens/session_screen.dart';
import 'package:skillswap/screens/skill_detail_screen.dart';

class LearnScreen extends StatefulWidget {
  final String? filterCategory;
  const LearnScreen({super.key, this.filterCategory});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();
  late String _selectedCategory;
  String _selectedMode = 'All';
  String _selectedLocation = 'All Cities';
  bool _isLoading = true;
  late AnimationController _shimmerController;

  final List<String> _categories = [
    'All', 'Technology', 'Design', 'Music', 'Language', 'Cooking', 'Photography',
    'Art', 'Fitness', 'Dance', 'Games', 'Finance'
  ];

  final List<String> _locations = ['All Cities', 'Coimbatore', 'Chennai', 'Salem', 'Bangalore'];

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.filterCategory ?? 'All';
    _shimmerController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat(reverse: true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isLoading = false);
    });
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  void _showLocationDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Select Location', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: _locations.map((loc) => ListTile(
            leading: Icon(Icons.location_on,
                color: _selectedLocation == loc ? const Color(0xFF6C63FF) : Colors.grey),
            title: Text(loc),
            trailing: _selectedLocation == loc
                ? const Icon(Icons.check, color: Color(0xFF6C63FF))
                : null,
            onTap: () {
              setState(() => _selectedLocation = loc);
              Navigator.pop(ctx);
            },
          )).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFF8B85FF)]),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Learn Skills',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        automaticallyImplyLeading: true,
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search skills...',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: ['All', 'Online', 'Offline'].map((mode) {
                    return GestureDetector(
                      onTap: () => setState(() => _selectedMode = mode),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: _selectedMode == mode ? const Color(0xFF6C63FF) : const Color(0xFFF5F5FF),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(mode,
                            style: TextStyle(
                                color: _selectedMode == mode ? Colors.white : Colors.grey,
                                fontWeight: FontWeight.w500)),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    itemBuilder: (context, index) {
                      final cat = _categories[index];
                      return GestureDetector(
                        onTap: () => setState(() => _selectedCategory = cat),
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: _selectedCategory == cat
                                ? const Color(0xFF6C63FF).withOpacity(0.1)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _selectedCategory == cat
                                  ? const Color(0xFF6C63FF)
                                  : Colors.grey.shade300,
                            ),
                          ),
                          child: Text(cat,
                              style: TextStyle(
                                  color: _selectedCategory == cat
                                      ? const Color(0xFF6C63FF)
                                      : Colors.grey,
                                  fontSize: 13)),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                // Location filter
                Row(
                  children: [
                    const Icon(Icons.location_on, color: Color(0xFF6C63FF), size: 16),
                    const SizedBox(width: 4),
                    Text('Showing skills near $_selectedLocation',
                        style: const TextStyle(color: Colors.grey, fontSize: 13)),
                    const Spacer(),
                    GestureDetector(
                      onTap: _showLocationDialog,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF6C63FF).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text('Change',
                            style: TextStyle(color: Color(0xFF6C63FF), fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? _buildShimmer()
                : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('skills')
                  .orderBy('createdAt', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return _buildEmptyState();
                }

                final skills = snapshot.data!.docs.where((doc) {
                  final s = doc.data() as Map<String, dynamic>;
                  final matchCategory = _selectedCategory == 'All' || s['category'] == _selectedCategory;
                  final matchMode = _selectedMode == 'All' || s['mode'] == _selectedMode;
                  final matchSearch = (s['title'] ?? '').toString().toLowerCase().contains(_searchController.text.toLowerCase());
                  final matchLocation = _selectedLocation == 'All Cities' || s['location'] == _selectedLocation;
                  return matchCategory && matchMode && matchSearch && matchLocation;
                }).toList();

                if (skills.isEmpty) return _buildEmptyState();

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: skills.length,
                  itemBuilder: (context, index) {
                    final doc = skills[index];
                    final skill = doc.data() as Map<String, dynamic>;
                    skill['id'] = doc.id;
                    final rating = (skill['rating'] ?? 0.0).toDouble();
                    final filledStars = rating >= 4.5 ? 5 : rating >= 3.5 ? 4 : 3;

                    return GestureDetector(
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => SkillDetailScreen(skill: skill))),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 14),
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
                                Expanded(
                                  child: Text(skill['title'] ?? '',
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: skill['mode'] == 'Online'
                                        ? Colors.blue.withOpacity(0.1)
                                        : Colors.orange.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(skill['mode'] ?? '',
                                      style: TextStyle(
                                          color: skill['mode'] == 'Online' ? Colors.blue : Colors.orange,
                                          fontSize: 12, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(Icons.person_outlined, size: 16, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(skill['teacher'] ?? '', style: const TextStyle(color: Colors.grey, fontSize: 13)),
                                const SizedBox(width: 16),
                                const Icon(Icons.location_on_outlined, size: 16, color: Colors.grey),
                                const SizedBox(width: 4),
                                Text(skill['location'] ?? '', style: const TextStyle(color: Colors.grey, fontSize: 13)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            // Rating bar
                            Row(
                              children: [
                                ...List.generate(5, (i) => Icon(
                                  i < filledStars ? Icons.star : Icons.star_border,
                                  color: Colors.amber, size: 14)),
                                const SizedBox(width: 6),
                                Text('$rating', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                const SizedBox(width: 4),
                                const Text('(128 reviews)', style: TextStyle(color: Colors.grey, fontSize: 11)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.diamond_outlined, color: Color(0xFF6C63FF), size: 16),
                                    const SizedBox(width: 4),
                                    Text('${skill['credits']} Credits',
                                        style: const TextStyle(color: Color(0xFF6C63FF), fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                ElevatedButton(
                                  onPressed: () => Navigator.push(context,
                                      MaterialPageRoute(builder: (_) => SkillDetailScreen(skill: skill))),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF6C63FF),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                  ),
                                  child: const Text('Request'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

extension _LearnHelpers on _LearnScreenState {
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.search_off, size: 80, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('No skills found',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey)),
            const SizedBox(height: 8),
            const Text('Try different search terms or filters',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () => setState(() {
                _selectedCategory = 'All';
                _selectedMode = 'All';
                _selectedLocation = 'All Cities';
                _searchController.clear();
              }),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF6C63FF),
                side: const BorderSide(color: Color(0xFF6C63FF)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Clear Filters'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmer() {
    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, _) {
        final opacity = 0.2 + (_shimmerController.value * 0.2);
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: 4,
          itemBuilder: (_, __) => Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.withOpacity(opacity),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(height: 16, width: 200, decoration: BoxDecoration(color: Colors.grey.withOpacity(opacity), borderRadius: BorderRadius.circular(8))),
                const SizedBox(height: 10),
                Container(height: 12, width: 150, decoration: BoxDecoration(color: Colors.grey.withOpacity(opacity), borderRadius: BorderRadius.circular(8))),
                const SizedBox(height: 10),
                Container(height: 12, width: 100, decoration: BoxDecoration(color: Colors.grey.withOpacity(opacity), borderRadius: BorderRadius.circular(8))),
              ],
            ),
          ),
        );
      },
    );
  }
}
