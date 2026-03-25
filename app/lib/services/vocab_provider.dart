import 'package:flutter/foundation.dart';
import '../models/vocab_entry.dart';
import 'api_service.dart';
import 'device_service.dart';

class VocabProvider extends ChangeNotifier {
  final ApiService _api = ApiService();
  List<VocabEntry> _entries = [];
  bool _loading = false;
  String? _deviceId;

  List<VocabEntry> get entries => _entries;
  bool get loading => _loading;
  int get count => _entries.length;

  bool contains(String word) =>
      _entries.any((e) => e.word == word.toLowerCase());

  Future<void> init() async {
    _deviceId = await DeviceService.getDeviceId();
    await loadVocab();
  }

  Future<void> loadVocab() async {
    if (_deviceId == null) return;
    _loading = true;
    notifyListeners();
    try {
      _entries = await _api.getVocab(_deviceId!);
    } catch (e) {
      debugPrint('Load vocab error: $e');
    }
    _loading = false;
    notifyListeners();
  }

  Future<bool> addWord({
    required String word,
    String? contextSentence,
    String? paperId,
    String? paperTitle,
  }) async {
    if (_deviceId == null) await init();
    try {
      final result = await _api.addVocab(
        deviceId: _deviceId!,
        word: word,
        contextSentence: contextSentence,
        paperId: paperId,
        paperTitle: paperTitle,
      );
      if (result['message'] == 'added' && result['entry'] != null) {
        _entries.insert(0, VocabEntry.fromJson(result['entry']));
        notifyListeners();
        return true;
      }
    } catch (e) {
      debugPrint('Add vocab error: $e');
    }
    return false;
  }

  Future<void> removeWord(int entryId) async {
    if (_deviceId == null) return;
    try {
      await _api.deleteVocab(entryId, _deviceId!);
      _entries.removeWhere((e) => e.id == entryId);
      notifyListeners();
    } catch (e) {
      debugPrint('Delete vocab error: $e');
    }
  }
}
