import 'package:cloud_firestore/cloud_firestore.dart';

class SeedService {
  static final _db = FirebaseFirestore.instance;

  static Future<void> seedSkillsIfEmpty() async {
    final existing = await _db.collection('skills').count().get();
    if ((existing.count ?? 0) >= 20) return;

    final skills = [
      {'title': 'Flutter Development', 'description': 'Build beautiful cross-platform apps with Flutter & Dart.', 'category': 'Technology', 'mode': 'Online', 'credits': 20, 'teacher': 'Arjun K', 'location': 'Chennai', 'rating': 4.8},
      {'title': 'Python Programming', 'description': 'Learn Python from basics to advanced with real projects.', 'category': 'Technology', 'mode': 'Online', 'credits': 25, 'teacher': 'Priya M', 'location': 'Bangalore', 'rating': 4.9},
      {'title': 'UI/UX Design', 'description': 'Design stunning user interfaces using Figma and Adobe XD.', 'category': 'Design', 'mode': 'Online', 'credits': 15, 'teacher': 'Sneha R', 'location': 'Mumbai', 'rating': 4.7},
      {'title': 'Web Development', 'description': 'Full stack web development with HTML, CSS, JS and React.', 'category': 'Technology', 'mode': 'Online', 'credits': 30, 'teacher': 'Rahul S', 'location': 'Hyderabad', 'rating': 4.6},
      {'title': 'Data Science', 'description': 'Data analysis, visualization and machine learning basics.', 'category': 'Technology', 'mode': 'Online', 'credits': 35, 'teacher': 'Kavya T', 'location': 'Pune', 'rating': 4.8},
      {'title': 'Guitar Basics', 'description': 'Learn acoustic guitar from scratch with popular songs.', 'category': 'Music', 'mode': 'Offline', 'credits': 10, 'teacher': 'Priya M', 'location': 'Coimbatore', 'rating': 4.7},
      {'title': 'Spoken English', 'description': 'Improve your English speaking and communication skills.', 'category': 'Language', 'mode': 'Online', 'credits': 12, 'teacher': 'Arun K', 'location': 'Chennai', 'rating': 4.6},
      {'title': 'Photography', 'description': 'Master DSLR photography, composition and editing.', 'category': 'Photography', 'mode': 'Offline', 'credits': 18, 'teacher': 'Meena R', 'location': 'Salem', 'rating': 4.4},
      {'title': 'Data Science Advanced', 'description': 'Advanced data science with Python, pandas and ML.', 'category': 'Technology', 'mode': 'Online', 'credits': 30, 'teacher': 'Ravi T', 'location': 'Bangalore', 'rating': 4.9},
      {'title': 'Cooking Basics', 'description': 'Learn to cook delicious Indian and continental dishes.', 'category': 'Cooking', 'mode': 'Offline', 'credits': 8, 'teacher': 'Anita S', 'location': 'Coimbatore', 'rating': 4.3},
      {'title': 'Graphic Design', 'description': 'Create stunning visuals using Photoshop and Illustrator.', 'category': 'Design', 'mode': 'Online', 'credits': 20, 'teacher': 'Kiran M', 'location': 'Chennai', 'rating': 4.5},
      {'title': 'Yoga & Meditation', 'description': 'Daily yoga routines and meditation for mental wellness.', 'category': 'Fitness', 'mode': 'Offline', 'credits': 15, 'teacher': 'Preethi R', 'location': 'Salem', 'rating': 4.8},
      {'title': 'French Language', 'description': 'Beginner to intermediate French for travel and work.', 'category': 'Language', 'mode': 'Online', 'credits': 22, 'teacher': 'Divya K', 'location': 'Bangalore', 'rating': 4.6},
      {'title': 'Machine Learning', 'description': 'Build ML models using Python, scikit-learn and TensorFlow.', 'category': 'Technology', 'mode': 'Online', 'credits': 40, 'teacher': 'Suresh B', 'location': 'Hyderabad', 'rating': 4.9},
      {'title': 'Video Editing', 'description': 'Edit professional videos using Premiere Pro and DaVinci.', 'category': 'Design', 'mode': 'Online', 'credits': 22, 'teacher': 'Karthik M', 'location': 'Chennai', 'rating': 4.6},
      {'title': 'Public Speaking', 'description': 'Overcome stage fear and speak confidently in public.', 'category': 'Language', 'mode': 'Online', 'credits': 15, 'teacher': 'Nisha G', 'location': 'Mumbai', 'rating': 4.7},
      {'title': 'Chess Strategy', 'description': 'Learn chess openings, tactics and endgame strategies.', 'category': 'Games', 'mode': 'Online', 'credits': 8, 'teacher': 'Arun J', 'location': 'Coimbatore', 'rating': 4.5},
      {'title': 'Dance - Bharatanatyam', 'description': 'Classical Indian dance form with basic to advanced moves.', 'category': 'Dance', 'mode': 'Offline', 'credits': 12, 'teacher': 'Revathi K', 'location': 'Trichy', 'rating': 4.9},
      {'title': 'Finance & Investing', 'description': 'Learn stock market, mutual funds and personal finance.', 'category': 'Finance', 'mode': 'Online', 'credits': 25, 'teacher': 'Vijay C', 'location': 'Bangalore', 'rating': 4.7},
      {'title': 'Drawing & Sketching', 'description': 'Learn pencil sketching, shading and portrait drawing.', 'category': 'Art', 'mode': 'Offline', 'credits': 10, 'teacher': 'Pooja L', 'location': 'Madurai', 'rating': 4.6},
      {'title': 'Digital Marketing', 'description': 'SEO, social media marketing and Google Ads mastery.', 'category': 'Technology', 'mode': 'Online', 'credits': 28, 'teacher': 'Sanjay P', 'location': 'Mumbai', 'rating': 4.8},
      {'title': 'Web Development', 'description': 'Full stack web development with HTML, CSS, JS and React.', 'category': 'Technology', 'mode': 'Online', 'credits': 30, 'teacher': 'Rahul S', 'location': 'Hyderabad', 'rating': 4.6},
    ];

    final batch = _db.batch();
    for (final skill in skills) {
      final ref = _db.collection('skills').doc();
      batch.set(ref, {
        ...skill,
        'teacherId': 'seed',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
}
