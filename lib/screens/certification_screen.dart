import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:file_picker/file_picker.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

class CertificationScreen extends StatefulWidget {
  final String skillName;
  const CertificationScreen({super.key, required this.skillName});

  @override
  State<CertificationScreen> createState() => _CertificationScreenState();
}

class _CertificationScreenState extends State<CertificationScreen> {
  static const _geminiKey = 'AIzaSyADUc9K9KwdrZNT5Yigv0RCIjpFyBqcZTc';
  static const _purple = Color(0xFF6C63FF);
  static const _pink = Color(0xFFFF6584);

  final _certNameCtrl = TextEditingController();
  final _institutionCtrl = TextEditingController();
  final _certNumberCtrl = TextEditingController();

  DateTime? _issueDate;
  DateTime? _expiryDate;

  // File state
  Uint8List? _fileBytes;
  String _fileName = '';
  String _fileType = ''; // 'image' or 'pdf'

  // Upload state
  double _uploadProgress = 0;
  bool _isUploading = false;
  bool _uploadDone = false;
  String _downloadUrl = '';

  // Gemini state
  bool _isChecking = false;
  String _aiAssessment = '';
  String _aiConfidence = ''; // 'High', 'Medium', 'Low'

  // Existing certs
  List<Map<String, dynamic>> _existingCerts = [];
  bool _isLoadingCerts = true;

  @override
  void initState() {
    super.initState();
    _loadExistingCerts();
  }

  @override
  void dispose() {
    _certNameCtrl.dispose();
    _institutionCtrl.dispose();
    _certNumberCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExistingCerts() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('certifications')
        .where('skillName', isEqualTo: widget.skillName)
        .orderBy('uploadedAt', descending: true)
        .get();
    if (!mounted) return;
    setState(() {
      _existingCerts = snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
      _isLoadingCerts = false;
    });
  }

  // ── File picker ──────────────────────────────────────────────
  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    setState(() {
      _fileBytes = file.bytes;
      _fileName = file.name;
      _fileType = file.extension?.toLowerCase() == 'pdf' ? 'pdf' : 'image';
      _uploadDone = false;
      _uploadProgress = 0;
      _aiAssessment = '';
    });
  }

  // ── Upload to Firebase Storage ───────────────────────────────
  Future<void> _uploadCertificate() async {
    if (_fileBytes == null) { _showSnack('Please select a file first'); return; }
    if (_certNameCtrl.text.trim().isEmpty) { _showSnack('Enter certificate name'); return; }
    if (_institutionCtrl.text.trim().isEmpty) { _showSnack('Enter issuing institution'); return; }
    if (_issueDate == null) { _showSnack('Select issue date'); return; }

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    setState(() { _isUploading = true; _uploadProgress = 0; });

    try {
      // Upload to Firebase Storage
      final ext = _fileType == 'pdf' ? 'pdf' : 'jpg';
      final path = 'certifications/$uid/${widget.skillName}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final ref = FirebaseStorage.instance.ref(path);

      final uploadTask = ref.putData(
        _fileBytes!,
        SettableMetadata(contentType: _fileType == 'pdf' ? 'application/pdf' : 'image/jpeg'),
      );

      uploadTask.snapshotEvents.listen((snap) {
        if (mounted) {
          setState(() => _uploadProgress = snap.bytesTransferred / snap.totalBytes);
        }
      });

      await uploadTask;
      _downloadUrl = await ref.getDownloadURL();

      setState(() { _isUploading = false; _uploadDone = true; _uploadProgress = 1.0; });

      // Save to Firestore
      final certData = {
        'skillName': widget.skillName,
        'certName': _certNameCtrl.text.trim(),
        'institution': _institutionCtrl.text.trim(),
        'certNumber': _certNumberCtrl.text.trim(),
        'issueDate': _issueDate?.toIso8601String(),
        'expiryDate': _expiryDate?.toIso8601String(),
        'fileUrl': _downloadUrl,
        'fileType': _fileType,
        'fileName': _fileName,
        'status': 'pending', // pending, approved, rejected
        'aiAssessment': '',
        'aiConfidence': '',
        'uploadedAt': FieldValue.serverTimestamp(),
      };

      final docRef = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('certifications')
          .add(certData);

      // Run Gemini AI pre-check
      await _runAiCheck(docRef.id, certData);

      // Reload certs
      await _loadExistingCerts();

      // Reset form
      setState(() {
        _fileBytes = null;
        _fileName = '';
        _certNameCtrl.clear();
        _institutionCtrl.clear();
        _certNumberCtrl.clear();
        _issueDate = null;
        _expiryDate = null;
        _uploadProgress = 0;
        _uploadDone = false;
      });
    } catch (e) {
      setState(() => _isUploading = false);
      _showSnack('Upload failed: $e');
    }
  }

  // ── Gemini AI pre-check ──────────────────────────────────────
  Future<void> _runAiCheck(String docId, Map<String, dynamic> certData) async {
    setState(() => _isChecking = true);
    try {
      final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: _geminiKey);
      final year = _issueDate != null ? _issueDate!.year.toString() : 'Unknown';
      final response = await model.generateContent([
        Content.text(
          'Based on this certificate metadata — '
          'Name: ${certData['certName']}, '
          'Institution: ${certData['institution']}, '
          'Year: $year — '
          'assess whether this appears to be a legitimate professional credential for teaching ${widget.skillName}. '
          'Reply in this exact format:\n'
          'CONFIDENCE: [High/Medium/Low]\n'
          'ASSESSMENT: [1-2 sentences]',
        ),
      ]);

      final text = response.text?.trim() ?? '';
      String confidence = 'Medium';
      String assessment = text;

      // Parse response
      final lines = text.split('\n');
      for (final line in lines) {
        if (line.startsWith('CONFIDENCE:')) {
          final val = line.replaceFirst('CONFIDENCE:', '').trim();
          if (['High', 'Medium', 'Low'].contains(val)) confidence = val;
        }
        if (line.startsWith('ASSESSMENT:')) {
          assessment = line.replaceFirst('ASSESSMENT:', '').trim();
        }
      }

      setState(() {
        _aiAssessment = assessment;
        _aiConfidence = confidence;
        _isChecking = false;
      });

      // Update Firestore with AI result
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('certifications')
            .doc(docId)
            .update({'aiAssessment': assessment, 'aiConfidence': confidence});
      }
    } catch (_) {
      setState(() { _isChecking = false; _aiAssessment = 'AI check unavailable.'; _aiConfidence = 'Medium'; });
    }
  }

  Future<void> _deleteCert(String docId, String fileUrl) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('certifications').doc(docId).delete();
      if (fileUrl.isNotEmpty) {
        await FirebaseStorage.instance.refFromURL(fileUrl).delete();
      }
      await _loadExistingCerts();
    } catch (_) {}
  }

  Future<void> _pickDate({required bool isIssue}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: isIssue ? (_issueDate ?? DateTime(2020)) : (_expiryDate ?? DateTime(now.year + 2, now.month)),
      firstDate: DateTime(1990),
      lastDate: isIssue ? now : DateTime(now.year + 20),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(primary: _purple)),
        child: child!,
      ),
    );
    if (picked != null) setState(() => isIssue ? _issueDate = picked : _expiryDate = picked);
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
    );
  }

  Color _confidenceColor(String c) =>
      c == 'High' ? Colors.green : c == 'Low' ? Colors.red : Colors.orange;

  IconData _confidenceIcon(String c) =>
      c == 'High' ? Icons.verified : c == 'Low' ? Icons.warning : Icons.info;

  String _formatDate(DateTime? d) =>
      d == null ? 'Not set' : '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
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
        title: Text('Certify: ${widget.skillName}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
            // Existing certs
            if (!_isLoadingCerts && _existingCerts.isNotEmpty) ...[
              const Text('Uploaded Certificates',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ..._existingCerts.map((cert) => _CertCard(
                cert: cert,
                onDelete: () => _deleteCert(cert['id'], cert['fileUrl'] ?? ''),
              )),
              const SizedBox(height: 24),
            ],

            // Upload new cert
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: _purple.withOpacity(0.1), shape: BoxShape.circle),
                      child: const Icon(Icons.upload_file, color: _purple),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Upload Certificate', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        Text('Image (JPG/PNG) or PDF', style: TextStyle(color: Colors.grey, fontSize: 12)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 16),

                  // File picker area
                  GestureDetector(
                    onTap: _pickFile,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: _fileBytes != null ? _purple.withOpacity(0.05) : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _fileBytes != null ? _purple : Colors.grey.shade300,
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            _fileType == 'pdf' ? Icons.picture_as_pdf : Icons.image_outlined,
                            color: _fileBytes != null ? _purple : Colors.grey,
                            size: 40,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _fileBytes != null ? _fileName : 'Tap to select file',
                            style: TextStyle(
                              color: _fileBytes != null ? _purple : Colors.grey,
                              fontWeight: _fileBytes != null ? FontWeight.bold : FontWeight.normal,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          if (_fileBytes != null)
                            Text('${(_fileBytes!.length / 1024).toStringAsFixed(1)} KB',
                                style: const TextStyle(color: Colors.grey, fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Certificate details
                  _field(_certNameCtrl, 'Certificate Name *', Icons.workspace_premium_outlined),
                  const SizedBox(height: 12),
                  _field(_institutionCtrl, 'Issuing Institution *', Icons.account_balance_outlined),
                  const SizedBox(height: 12),
                  _field(_certNumberCtrl, 'Certificate Number (optional)', Icons.numbers),
                  const SizedBox(height: 12),

                  // Date pickers
                  Row(children: [
                    Expanded(child: _datePicker('Issue Date *', _issueDate, () => _pickDate(isIssue: true))),
                    const SizedBox(width: 12),
                    Expanded(child: _datePicker('Expiry Date', _expiryDate, () => _pickDate(isIssue: false))),
                  ]),
                  const SizedBox(height: 20),

                  // Upload progress
                  if (_isUploading || _uploadDone) ...[
                    Row(children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _uploadProgress,
                            backgroundColor: Colors.grey.shade200,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              _uploadDone ? Colors.green : _purple,
                            ),
                            minHeight: 8,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        _uploadDone ? '✓ Done' : '${(_uploadProgress * 100).toInt()}%',
                        style: TextStyle(
                          color: _uploadDone ? Colors.green : _purple,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ]),
                    const SizedBox(height: 12),
                  ],

                  // Upload button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: _isUploading
                            ? const LinearGradient(colors: [Colors.grey, Colors.grey])
                            : const LinearGradient(colors: [_purple, _pink]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ElevatedButton.icon(
                        onPressed: _isUploading ? null : _uploadCertificate,
                        icon: _isUploading
                            ? const SizedBox(width: 18, height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.cloud_upload_outlined),
                        label: Text(_isUploading ? 'Uploading...' : 'Upload Certificate',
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
              ),
            ),

            // AI pre-check result
            if (_isChecking || _aiAssessment.isNotEmpty) ...[
              const SizedBox(height: 20),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.auto_awesome, color: Colors.amber, size: 20),
                      const SizedBox(width: 8),
                      const Text('AI Pre-Check Result',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      const Spacer(),
                      if (_aiConfidence.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _confidenceColor(_aiConfidence).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(_confidenceIcon(_aiConfidence),
                                color: _confidenceColor(_aiConfidence), size: 14),
                            const SizedBox(width: 4),
                            Text(_aiConfidence,
                                style: TextStyle(
                                  color: _confidenceColor(_aiConfidence),
                                  fontWeight: FontWeight.bold, fontSize: 12,
                                )),
                          ]),
                        ),
                    ]),
                    const SizedBox(height: 12),
                    if (_isChecking)
                      const Row(children: [
                        SizedBox(width: 16, height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: _purple)),
                        SizedBox(width: 10),
                        Text('Analyzing certificate...', style: TextStyle(color: Colors.grey)),
                      ])
                    else
                      Text(_aiAssessment,
                          style: const TextStyle(color: Colors.black87, fontSize: 14, height: 1.5)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.orange.withOpacity(0.3)),
                      ),
                      child: const Row(children: [
                        Icon(Icons.admin_panel_settings, color: Colors.orange, size: 16),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'This is an AI pre-check only. Final approval is done by SkillSwap admins.',
                            style: TextStyle(color: Colors.orange, fontSize: 12),
                          ),
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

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

  Widget _field(TextEditingController ctrl, String label, IconData icon) => TextField(
    controller: ctrl,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: _purple),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _purple, width: 2),
      ),
      filled: true, fillColor: Colors.grey.shade50,
    ),
  );

  Widget _datePicker(String label, DateTime? date, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: date != null ? _purple : Colors.grey.shade300),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
        const SizedBox(height: 4),
        Row(children: [
          Icon(Icons.calendar_today, size: 14, color: date != null ? _purple : Colors.grey),
          const SizedBox(width: 6),
          Text(_formatDate(date),
              style: TextStyle(
                color: date != null ? Colors.black87 : Colors.grey,
                fontWeight: date != null ? FontWeight.bold : FontWeight.normal,
                fontSize: 13,
              )),
        ]),
      ]),
    ),
  );
}

// ── Existing cert card ───────────────────────────────────────────
class _CertCard extends StatelessWidget {
  final Map<String, dynamic> cert;
  final VoidCallback onDelete;
  const _CertCard({required this.cert, required this.onDelete});

  static const _purple = Color(0xFF6C63FF);

  Color _statusColor(String s) =>
      s == 'approved' ? Colors.green : s == 'rejected' ? Colors.red : Colors.orange;

  IconData _statusIcon(String s) =>
      s == 'approved' ? Icons.verified : s == 'rejected' ? Icons.cancel : Icons.hourglass_top;

  String _statusLabel(String s) =>
      s == 'approved' ? 'Approved' : s == 'rejected' ? 'Rejected' : 'Pending Review';

  Color _confidenceColor(String c) =>
      c == 'High' ? Colors.green : c == 'Low' ? Colors.red : Colors.orange;

  @override
  Widget build(BuildContext context) {
    final status = cert['status'] ?? 'pending';
    final confidence = cert['aiConfidence'] ?? '';
    final assessment = cert['aiAssessment'] ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _purple.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                cert['fileType'] == 'pdf' ? Icons.picture_as_pdf : Icons.image,
                color: _purple, size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(cert['certName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                Text(cert['institution'] ?? '', style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _statusColor(status).withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(_statusIcon(status), color: _statusColor(status), size: 12),
                const SizedBox(width: 4),
                Text(_statusLabel(status),
                    style: TextStyle(color: _statusColor(status), fontSize: 11, fontWeight: FontWeight.bold)),
              ]),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onDelete,
              child: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
            ),
          ]),

          if (cert['certNumber']?.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Text('Cert #: ${cert['certNumber']}',
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ],

          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.calendar_today, size: 12, color: Colors.grey),
            const SizedBox(width: 4),
            Text('Issued: ${cert['issueDate']?.substring(0, 10) ?? 'N/A'}',
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            if (cert['expiryDate'] != null) ...[
              const SizedBox(width: 12),
              const Icon(Icons.event_busy, size: 12, color: Colors.grey),
              const SizedBox(width: 4),
              Text('Expires: ${cert['expiryDate']?.substring(0, 10) ?? 'N/A'}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ]),

          // AI assessment
          if (assessment.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.withOpacity(0.3)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.auto_awesome, color: Colors.amber, size: 14),
                  const SizedBox(width: 6),
                  const Text('AI Pre-Check', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
                  const Spacer(),
                  if (confidence.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _confidenceColor(confidence).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(confidence,
                          style: TextStyle(color: _confidenceColor(confidence), fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                ]),
                const SizedBox(height: 6),
                Text(assessment, style: const TextStyle(color: Colors.black87, fontSize: 12, height: 1.4)),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}
