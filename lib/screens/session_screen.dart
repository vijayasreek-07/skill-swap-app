import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:skillswap/screens/ratings_screen.dart';
import 'package:skillswap/services/database_service.dart';
import 'package:skillswap/services/auth_service.dart';

class SessionScreen extends StatefulWidget {
  final Map<String, dynamic> skill;
  const SessionScreen({super.key, required this.skill});

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  bool _isLoading = false;
  String? _sessionId;
  final _db = FirebaseFirestore.instance;

  String? get _uid => AuthService().currentUser?.uid;

  Future<void> _requestSession() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Confirm Session Request', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('You will use ${widget.skill['credits']} credits.\nAre you sure?'),
        actions: [
          OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6C63FF), foregroundColor: Colors.white),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isLoading = true);
    try {
      final uid = _uid;
      if (uid == null) {
        _showError('Not logged in. Please log in again.');
        return;
      }
      final userDoc = await _db.collection('users').doc(uid).get();
      final learnerName = userDoc.data()?['name'] ?? 'Unknown';
      final learnerCredits = DatabaseService.toInt(userDoc.data()?['credits']);
      final credits = DatabaseService.toInt(widget.skill['credits']);

      if (learnerCredits < credits) {
        _showError('Not enough credits. You have $learnerCredits but need $credits.');
        return;
      }

      final doc = await _db.collection('sessions').add({
        'skillId': widget.skill['id'] ?? '',
        'skillTitle': widget.skill['title'] ?? '',
        'teacherId': widget.skill['teacherId'] ?? '',
        'learnerId': uid,
        'learnerName': learnerName,
        'credits': credits,
        'status': 'Requested',
        'createdAt': FieldValue.serverTimestamp(),
      });

      setState(() => _sessionId = doc.id);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Session requested! 🎉'), backgroundColor: Color(0xFF6C63FF)),
      );
    } catch (e) {
      debugPrint('requestSession error: $e');
      _showError(e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _completeSession() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || _sessionId == null) {
      _showError('Not logged in or session missing.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final credits = DatabaseService.toInt(widget.skill['credits']);

      // Test REST API directly
      final current = await DatabaseService.getCredits(uid);
      await DatabaseService.deductCredits(uid, credits);
      final after = await DatabaseService.getCredits(uid);

      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Credits Check'),
          content: Text('Before: $current\nAfter: $after\nUID: $uid'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
        ),
      );
    } catch (e) {
      _showError('FULL ERROR: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Error', style: TextStyle(color: Colors.red)),
        content: Text(msg),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Requested': return Colors.blue;
      case 'Accepted': return Colors.green;
      case 'Completed': return Colors.purple;
      default: return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final skill = widget.skill;
    final isRequested = _sessionId != null;

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)]),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Session Details', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Skill info card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(skill['title'] ?? '',
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _statusColor(isRequested ? 'Requested' : 'Pending').withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          isRequested ? 'Requested' : 'Pending',
                          style: TextStyle(color: _statusColor(isRequested ? 'Requested' : 'Pending'), fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: const Color(0xFF6C63FF).withOpacity(0.1),
                        child: const Icon(Icons.person, color: Color(0xFF6C63FF)),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(skill['teacher'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Row(children: [
                            const Icon(Icons.star, color: Colors.amber, size: 14),
                            const SizedBox(width: 4),
                            Text('${skill['rating'] ?? 0.0} Rating', style: const TextStyle(color: Colors.grey, fontSize: 13)),
                          ]),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _detailItem(Icons.diamond_outlined, '${skill['credits']} Credits', 'Cost', const Color(0xFF6C63FF)),
                      _detailItem(
                        skill['mode'] == 'Online' ? Icons.wifi : Icons.location_on,
                        skill['mode'] ?? '',
                        'Mode',
                        skill['mode'] == 'Online' ? Colors.blue : Colors.orange,
                      ),
                      _detailItem(Icons.location_city, skill['location'] ?? '', 'Location', Colors.green),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Request button
            if (!isRequested)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: _isLoading
                        ? const LinearGradient(colors: [Colors.grey, Colors.grey])
                        : const LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)]),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [BoxShadow(color: const Color(0xFF6C63FF).withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))],
                  ),
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _requestSession,
                    icon: _isLoading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.send),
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

            // Mark as completed button
            if (isRequested) ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _completeSession,
                  icon: _isLoading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.check_circle),
                  label: const Text('Mark as Completed', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),

              // Online meeting link
              if (skill['mode'] == 'Online') ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.green.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [
                        Icon(Icons.video_call, color: Colors.green, size: 22),
                        SizedBox(width: 8),
                        Text('Join Online Session', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      ]),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                        child: const Text('https://meet.skillswap.app/room/abc123',
                            style: TextStyle(color: Colors.blue, fontSize: 13)),
                      ),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Link copied!'), backgroundColor: Color(0xFF6C63FF)),
                            ),
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('Copy Link'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF6C63FF),
                              side: const BorderSide(color: Color(0xFF6C63FF)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {},
                            icon: const Icon(Icons.videocam, size: 16),
                            label: const Text('Join Now'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailItem(IconData icon, String value, String label, Color color) {
    return Column(
      children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 13)),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11)),
      ],
    );
  }
}
