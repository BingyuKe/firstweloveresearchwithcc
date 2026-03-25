import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';

class AuthProvider extends ChangeNotifier {
  static final AuthProvider _instance = AuthProvider._internal();
  factory AuthProvider() => _instance;
  AuthProvider._internal();

  String? _token;
  Map<String, dynamic>? _user;
  bool _initialized = false;

  String? get token => _token;
  Map<String, dynamic>? get user => _user;
  bool get isLoggedIn => _token != null && _user != null;
  bool get initialized => _initialized;

  late final Dio _dio = Dio(BaseOptions(
    baseUrl: ApiConfig.baseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
  ));

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('auth_token');
    final userJson = prefs.getString('auth_user');
    if (_token != null && userJson != null) {
      try {
        _user = Map<String, dynamic>.from(
            Uri.splitQueryString(userJson).map((k, v) => MapEntry(k, v)));
      } catch (_) {}
      // 验证 token 是否有效
      await _refreshMe();
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> _refreshMe() async {
    try {
      final resp = await _dio.get(
        '/auth/me',
        options: Options(headers: {'Authorization': 'Bearer $_token'}),
      );
      _user = Map<String, dynamic>.from(resp.data as Map);
      notifyListeners();
    } catch (_) {
      await logout();
    }
  }

  Future<void> register({
    required String email,
    required String username,
    required String password,
    List<String> researchFields = const [],
    String institution = '',
  }) async {
    final resp = await _dio.post('/auth/register', data: {
      'email': email,
      'username': username,
      'password': password,
      'research_fields': researchFields,
      'institution': institution,
    });
    await _saveSession(resp.data);
  }

  Future<void> login({
    required String usernameOrEmail,
    required String password,
  }) async {
    final resp = await _dio.post(
      '/auth/login',
      data: 'username=$usernameOrEmail&password=$password',
      options: Options(contentType: 'application/x-www-form-urlencoded'),
    );
    await _saveSession(resp.data);
  }

  Future<void> _saveSession(Map<String, dynamic> data) async {
    _token = data['access_token'] as String;
    _user = Map<String, dynamic>.from(data['user'] as Map);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', _token!);
    notifyListeners();
  }

  Future<void> logout() async {
    _token = null;
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('auth_user');
    notifyListeners();
  }

  Options get authOptions =>
      Options(headers: {'Authorization': 'Bearer $_token'});

  Dio get dio => _dio;
}
