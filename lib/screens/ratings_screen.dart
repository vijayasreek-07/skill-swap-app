import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:skillswap/screens/home_screen.dart';
import 'package:skillswap/services/auth_service.dart';

class RatingsScreen extends StatefulWidget {
  final Map<String, dynamic> skill;
  final String sessionId;

  const RatingsScreen({super.key, required this.skill, required this.sessionId});

  @override
  State<RatingsScreen> createState() => _RatingsScreenState();
}

class _RatingsScreenState extends State<RatingsScreen> {
  int _rating = 0;
  final _feedbackController = TextEditingController();
  bool _isSubmitted = false;
  bool _isLoading = false;
  final _db = FirebaseFirestore.instance;
  final _uid = AuthService().currentUser?.uid;

  void _submitRating() async {
    if (_rating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a rating!'), backgroundColor: Colors.red),
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      // Save rating
      await _db.collection('ratings').add({
        'sessionId': widget.sessionId,
        'skillId': widget.skill['id'] ?? '',
        'teacherId': widget.skill['teacherId'] ?? '',
        'learnerId': _uid,
        'rating': _rating,
        'feedback': _feedbackController.text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Deduct credits from learner
      if (_uid != null) {
        await _db.collection('users').doc(_uid).update({
          'credits': FieldValue.increment(-(widget.skill['credits'] as int? ?? 0)),
        });
      }

      // Add credits to teacher
      final teacherId = widget.skill['teacherId'];
      if (teacherId != null) {
        await _db.collection('users').doc(teacherId).update({
          'credits': FieldValue.increment(widget.skill['credits'] as int? ?? 0),
        });
      }

      // Log transaction for learner
      if (_uid != null) {
        await _db.collection('transactions').add({
          'userId': _uid,
          'title': widget.skill['title'],
          'person': widget.skill['teacher'],
          'type': 'spent',
          'credits': widget.skill['credits'],
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      // Log transaction for teacher
      if (teacherId != null) {
        await _db.collection('transactions').add({
          'userId': teacherId,
          'title': 'Taught ${widget.skill['title']}',
          'person': 'Learner',
          'type': 'earned',
          'credits': widget.skill['credits'],
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      setState(() => _isSubmitted = true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goHome() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (route) => false,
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
        title: const Text('Rate Session',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: _isSubmitted ? _buildSuccessView() : _buildRatingForm(),
      ),
    );
  }

  Widget _buildRatingForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              const Icon(Icons.check_circle, color: Colors.white, size: 50),
              const SizedBox(height: 12),
              const Text('Session Completed! 🎉',
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(widget.skill['title'] ?? '', style: const TextStyle(color: Colors.white70, fontSize: 15)),
              const SizedBox(height: 6),
              Text('with ${widget.skill['teacher'] ?? ''}',
                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.diamond_outlined, color: Color(0xFF6C63FF), size: 28),
              const SizedBox(width: 10),
              Text('${widget.skill['credits']} Credits Used',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF6C63FF))),
            ],
          ),
        ),
        const SizedBox(height: 28),
        const Text('How was your session?',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
        const SizedBox(height: 8),
        const Text('Tap a star to rate', style: TextStyle(color: Colors.grey, fontSize: 14)),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (index) {
            return GestureDetector(
              onTap: () => setState(() => _rating = index + 1),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(index < _rating ? Icons.star : Icons.star_border, color: Colors.amber, size: 44),
              ),
            );
          }),
        ),
        const SizedBox(height: 8),
        Text(
          _rating == 0 ? 'No rating yet' : _rating == 1 ? '😞 Poor' : _rating == 2 ? '😐 Fair' : _rating == 3 ? '🙂 Good' : _rating == 4 ? '😊 Very Good' : '🤩 Excellent!',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _rating == 0 ? Colors.grey : Colors.amber.shade700),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _feedbackController,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: 'Write your feedback here... (optional)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            filled: true,
            fillColor: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('Quick Tags:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ['Great Teacher', 'Very Helpful', 'Clear Explanation', 'Patient', 'On Time', 'Recommend']
              .map((tag) => GestureDetector(
                    onTap: () {
                      final current = _feedbackController.text;
                      _feedbackController.text = current.isEmpty ? tag : '$current, $tag';
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6C63FF).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF6C63FF).withOpacity(0.3)),
                      ),
                      child: Text(tag,
                          style: const TextStyle(color: Color(0xFF6C63FF), fontSize: 13, fontWeight: FontWeight.w500)),
                    ),
                  ))
              .toList(),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)]),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: const Color(0xFF6C63FF).withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))],
            ),
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _submitRating,
              icon: _isLoading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.send),
              label: const Text('Submit Feedback', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(onPressed: _goHome, child: const Text('Skip for now', style: TextStyle(color: Colors.grey))),
      ],
    );
  }

  Widget _buildSuccessView() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 60),
        Container(
          height: 120,
          width: 120,
          decoration: BoxDecoration(color: Colors.green.withOpacity(0.1), shape: BoxShape.circle),
          child: const Icon(Icons.check_circle, color: Colors.green, size: 80),
        ),
        const SizedBox(height: 24),
        const Text('Thank You! 🙏',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black87)),
        const SizedBox(height: 8),
        const Text('Your feedback helps build\na better community!',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 16)),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (index) => Icon(
            index < _rating ? Icons.star : Icons.star_border, color: Colors.amber, size: 36)),
        ),
        const SizedBox(height: 40),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _goHome,
            icon: const Icon(Icons.home),
            label: const Text('Back to Home', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6C63FF),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ],
    );
  }
}
