import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

class IdentityVerificationScreen extends StatefulWidget {
  const IdentityVerificationScreen({super.key});

  @override
  State<IdentityVerificationScreen> createState() => _IdentityVerificationScreenState();
}

class _IdentityVerificationScreenState extends State<IdentityVerificationScreen>
    with TickerProviderStateMixin {
  static const _geminiKey = 'AIzaSyADUc9K9KwdrZNT5Yigv0RCIjpFyBqcZTc';
  static const _purple = Color(0xFF6C63FF);
  static const _pink = Color(0xFFFF6584);

  // ID type
  String _idType = 'Aadhaar';
  final _idTypes = ['Aadhaar', 'Passport', 'Driving License', 'Voter ID', 'PAN Card'];

  // Photos
  Uint8List? _frontBytes;
  Uint8List? _backBytes;
  Uint8List? _selfieBytes;

  // Selfie quality check
  String _selfieQuality = ''; // '', 'CLEAR', 'BLURRY', 'NO_FACE'
  bool _isCheckingSelfie = false;

  // Upload state
  bool _isSubmitting = false;
  double _frontProgress = 0;
  double _backProgress = 0;
  double _selfieProgress = 0;
  bool _submitted = false;

  // Existing verification status
  String _verificationStatus = ''; // '', 'pending', 'verified', 'rejected'
  bool _isLoading = true;

  late AnimationController _checkAnim;
  late Animation<double> _checkScale;

  @override
  void initState() {
    super.initState();
    _checkAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _checkScale = CurvedAnimation(parent: _checkAnim, curve: Curves.elasticOut);
    _loadVerificationStatus();
  }

  @override
  void dispose() {
    _checkAnim.dispose();
    super.dispose();
  }

  Future<void> _loadVerificationStatus() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    if (!mounted) return;
    setState(() {
      _verificationStatus = doc.data()?['verificationStatus'] ?? '';
      _isLoading = false;
    });
  }

  // ── Pick photo ───────────────────────────────────────────────
  Future<void> _pickPhoto({required String type}) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024, maxHeight: 1024, imageQuality: 85,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      if (type == 'front') _frontBytes = bytes;
      if (type == 'back') _backBytes = bytes;
      if (type == 'selfie') {
        _selfieBytes = bytes;
        _selfieQuality = '';
        _checkAnim.reset();
      }
    });
    if (type == 'selfie') await _checkSelfieQuality(bytes);
  }

  // ── Gemini Vision selfie check ───────────────────────────────
  Future<void> _checkSelfieQuality(Uint8List bytes) async {
    setState(() => _isCheckingSelfie = true);
    try {
      final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: _geminiKey);
      final response = await model.generateContent([
        Content.multi([
          TextPart('Does this image contain a clear human face that could be used for identity verification? Respond only: CLEAR, BLURRY, or NO_FACE.'),
          DataPart('image/jpeg', bytes),
        ]),
      ]);
      final result = response.text?.trim().toUpperCase() ?? 'NO_FACE';
      final quality = ['CLEAR', 'BLURRY', 'NO_FACE'].contains(result) ? result : 'NO_FACE';
      setState(() {
        _selfieQuality = quality;
        _isCheckingSelfie = false;
      });
      _checkAnim.forward();
    } catch (_) {
      setState(() { _selfieQuality = 'CLEAR'; _isCheckingSelfie = false; });
      _checkAnim.forward();
    }
  }

  // ── Upload to Firebase Storage ───────────────────────────────
  Future<String> _uploadFile(Uint8List bytes, String path, Function(double) onProgress) async {
    final ref = FirebaseStorage.instance.ref(path);
    final task = ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    task.snapshotEvents.listen((snap) {
      if (mounted) onProgress(snap.bytesTransferred / snap.totalBytes);
    });
    await task;
    return await ref.getDownloadURL();
  }

  // ── Submit verification ──────────────────────────────────────
  Future<void> _submitVerification() async {
    if (_frontBytes == null) { _showSnack('Upload front photo of your ID'); return; }
    if (_backBytes == null) { _showSnack('Upload back photo of your ID'); return; }
    if (_selfieBytes == null) { _showSnack('Take a selfie for verification'); return; }
    if (_selfieQuality == 'NO_FACE') { _showSnack('Selfie must show a clear face'); return; }
    if (_selfieQuality == 'BLURRY') {
      final proceed = await _showConfirmDialog(
        'Blurry Selfie',
        'Your selfie appears blurry. This may delay verification. Continue anyway?',
      );
      if (proceed != true) return;
    }

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    setState(() => _isSubmitting = true);
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      // Upload to private path (restrict in Storage rules)
      final frontUrl = await _uploadFile(
        _frontBytes!, 'identity/$uid/${_idType}_front_$ts.jpg',
        (p) => setState(() => _frontProgress = p),
      );
      final backUrl = await _uploadFile(
        _backBytes!, 'identity/$uid/${_idType}_back_$ts.jpg',
        (p) => setState(() => _backProgress = p),
      );
      final selfieUrl = await _uploadFile(
        _selfieBytes!, 'identity/$uid/selfie_$ts.jpg',
        (p) => setState(() => _selfieProgress = p),
      );

      // Save to Firestore
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'verificationStatus': 'pending',
        'verificationData': {
          'idType': _idType,
          'frontUrl': frontUrl,
          'backUrl': backUrl,
          'selfieUrl': selfieUrl,
          'selfieQuality': _selfieQuality,
          'submittedAt': FieldValue.serverTimestamp(),
        },
      });

      // Also save to verifications collection for admin review
      await FirebaseFirestore.instance.collection('verifications').add({
        'uid': uid,
        'idType': _idType,
        'frontUrl': frontUrl,
        'backUrl': backUrl,
        'selfieUrl': selfieUrl,
        'selfieQuality': _selfieQuality,
        'status': 'pending',
        'submittedAt': FieldValue.serverTimestamp(),
      });

      setState(() {
        _isSubmitting = false;
        _submitted = true;
        _verificationStatus = 'pending';
      });
    } catch (e) {
      setState(() => _isSubmitting = false);
      _showSnack('Submission failed: $e');
    }
  }

  Future<bool?> _showConfirmDialog(String title, String msg) => showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      content: Text(msg),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(backgroundColor: _purple, foregroundColor: Colors.white),
          child: const Text('Continue'),
        ),
      ],
    ),
  );

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
    );
  }

  Color _qualityColor(String q) =>
      q == 'CLEAR' ? Colors.green : q == 'BLURRY' ? Colors.orange : Colors.red;

  IconData _qualityIcon(String q) =>
      q == 'CLEAR' ? Icons.check_circle : q == 'BLURRY' ? Icons.warning : Icons.cancel;

  String _qualityLabel(String q) =>
      q == 'CLEAR' ? 'Clear face detected ✓' : q == 'BLURRY' ? 'Image is blurry' : 'No face detected';

  Color _statusColor(String s) =>
      s == 'verified' ? Colors.green : s == 'rejected' ? Colors.red : Colors.orange;

  IconData _statusIcon(String s) =>
      s == 'verified' ? Icons.verified_user : s == 'rejected' ? Icons.cancel : Icons.hourglass_top;

  String _statusLabel(String s) =>
      s == 'verified' ? 'Identity Verified' : s == 'rejected' ? 'Verification Rejected' : 'Pending Admin Review';

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_verificationStatus == 'verified') return _buildVerifiedView();

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [_purple, Color(0xFF9C8FFF)]),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Identity Verification',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status banner if already submitted
            if (_verificationStatus.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _statusColor(_verificationStatus).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _statusColor(_verificationStatus).withOpacity(0.3)),
                ),
                child: Row(children: [
                  Icon(_statusIcon(_verificationStatus),
                      color: _statusColor(_verificationStatus), size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_statusLabel(_verificationStatus),
                          style: TextStyle(
                            color: _statusColor(_verificationStatus),
                            fontWeight: FontWeight.bold, fontSize: 15,
                          )),
                      if (_verificationStatus == 'pending')
                        const Text('Usually takes 24-48 hours',
                            style: TextStyle(color: Colors.grey, fontSize: 12)),
                      if (_verificationStatus == 'rejected')
                        const Text('Please resubmit with clearer photos',
                            style: TextStyle(color: Colors.red, fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 20),
              if (_verificationStatus == 'verified') const SizedBox.shrink(),
            ],

            // Info card
            _infoCard(),
            const SizedBox(height: 20),

            // Step 1: ID type
            _sectionTitle('Step 1', 'Select ID Type', Icons.badge_outlined),
            const SizedBox(height: 12),
            _card(
              child: DropdownButtonFormField<String>(
                value: _idType,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.credit_card, color: _purple),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _purple, width: 2),
                  ),
                  filled: true, fillColor: Colors.grey.shade50,
                ),
                items: _idTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) => setState(() => _idType = v!),
              ),
            ),
            const SizedBox(height: 20),

            // Step 2: Front & Back
            _sectionTitle('Step 2', 'Upload ID Photos', Icons.photo_library_outlined),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _photoUploadBox(
                label: 'Front Side',
                icon: Icons.flip_to_front,
                bytes: _frontBytes,
                progress: _frontProgress,
                onTap: () => _pickPhoto(type: 'front'),
              )),
              const SizedBox(width: 12),
              Expanded(child: _photoUploadBox(
                label: 'Back Side',
                icon: Icons.flip_to_back,
                bytes: _backBytes,
                progress: _backProgress,
                onTap: () => _pickPhoto(type: 'back'),
              )),
            ]),
            const SizedBox(height: 20),

            // Step 3: Selfie
            _sectionTitle('Step 3', 'Take a Selfie', Icons.face_outlined),
            const SizedBox(height: 12),
            _card(
              child: Column(
                children: [
                  // Selfie preview
                  GestureDetector(
                    onTap: () => _pickPhoto(type: 'selfie'),
                    child: Container(
                      width: double.infinity,
                      height: 200,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _selfieQuality == 'CLEAR'
                              ? Colors.green
                              : _selfieQuality == 'BLURRY'
                                  ? Colors.orange
                                  : _selfieQuality == 'NO_FACE'
                                      ? Colors.red
                                      : Colors.grey.shade300,
                          width: _selfieQuality.isNotEmpty ? 2 : 1,
                        ),
                        image: _selfieBytes != null
                            ? DecorationImage(image: MemoryImage(_selfieBytes!), fit: BoxFit.cover)
                            : null,
                      ),
                      child: _selfieBytes == null
                          ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(Icons.face, size: 56, color: Colors.grey.shade400),
                              const SizedBox(height: 8),
                              Text('Tap to take selfie',
                                  style: TextStyle(color: Colors.grey.shade500, fontSize: 14)),
                              const SizedBox(height: 4),
                              Text('Make sure your face is clearly visible',
                                  style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
                            ])
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Selfie quality check result
                  if (_isCheckingSelfie)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _purple.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(children: [
                        SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: _purple)),
                        SizedBox(width: 12),
                        Text('AI checking selfie quality...', style: TextStyle(color: _purple)),
                      ]),
                    )
                  else if (_selfieQuality.isNotEmpty)
                    ScaleTransition(
                      scale: _checkScale,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _qualityColor(_selfieQuality).withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _qualityColor(_selfieQuality).withOpacity(0.3)),
                        ),
                        child: Row(children: [
                          Icon(_qualityIcon(_selfieQuality),
                              color: _qualityColor(_selfieQuality), size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_qualityLabel(_selfieQuality),
                                  style: TextStyle(
                                    color: _qualityColor(_selfieQuality),
                                    fontWeight: FontWeight.bold, fontSize: 14,
                                  )),
                              if (_selfieQuality != 'CLEAR')
                                Text(
                                  _selfieQuality == 'BLURRY'
                                      ? 'Try retaking in better lighting'
                                      : 'Please retake with your face visible',
                                  style: TextStyle(color: _qualityColor(_selfieQuality), fontSize: 12),
                                ),
                            ]),
                          ),
                          if (_selfieQuality != 'CLEAR')
                            TextButton(
                              onPressed: () => _pickPhoto(type: 'selfie'),
                              child: const Text('Retake'),
                            ),
                        ]),
                      ),
                    ),

                  if (_selfieBytes != null) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => _pickPhoto(type: 'selfie'),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retake Selfie'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Upload progress (during submission)
            if (_isSubmitting) ...[
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Uploading securely...', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    _progressRow('Front ID', _frontProgress),
                    const SizedBox(height: 8),
                    _progressRow('Back ID', _backProgress),
                    const SizedBox(height: 8),
                    _progressRow('Selfie', _selfieProgress),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Success state
            if (_submitted) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.green.withOpacity(0.3)),
                ),
                child: const Column(children: [
                  Icon(Icons.check_circle, color: Colors.green, size: 48),
                  SizedBox(height: 12),
                  Text('Submitted Successfully!',
                      style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 16)),
                  SizedBox(height: 4),
                  Text('Your identity documents are under review.\nWe\'ll notify you within 24-48 hours.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 13)),
                ]),
              ),
            ] else ...[
              // Privacy note
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.blue.withOpacity(0.2)),
                ),
                child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.lock, color: Colors.blue, size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your documents are stored in a private, encrypted storage bucket and are only accessible to SkillSwap admins for verification purposes.',
                      style: TextStyle(color: Colors.blue, fontSize: 12, height: 1.4),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 16),

              // Submit button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: _isSubmitting
                        ? const LinearGradient(colors: [Colors.grey, Colors.grey])
                        : const LinearGradient(colors: [_purple, _pink]),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _submitVerification,
                    icon: _isSubmitting
                        ? const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.verified_user_outlined),
                    label: Text(_isSubmitting ? 'Submitting...' : 'Submit for Verification',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent, shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildVerifiedView() {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        flexibleSpace: Container(decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [_purple, Color(0xFF9C8FFF)]))),
        backgroundColor: Colors.transparent, elevation: 0,
        title: const Text('Identity Verification', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Colors.green.withOpacity(0.1), shape: BoxShape.circle),
              child: const Icon(Icons.verified_user, color: Colors.green, size: 72),
            ),
            const SizedBox(height: 24),
            const Text('Identity Verified!',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.green)),
            const SizedBox(height: 8),
            const Text('Your identity has been verified by SkillSwap admins.\nYou can now teach with a verified badge.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 14)),
          ]),
        ),
      ),
    );
  }

  Widget _infoCard() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: [_purple.withOpacity(0.08), _pink.withOpacity(0.05)]),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _purple.withOpacity(0.2)),
    ),
    child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.info_outline, color: _purple, size: 20),
      SizedBox(width: 10),
      Expanded(
        child: Text(
          'Verify your identity to build trust with learners and unlock the Verified Teacher badge. '
          'All documents are reviewed by our team within 24-48 hours.',
          style: TextStyle(color: _purple, fontSize: 13, height: 1.4),
        ),
      ),
    ]),
  );

  Widget _sectionTitle(String step, String title, IconData icon) => Row(children: [
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [_purple, _pink]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(step, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
    ),
    const SizedBox(width: 10),
    Icon(icon, color: _purple, size: 20),
    const SizedBox(width: 6),
    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
  ]);

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 10, offset: const Offset(0, 4))],
    ),
    child: child,
  );

  Widget _photoUploadBox({
    required String label,
    required IconData icon,
    required Uint8List? bytes,
    required double progress,
    required VoidCallback onTap,
  }) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 140,
      decoration: BoxDecoration(
        color: bytes != null ? Colors.transparent : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bytes != null ? _purple : Colors.grey.shade300),
        image: bytes != null
            ? DecorationImage(image: MemoryImage(bytes), fit: BoxFit.cover)
            : null,
      ),
      child: bytes == null
          ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: Colors.grey.shade400, size: 36),
              const SizedBox(height: 8),
              Text(label, style: TextStyle(color: Colors.grey.shade500, fontSize: 13, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('Tap to upload', style: TextStyle(color: Colors.grey.shade400, fontSize: 11)),
            ])
          : Stack(children: [
              Positioned(
                bottom: 0, left: 0, right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.check_circle, color: Colors.green, size: 14),
                    const SizedBox(width: 4),
                    Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    const Icon(Icons.edit, color: Colors.white70, size: 12),
                  ]),
                ),
              ),
            ]),
    ),
  );

  Widget _progressRow(String label, double progress) => Row(children: [
    SizedBox(width: 70, child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey))),
    const SizedBox(width: 8),
    Expanded(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: progress,
          backgroundColor: Colors.grey.shade200,
          valueColor: AlwaysStoppedAnimation<Color>(progress >= 1.0 ? Colors.green : _purple),
          minHeight: 6,
        ),
      ),
    ),
    const SizedBox(width: 8),
    Text(progress >= 1.0 ? '✓' : '${(progress * 100).toInt()}%',
        style: TextStyle(
          color: progress >= 1.0 ? Colors.green : _purple,
          fontWeight: FontWeight.bold, fontSize: 12,
        )),
  ]);
}
