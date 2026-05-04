import 'package:flutter/material.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static const _notifications = [
    {
      'icon': Icons.schedule,
      'color': Colors.orange,
      'title': 'Session Reminder',
      'subtitle': 'Python session starts in 30 mins',
      'time': 'Just now',
      'read': false,
    },
    {
      'icon': Icons.person_add,
      'color': Color(0xFF6C63FF),
      'title': 'Session Request Received',
      'subtitle': 'Rahul sent a request for Python Basics',
      'time': '2 min ago',
      'read': false,
    },
    {
      'icon': Icons.check_circle,
      'color': Colors.green,
      'title': 'Session Accepted',
      'subtitle': 'Your Flutter Development request was accepted',
      'time': '1 hr ago',
      'read': false,
    },
    {
      'icon': Icons.diamond,
      'color': Color(0xFF6C63FF),
      'title': 'Credits Added',
      'subtitle': 'You earned 20 credits for teaching UI/UX Design',
      'time': '2 hrs ago',
      'read': true,
    },
    {
      'icon': Icons.star,
      'color': Colors.amber,
      'title': 'Rating Received',
      'subtitle': 'Priya gave you 5 stars ⭐ Great job!',
      'time': '1 day ago',
      'read': true,
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFF8B85FF)]),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Notifications',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          TextButton(
            onPressed: () {},
            child: const Text('Mark all read', style: TextStyle(color: Colors.white70, fontSize: 12)),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _notifications.length,
        itemBuilder: (context, i) {
          final n = _notifications[i];
          final isRead = n['read'] as bool;
          final color = n['color'] as Color;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isRead ? Colors.white : const Color(0xFF6C63FF).withOpacity(0.06),
              borderRadius: BorderRadius.circular(16),
              border: isRead ? null : Border.all(color: const Color(0xFF6C63FF).withOpacity(0.2)),
              boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.07), blurRadius: 8, offset: const Offset(0, 3))],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
                  child: Icon(n['icon'] as IconData, color: color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(n['title'] as String,
                              style: TextStyle(
                                  fontWeight: isRead ? FontWeight.w500 : FontWeight.bold,
                                  fontSize: 14)),
                          if (!isRead)
                            Container(
                              width: 8, height: 8,
                              decoration: const BoxDecoration(color: Color(0xFF6C63FF), shape: BoxShape.circle),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(n['subtitle'] as String,
                          style: const TextStyle(color: Colors.grey, fontSize: 13)),
                      const SizedBox(height: 4),
                      Text(n['time'] as String,
                          style: const TextStyle(color: Colors.grey, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
