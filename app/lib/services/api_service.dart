import 'package:dio/dio.dart';
import '../config/api_config.dart';
import '../models/journal.dart';
import '../models/paper.dart';
import '../models/vocab_entry.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  late final Dio _dio = Dio(BaseOptions(
    baseUrl: ApiConfig.baseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
  ));

  // ── Journals ─────────────────────────────────────────────

  Future<List<Journal>> getJournals() async {
    final resp = await _dio.get('/journals');
    return (resp.data as List).map((j) => Journal.fromJson(j)).toList();
  }

  Future<List<Paper>> getJournalPapers(String journalId,
      {int maxResults = 20}) async {
    final resp = await _dio.get(
      '/journals/$journalId/papers',
      queryParameters: {'max_results': maxResults},
    );
    return (resp.data as List).map((p) => Paper.fromJson(p)).toList();
  }

  // ── Papers ────────────────────────────────────────────────

  Future<List<Paper>> searchPapers(String query,
      {String source = 'arxiv', int page = 1}) async {
    final resp = await _dio.get(
      '/papers/search',
      queryParameters: {'q': query, 'source': source, 'page': page},
    );
    return (resp.data as List).map((p) => Paper.fromJson(p)).toList();
  }

  Future<Map<String, dynamic>> getBilingualPaper(String paperId) async {
    final resp = await _dio.get('/papers/$paperId/bilingual');
    return resp.data as Map<String, dynamic>;
  }

  // ── Vocab ─────────────────────────────────────────────────

  Future<List<VocabEntry>> getVocab(String deviceId) async {
    final resp = await _dio.get('/vocab', queryParameters: {'device_id': deviceId});
    return (resp.data as List).map((e) => VocabEntry.fromJson(e)).toList();
  }

  Future<Map<String, dynamic>> addVocab({
    required String deviceId,
    required String word,
    String? contextSentence,
    String? paperId,
    String? paperTitle,
  }) async {
    final resp = await _dio.post('/vocab', data: {
      'device_id': deviceId,
      'word': word,
      'context_sentence': contextSentence,
      'paper_id': paperId,
      'paper_title': paperTitle,
    });
    return resp.data as Map<String, dynamic>;
  }

  Future<void> deleteVocab(int entryId, String deviceId) async {
    await _dio.delete('/vocab/$entryId',
        queryParameters: {'device_id': deviceId});
  }

  Future<WordDefinition> lookupWord(String word) async {
    final resp = await _dio.get('/vocab/word/$word');
    return WordDefinition.fromJson(resp.data);
  }
}
