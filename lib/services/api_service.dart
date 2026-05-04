import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ApiService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  String get _uid => _auth.currentUser!.uid;

  Future<void> addSkill({
    required String title,
    required String description,
    required String category,
    required String mode,
    required int credits,
  }) async {
    final userDoc = await _db.collection('users').doc(_uid).get();
    final teacherName = userDoc.data()?['name'] ?? 'Unknown';
    final location = userDoc.data()?['location'] ?? 'Not specified';
    
    await _db.collection('skills').add({
      'title': title,
      'description': description,
      'category': category,
      'mode': mode,
      'credits': credits,
      'teacherId': _uid,
      'teacher': teacherName,
      'location': location,
      'rating': 0.0,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot> getSkills() =>
      _db.collection('skills').orderBy('createdAt', descending: true).snapshots();

  Stream<QuerySnapshot> getMySkills() => _db
      .collection('skills')
      .where('teacherId', isEqualTo: _uid)
      .snapshots();

  Future<void> requestSession({
    required String skillId,
    required String teacherId,
    required String skillTitle,
    required int credits,
  }) async {
    final userDoc = await _db.collection('users').doc(_uid).get();
    final learnerName = userDoc.data()?['name'] ?? 'Unknown';
    final learnerCredits = userDoc.data()?['credits'] ?? 0;
    
    if (learnerCredits < credits) {
      throw Exception('Insufficient credits! You need $credits credits but only have $learnerCredits.');
    }
    
    await _db.collection('sessions').add({
      'skillId': skillId,
      'skillTitle': skillTitle,
      'teacherId': teacherId,
      'learnerId': _uid,
      'learnerName': learnerName,
      'credits': credits,
      'status': 'Pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> submitRating({
    required String sessionId,
    required String teacherId,
    required int rating,
    required String feedback,
  }) async {
    await _db.collection('ratings').add({
      'sessionId': sessionId,
      'teacherId': teacherId,
      'learnerId': _uid,
      'rating': rating,
      'feedback': feedback,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot> getMySessions() => _db
      .collection('sessions')
      .where('teacherId', isEqualTo: _uid)
      .snapshots();

  Stream<QuerySnapshot> getMyLearnings() => _db
      .collection('sessions')
      .where('learnerId', isEqualTo: _uid)
      .snapshots();
}
