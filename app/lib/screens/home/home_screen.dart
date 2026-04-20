import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../models/journal.dart';
import '../../models/paper.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../reader/reader_screen.dart';
import '../notifications/notifications_screen.dart';
import '../../widgets/paper_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _api = ApiService();

  List<Journal> _journals = [];
  List<Paper> _papers = [];
  Journal? _selectedJournal;

  bool _loadingJournals = true;
  bool _loadingPapers = false;
  String? _error;

  final _searchController = TextEditingController();
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _loadJournals();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadJournals() async {
    try {
      final journals = await _api.getJournals();
      setState(() {
        _journals = journals;
        _loadingJournals = false;
      });
      if (journals.isNotEmpty) {
        _selectJournal(journals.first);
      }
    } catch (e) {
      setState(() {
        _error = '加载期刊列表失败: $e';
        _loadingJournals = false;
      });
    }
  }

  Future<void> _selectJournal(Journal journal) async {
    setState(() {
      _selectedJournal = journal;
      _loadingPapers = true;
      _papers = [];
      _isSearching = false;
    });
    try {
      final papers = await _api.getJournalPapers(journal.id);
      setState(() {
        _papers = papers;
        _loadingPapers = false;
      });
    } catch (e) {
      setState(() {
        _loadingPapers = false;
        _error = '加载论文失败: $e';
      });
    }
  }

  Future<void> _search(String query) async {
    if (query.isEmpty) return;
    setState(() {
      _loadingPapers = true;
      _papers = [];
      _isSearching = true;
      _selectedJournal = null;
    });
    try {
      final papers = await _api.searchPapers(query, source: 'arxiv');
      setState(() {
        _papers = papers;
        _loadingPapers = false;
      });
    } catch (e) {
      setState(() {
        _loadingPapers = false;
        _error = '搜索失败: $e';
      });
    }
  }

  void _openPaper(Paper paper) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReaderScreen(paper: paper),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('我爱科研', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => _showSearchBar(),
          ),
          const _NotificationBell(),
        ],
      ),
      body: Column(
        children: [
          // 搜索栏
          if (_isSearching)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: '搜索论文关键词...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _isSearching = false);
                      if (_journals.isNotEmpty) _selectJournal(_journals.first);
                    },
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onSubmitted: _search,
              ),
            ),

          // 期刊横向选择栏
          if (!_isSearching)
            SizedBox(
              height: 100,
              child: _loadingJournals
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: _journals.length,
                      itemBuilder: (_, i) =>
                          _JournalChip(
                            journal: _journals[i],
                            selected: _selectedJournal?.id == _journals[i].id,
                            onTap: () => _selectJournal(_journals[i]),
                          ),
                    ),
            ),

          const Divider(height: 1),

          // 当前期刊标题
          if (_selectedJournal != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 18,
                    decoration: BoxDecoration(
                      color: _selectedJournal!.colorValue,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_selectedJournal!.nameZh}  ·  IF ${_selectedJournal!.impactFactor}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    '最新文章',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),

          // 论文列表
          Expanded(
            child: _loadingPapers
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _loadJournals,
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      )
                    : _papers.isEmpty
                        ? const Center(child: Text('暂无论文'))
                        : RefreshIndicator(
                            onRefresh: () async {
                              if (_selectedJournal != null) {
                                await _selectJournal(_selectedJournal!);
                              }
                            },
                            child: ListView.builder(
                              padding: const EdgeInsets.all(12),
                              itemCount: _papers.length,
                              itemBuilder: (_, i) => PaperCard(
                                paper: _papers[i],
                                onTap: () => _openPaper(_papers[i]),
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  void _showSearchBar() {
    setState(() {
      _isSearching = true;
      _selectedJournal = null;
      _papers = [];
    });
  }
}

/// 通知铃铛 + 未读徽章 / Bell icon with unread badge.
///
/// 登录时每 60s 轮询一次未读数；回到页面时也刷新。
class _NotificationBell extends StatefulWidget {
  const _NotificationBell();

  @override
  State<_NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<_NotificationBell>
    with WidgetsBindingObserver {
  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _auth.addListener(_onAuthChanged);
    _fetchUnread();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _fetchUnread();
  }

  void _onAuthChanged() => _fetchUnread();

  Future<void> _fetchUnread() async {
    if (!_auth.isLoggedIn) {
      if (mounted) setState(() => _unread = 0);
      return;
    }
    try {
      final resp = await _dio.get(
        '/notifications/unread_count',
        options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
      );
      if (!mounted) return;
      setState(() => _unread = (resp.data as Map)['unread'] as int? ?? 0);
    } catch (_) {}
  }

  Future<void> _open() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => const NotificationsScreen()));
    _fetchUnread();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        IconButton(
          icon: const Icon(Icons.notifications_outlined),
          onPressed: _open,
          tooltip: '通知',
        ),
        if (_unread > 0)
          Positioned(
            right: 6, top: 6,
            child: Container(
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: Theme.of(context).appBarTheme.backgroundColor ??
                        Theme.of(context).colorScheme.surface,
                    width: 1),
              ),
              child: Text(
                _unread > 99 ? '99+' : '$_unread',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ),
      ],
    );
  }
}


class _JournalChip extends StatelessWidget {
  final Journal journal;
  final bool selected;
  final VoidCallback onTap;

  const _JournalChip({
    required this.journal,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 76,
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? journal.colorValue
              : journal.colorValue.withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: journal.colorValue,
            width: selected ? 0 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              journal.nameZh.length > 4
                  ? '${journal.nameZh.substring(0, 4)}…'
                  : journal.nameZh,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: selected ? Colors.white : journal.colorValue,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'IF ${journal.impactFactor.toStringAsFixed(1)}',
              style: TextStyle(
                fontSize: 10,
                color: selected
                    ? Colors.white70
                    : journal.colorValue.withOpacity(0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
