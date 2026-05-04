import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const String SERVER_URL = 'http://127.0.0.1:5000';

class Api {
  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token');
  }
  static Future<void> setToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token);
  }
  static Future<void> setUsername(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('username', username);
  }
  static Future<String?> getUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('username');
  }
  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('username');
  }
  static Future<Map<String, String>> _authHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Future<Map<String, dynamic>> register(String username, String email, String password) async {
    final res = await http.post(Uri.parse('$SERVER_URL/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'email': email, 'password': password}));
    return {'status': res.statusCode, 'body': jsonDecode(res.body)};
  }

  static Future<Map<String, dynamic>> login(String username, String password) async {
    final res = await http.post(Uri.parse('$SERVER_URL/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'password': password}));
    return {'status': res.statusCode, 'body': jsonDecode(res.body)};
  }

  static Future<void> logout() async {
    final headers = await _authHeaders();
    await http.post(Uri.parse('$SERVER_URL/logout'), headers: headers);
    await clearSession();
  }

  static Future<List<dynamic>> getHistory() async {
    final headers = await _authHeaders();
    final res = await http.get(Uri.parse('$SERVER_URL/history'), headers: headers);
    if (res.statusCode == 200) return jsonDecode(res.body);
    return [];
  }

  static Future<void> deleteHistory(int id) async {
    final headers = await _authHeaders();
    await http.delete(Uri.parse('$SERVER_URL/history/$id'), headers: headers);
  }

  static Future<Map<String, dynamic>> encode(String img64, String text, {String filename = 'image.png'}) async {
    final headers = await _authHeaders();
    final res = await http.post(Uri.parse('$SERVER_URL/encode'),
        headers: headers,
        body: jsonEncode({'img': img64, 'text': text, 'filename': filename}));
    if (res.statusCode == 200) {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return {'status': 200, 'image': body['image'] as String, 'analysis': body['analysis'] as Map<String, dynamic>};
    }
    return {'status': res.statusCode, 'error': res.body};
  }

  static Future<Map<String, dynamic>> decode(String img64, {String filename = 'image.png'}) async {
    final headers = await _authHeaders();
    final res = await http.post(Uri.parse('$SERVER_URL/decode'),
        headers: headers,
        body: jsonEncode({'img': img64, 'filename': filename}));
    if (res.statusCode == 200) {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return {'status': 200, 'image': body['image'] as String, 'analysis': body['analysis'] as Map<String, dynamic>};
    }
    return {'status': res.statusCode, 'error': res.body};
  }

  static Future<Map<String, dynamic>> analyze(String img64, {String filename = 'image.png'}) async {
    final headers = await _authHeaders();
    final res = await http.post(Uri.parse('$SERVER_URL/analyze'),
        headers: headers,
        body: jsonEncode({'img': img64, 'filename': filename}));
    if (res.statusCode == 200) return jsonDecode(res.body);
    return {'error': res.body};
  }

  /// APK Scan — send base64 APK bytes, get full threat analysis
  static Future<Map<String, dynamic>> scanApk(String apk64, {String filename = 'app.apk'}) async {
    final headers = await _authHeaders();
    final res = await http.post(
      Uri.parse('$SERVER_URL/scan_apk'),
      headers: headers,
      body: jsonEncode({'apk': apk64, 'filename': filename}),
    );
    if (res.statusCode == 200) return jsonDecode(res.body) as Map<String, dynamic>;
    return {'error': jsonDecode(res.body)['error'] ?? 'Server error ${res.statusCode}'};
  }
}
