import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class DatabaseService {
  static const _projectId = 'skill-swap-26bd8';
  static final _db = FirebaseFirestore.instance;

  // Get fresh auth token for REST API calls
  static Future<String?> _getToken() async {
    return await FirebaseAuth.instance.currentUser?.getIdToken(true);
  }

  // Update credits via REST API (bypasses Flutter Web SDK cache)
  static Future<void> _updateCreditsRest(String uid, int newValue) async {
    final token = await _getToken();
    if (token == null) throw Exception('Not authenticated');

    final url = Uri.parse(
      'https://firestore.googleapis.com/v1/projects/$_projectId/databases/(default)/documents/users/$uid?updateMask.fieldPaths=credits',
    );

    final response = await http.patch(
      url,
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'fields': {
          'credits': {'integerValue': newValue.toString()},
        },
      }),
    );

    debugPrint('[REST] updateCredits uid=$uid newValue=$newValue status=${response.statusCode}');
    if (response.statusCode != 200) {
      debugPrint('[REST] error body: ${response.body}');
      throw Exception('Failed to update credits: ${response.statusCode} ${response.body}');
    }
  }

  // Read credits via REST API
  static Future<int> _getCreditsRest(String uid) async {
    final token = await _getToken();
    if (token == null) throw Exception('Not authenticated');

    final url = Uri.parse(
      'https://firestore.googleapis.com/v1/projects/$_projectId/databases/(default)/documents/users/$uid',
    );

    final response = await http.get(
      url,
      headers: {'Authorization': 'Bearer $token'},
    );

    if (response.statusCode != 200) throw Exception('Failed to read user: ${response.statusCode}');

    final data = jsonDecode(response.body);
    final creditsField = data['fields']?['credits'];
    if (creditsField == null) return 0;
    return int.tryParse(creditsField['integerValue']?.toString() ?? creditsField['doubleValue']?.toString() ?? '0') ?? 0;
  }

  static Future<void> deductCredits(String uid, int amount) async {
    final current = await _getCreditsRest(uid);
    debugPrint('[DB] deductCredits uid=$uid current=$current amount=$amount');
    if (current < amount) throw Exception('Not enough credits. You have $current but need $amount.');
    await _updateCreditsRest(uid, current - amount);
    debugPrint('[DB] deductCredits done, new=${current - amount}');
  }

  static Future<void> addCredits(String uid, int amount) async {
    final current = await _getCreditsRest(uid);
    debugPrint('[DB] addCredits uid=$uid current=$current amount=$amount');
    await _updateCreditsRest(uid, current + amount);
    debugPrint('[DB] addCredits done, new=${current + amount}');
  }

  static Future<int> getCredits(String uid) => _getCreditsRest(uid);

  static Future<void> saveTransaction(
    String uid,
    String type,
    int amount,
    String skillName,
    String otherUser,
  ) async {
    await _db.collection('transactions').add({
      'userId': uid,
      'type': type,
      'credits': amount,
      'title': type == 'earned' ? 'Taught $skillName' : skillName,
      'person': otherUser,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static int toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }
}
