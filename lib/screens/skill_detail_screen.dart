import 'package:flutter/material.dart';
import 'package:skillswap/screens/session_screen.dart';

class SkillDetailScreen extends StatelessWidget {
  final Map<String, dynamic> skill;
  const SkillDetailScreen({super.key, required this.skill});

  @override
  Widget build(BuildContext context) {
    final isOnline = skill['mode'] == 'Online';
    final rating = (skill['rating'] ?? 0.0).toDouble();

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            backgroundColor: const Color(0xFF6C63FF),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF6C63FF), Color(0xFFFF6584)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 50, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isOnline ? Colors.blue.withOpacity(0.3) : Colors.orange.withOpacity(0.3),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: isOnline ? Colors.blue : Colors.orange),
                              ),
                              child: Text(skill['mode'] ?? '',
                                  style: TextStyle(color: isOnline ? Colors.lightBlue : Colors.orange,
                                      fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(skill['category'] ?? '',
                                  style: const TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(skill['title'] ?? '',
                            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.star, color: Colors.amber, size: 16),
                            const SizedBox(width: 4),
                            Text('$rating', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            const SizedBox(width: 8),
                            Text('(128 reviews)', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverList(
              delegate: SliverChildListDelegate([

                // About
                _sectionTitle('About this Skill'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: _cardDecor(),
                  child: Text(
                    skill['description'] ?? 'Learn ${skill['title']} from an experienced teacher. This session covers all fundamentals and practical applications.',
                    style: const TextStyle(color: Colors.black87, fontSize: 14, height: 1.6),
                  ),
                ),
                const SizedBox(height: 20),

                // Teacher Profile
                _sectionTitle('Teacher'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: _cardDecor(),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: const Color(0xFF6C63FF).withOpacity(0.1),
                        child: Text(
                          (skill['teacher'] ?? 'T').toString().isNotEmpty
                              ? (skill['teacher'] ?? 'T').toString()[0].toUpperCase()
                              : 'T',
                          style: const TextStyle(color: Color(0xFF6C63FF), fontSize: 24, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(skill['teacher'] ?? '',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.star, color: Colors.amber, size: 14),
                                const SizedBox(width: 4),
                                Text('$rating rating',
                                    style: const TextStyle(color: Colors.grey, fontSize: 13)),
                                const SizedBox(width: 12),
                                const Icon(Icons.cast_for_education, color: Colors.grey, size: 14),
                                const SizedBox(width: 4),
                                const Text('12 sessions', style: TextStyle(color: Colors.grey, fontSize: 13)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.location_on_outlined, color: Colors.grey, size: 14),
                                const SizedBox(width: 4),
                                Text(skill['location'] ?? '',
                                    style: const TextStyle(color: Colors.grey, fontSize: 13)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Schedule
                _sectionTitle('Available Days'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  children: ['Mon', 'Wed', 'Fri', 'Sat'].map((day) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6C63FF).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF6C63FF)),
                    ),
                    child: Text(day, style: const TextStyle(color: Color(0xFF6C63FF), fontWeight: FontWeight.bold)),
                  )).toList(),
                ),
                const SizedBox(height: 20),

                // Credits
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)]),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Session Cost', style: TextStyle(color: Colors.white70, fontSize: 14)),
                      Row(
                        children: [
                          const Icon(Icons.diamond, color: Colors.white, size: 20),
                          const SizedBox(width: 6),
                          Text('${skill['credits']} Credits',
                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Reviews
                _sectionTitle('Reviews'),
                const SizedBox(height: 8),
                ...[
                  {'name': 'Rahul S', 'rating': 5, 'comment': 'Excellent teacher! Very patient and explains clearly.'},
                  {'name': 'Priya M', 'rating': 4, 'comment': 'Great session, learned a lot. Highly recommend!'},
                  {'name': 'Arun K', 'rating': 5, 'comment': 'Best teacher I have had. Will book again!'},
                ].map((review) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: _cardDecor(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(review['name'] as String,
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          Row(
                            children: List.generate(review['rating'] as int,
                                (_) => const Icon(Icons.star, color: Colors.amber, size: 14)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(review['comment'] as String,
                          style: const TextStyle(color: Colors.grey, fontSize: 13)),
                    ],
                  ),
                )),
                const SizedBox(height: 80),
              ]),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.15), blurRadius: 12, offset: const Offset(0, -4))],
        ),
        child: SizedBox(
          height: 52,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFFFF6584)]),
              borderRadius: BorderRadius.circular(14),
            ),
            child: ElevatedButton.icon(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => SessionScreen(skill: skill))),
              icon: const Icon(Icons.send),
              label: const Text('Request Session', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) =>
      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87));

  BoxDecoration _cardDecor() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 3))],
  );
}
