import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:skillswap/services/auth_service.dart';

class CreditsScreen extends StatefulWidget {
  const CreditsScreen({super.key});

  @override
  State<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends State<CreditsScreen> {
  final _db = FirebaseFirestore.instance;
  final _auth = AuthService();

  static const _razorpayKey = 'rzp_test_SfiKTrPcl1CgSh';

  void _openPayment({required int credits, required int amountInPaise}) async {
    if (!kIsWeb) {
      // Razorpay web SDK not available on mobile — show coming soon
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment coming soon on mobile!'), backgroundColor: Color(0xFF6C63FF)),
        );
      }
      return;
    }

    // Web only — use dart:js via conditional import
    _openRazorpayWeb(credits: credits, amountInPaise: amountInPaise);
  }

  void _openRazorpayWeb({required int credits, required int amountInPaise}) async {
    // ignore: undefined_prefixed_name, avoid_web_libraries_in_flutter
    // This block only runs on web where dart:js is available
    try {
      // ignore: undefined_prefixed_name
      final js = _getJs();
      if (js == null) return;
      final user = _auth.currentUser;
      if (user == null) return;
      final userDoc = await _db.collection('users').doc(user.uid).get();
      final userName = userDoc.data()?['name'] ?? '';
      js.callMethod('openRazorpay', [
        _razorpayKey, amountInPaise, user.email ?? '', userName,
        '$credits Credits Pack',
        _allowInterop((paymentId) => _addCreditsAfterPayment(user.uid, credits, paymentId.toString())),
        _allowInterop((error) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Payment failed: $error'), backgroundColor: Colors.red));
        }),
      ]);
    } catch (_) {}
  }

  // Stubs — actual implementation via conditional import on web
  dynamic _getJs() => null;
  dynamic _allowInterop(Function f) => f;

  Future<void> _addCreditsAfterPayment(
      String uid, int credits, String paymentId) async {
    await _db.collection('users').doc(uid).update({
      'credits': FieldValue.increment(credits),
    });
    await _db.collection('transactions').add({
      'userId': uid,
      'title': 'Purchased $credits Credits',
      'type': 'purchased',
      'credits': credits,
      'paymentId': paymentId,
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$credits credits added! 🎉'),
          backgroundColor: const Color(0xFF6C63FF),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFF8B85FF)]),
          ),
        ),
        backgroundColor: Colors.transparent,
        automaticallyImplyLeading: true,
        elevation: 0,
        title: const Text('Credits Wallet',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StreamBuilder<DocumentSnapshot>(
              stream: uid != null
                  ? _db.collection('users').doc(uid).snapshots()
                  : null,
              builder: (context, snap) {
                final data =
                    snap.data?.data() as Map<String, dynamic>? ?? {};
                final balance = data['credits'] ?? 0;
                final role = data['role'] ?? 'Both';
                return Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Current Balance',
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 14)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.diamond,
                                  color: Colors.white, size: 32),
                              const SizedBox(width: 8),
                              Text('$balance Credits',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 32,
                                      fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            role == 'Learn'
                                ? 'Buy credits to continue learning!'
                                : 'Teach more to earn more credits!',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          if (balance < 50) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.red.withOpacity(0.3),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                  '⚠️ Low credits! Buy more to continue learning.',
                                  style: TextStyle(
                                      color: Colors.white, fontSize: 12)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.grey.withOpacity(0.08),
                              blurRadius: 8,
                              offset: const Offset(0, 4))
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('🛒 Buy Credits',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                  child: _buyCard(
                                      credits: 100,
                                      price: '₹200',
                                      amountInPaise: 20000,
                                      tag: '')),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: _buyCard(
                                      credits: 500,
                                      price: '₹700',
                                      amountInPaise: 70000,
                                      tag: '🔥 Best Value')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            StreamBuilder<DocumentSnapshot>(
              stream: uid != null ? _db.collection('users').doc(uid).snapshots() : null,
              builder: (context, snap) {
                final role = (snap.data?.data() as Map<String, dynamic>?)?['role'] ?? 'Both';
                if (role == 'Learn') return const SizedBox.shrink();
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.grey.withOpacity(0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 4))
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('💡 How to Earn Credits',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      _earnTip(Icons.cast_for_education, 'Teach a skill session',
                          '+10 to +30 Credits'),
                      _earnTip(Icons.star, 'Get 5 star rating', '+5 Bonus Credits'),
                      _earnTip(Icons.people, 'Refer a friend', '+10 Credits'),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            const Text('Transaction History',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87)),
            const SizedBox(height: 12),
            StreamBuilder<QuerySnapshot>(
              stream: uid != null
                  ? _db
                      .collection('transactions')
                      .where('userId', isEqualTo: uid)
                      .orderBy('createdAt', descending: true)
                      .snapshots()
                  : null,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Text('No transactions yet.',
                      style: TextStyle(color: Colors.grey));
                }
                return Column(
                  children: snapshot.data!.docs.map((doc) {
                    final t = doc.data() as Map<String, dynamic>;
                    final isEarned =
                        t['type'] == 'earned' || t['type'] == 'purchased';
                    String dateStr = '';
                    final ts = t['createdAt'];
                    if (ts != null) {
                      try {
                        final dt = ts.toDate();
                        dateStr = '${dt.day}/${dt.month}/${dt.year}';
                      } catch (_) {}
                    }
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.grey.withOpacity(0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 3))
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isEarned
                                  ? Colors.green.withOpacity(0.1)
                                  : Colors.red.withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              t['type'] == 'purchased'
                                  ? Icons.shopping_cart
                                  : isEarned
                                      ? Icons.cast_for_education
                                      : Icons.school,
                              color: isEarned ? Colors.green : Colors.red,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(t['title'] ?? '',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14)),
                                if (t['person'] != null)
                                  Text(
                                      '${isEarned ? "From" : "To"}: ${t['person']}',
                                      style: const TextStyle(
                                          color: Colors.grey, fontSize: 12)),
                                Text(dateStr,
                                    style: const TextStyle(
                                        color: Colors.grey, fontSize: 11)),
                              ],
                            ),
                          ),
                          Text(
                            '${isEarned ? "+" : "-"}${t['credits']}',
                            style: TextStyle(
                                color: isEarned ? Colors.green : Colors.red,
                                fontWeight: FontWeight.bold,
                                fontSize: 18),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buyCard(
      {required int credits,
      required String price,
      required int amountInPaise,
      required String tag}) {
    final isPrimary = credits == 500;
    return GestureDetector(
      onTap: () => _openPayment(credits: credits, amountInPaise: amountInPaise),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isPrimary ? const Color(0xFF6C63FF) : const Color(0xFFF5F5FF),
          borderRadius: BorderRadius.circular(16),
          border:
              Border.all(color: const Color(0xFF6C63FF).withOpacity(0.3)),
        ),
        child: Column(
          children: [
            if (tag.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: Colors.orange,
                    borderRadius: BorderRadius.circular(10)),
                child: Text(tag,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold)),
              ),
            Icon(Icons.diamond,
                color: isPrimary ? Colors.white : const Color(0xFF6C63FF),
                size: 28),
            const SizedBox(height: 6),
            Text('$credits Credits',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isPrimary
                        ? Colors.white
                        : const Color(0xFF6C63FF))),
            const SizedBox(height: 4),
            Text(price,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: isPrimary ? Colors.white : Colors.black87)),
            const SizedBox(height: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isPrimary
                    ? Colors.white.withOpacity(0.2)
                    : const Color(0xFF6C63FF),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text('Buy Now',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _earnTip(IconData icon, String text, String credits) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF6C63FF), size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
          Text(credits,
              style: const TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                  fontSize: 13)),
        ],
      ),
    );
  }
}
