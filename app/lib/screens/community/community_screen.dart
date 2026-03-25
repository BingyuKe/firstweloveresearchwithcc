import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../services/auth_provider.dart';
import '../auth/login_screen.dart';

/// Embeddable community tab (no Scaffold/AppBar)
class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});
  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));
  List<Map<String, dynamic>> _posts = [];
  bool _loading = false;
  String? _selectedTag;
  String? _selectedType;

  static const _typeLabels = {'question': '求助', 'share': '分享', 'collab': '寻找合作'};

  @override
  void initState() {
    super.initState();
    _fetchPosts();
  }

  Future<void> _fetchPosts() async {
    setState(() => _loading = true);
    try {
      final resp = await _dio.get('/community/posts', queryParameters: {
        if (_selectedType != null) 'post_type': _selectedType,
        if (_selectedTag != null) 'tag': _selectedTag,
      });
      setState(() => _posts = List<Map<String, dynamic>>.from(resp.data as List));
    } catch (_) {
      setState(() => _posts = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showLogin() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.9,
        child: LoginScreen(onSuccess: () {
          Navigator.pop(context);
          setState(() {});
        }),
      ),
    );
  }

  void _showNewPost() {
    if (!_auth.isLoggedIn) { _showLogin(); return; }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NewPostSheet(dio: _dio, auth: _auth, onPosted: _fetchPosts),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Stack(
      children: [
        Column(
          children: [
            // 类型 + 标签筛选
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: const Text('全部'),
                      selected: _selectedType == null,
                      onSelected: (_) => setState(() { _selectedType = null; _fetchPosts(); }),
                    ),
                  ),
                  ..._typeLabels.entries.map((e) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(e.value),
                      selected: _selectedType == e.key,
                      onSelected: (_) => setState(() {
                        _selectedType = _selectedType == e.key ? null : e.key;
                        _fetchPosts();
                      }),
                    ),
                  )),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _posts.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.forum_outlined, size: 64, color: Colors.grey[400]),
                              const SizedBox(height: 16),
                              Text('还没有帖子，来发第一帖吧', style: TextStyle(color: Colors.grey[500])),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchPosts,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: _posts.length,
                            itemBuilder: (_, i) => _PostCard(
                              post: _posts[i],
                              onTap: () => _openPost(_posts[i]),
                            ),
                          ),
                        ),
            ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'community_fab',
            onPressed: _showNewPost,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('发帖'),
          ),
        ),
      ],
    );
  }

  void _openPost(Map<String, dynamic> post) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => _PostDetailScreen(post: post, dio: _dio, auth: _auth),
    ));
  }
}


class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen>
    with SingleTickerProviderStateMixin {
  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));
  late final TabController _tabs = TabController(length: 4, vsync: this);

  List<Map<String, dynamic>> _posts = [];
  bool _loading = false;
  String? _selectedTag;

  static const _typeLabels = {
    null: '全部',
    'question': '求助',
    'share': '分享',
    'collab': '寻找合作',
  };

  final _typeKeys = [null, 'question', 'share', 'collab'];

  @override
  void initState() {
    super.initState();
    _fetchPosts();
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) _fetchPosts();
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _fetchPosts() async {
    setState(() => _loading = true);
    try {
      final postType = _typeKeys[_tabs.index];
      final resp = await _dio.get('/community/posts', queryParameters: {
        if (postType != null) 'post_type': postType,
        if (_selectedTag != null) 'tag': _selectedTag,
      });
      setState(() => _posts = List<Map<String, dynamic>>.from(resp.data as List));
    } catch (_) {
      setState(() => _posts = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showLogin() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.9,
        child: LoginScreen(onSuccess: () {
          Navigator.pop(context);
          setState(() {});
        }),
      ),
    );
  }

  void _showNewPost() {
    if (!_auth.isLoggedIn) { _showLogin(); return; }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NewPostSheet(
        dio: _dio,
        auth: _auth,
        onPosted: _fetchPosts,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('学术社区'),
        bottom: TabBar(
          controller: _tabs,
          tabs: _typeLabels.values.map((l) => Tab(text: l)).toList(),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _fetchPosts),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showNewPost,
        icon: const Icon(Icons.edit_outlined),
        label: const Text('发帖'),
      ),
      body: Column(
        children: [
          // 标签筛选栏
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: const Text('全部'),
                    selected: _selectedTag == null,
                    onSelected: (_) => setState(() { _selectedTag = null; _fetchPosts(); }),
                  ),
                ),
                ...['医学','生物','统计','编程','机器学习','神经科学','化学','物理'].map((tag) =>
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(tag),
                      selected: _selectedTag == tag,
                      onSelected: (_) => setState(() {
                        _selectedTag = _selectedTag == tag ? null : tag;
                        _fetchPosts();
                      }),
                    ),
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _posts.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.forum_outlined, size: 64, color: Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text('还没有帖子，来发第一帖吧', style: TextStyle(color: Colors.grey[500])),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchPosts,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _posts.length,
                          itemBuilder: (_, i) => _PostCard(
                            post: _posts[i],
                            onTap: () => _openPost(_posts[i]),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  void _openPost(Map<String, dynamic> post) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => _PostDetailScreen(post: post, dio: _dio, auth: _auth),
    ));
  }
}

// ── 帖子卡片 ──────────────────────────────────────────────────────────────────

class _PostCard extends StatelessWidget {
  final Map<String, dynamic> post;
  final VoidCallback onTap;
  const _PostCard({required this.post, required this.onTap});

  static const _typeColors = {
    'question': Colors.orange,
    'share': Colors.green,
    'collab': Colors.blue,
  };
  static const _typeLabels = {
    'question': '求助',
    'share': '分享',
    'collab': '寻找合作',
  };

  @override
  Widget build(BuildContext context) {
    final user = post['user'] as Map<String, dynamic>?;
    final tags = List<String>.from(post['tags'] as List? ?? []);
    final type = post['post_type'] as String? ?? 'question';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: (_typeColors[type] ?? Colors.grey).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      _typeLabels[type] ?? type,
                      style: TextStyle(
                        fontSize: 11,
                        color: _typeColors[type] ?? Colors.grey,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    user?['username'] as String? ?? '',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                post['title'] as String? ?? '',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                post['content'] as String? ?? '',
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  children: tags.map((t) => Chip(
                    label: Text(t, style: const TextStyle(fontSize: 11)),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  )).toList(),
                ),
              ],
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.favorite_border, size: 14, color: Colors.grey[500]),
                  const SizedBox(width: 4),
                  Text('${post['likes'] ?? 0}',
                      style: TextStyle(fontSize: 12, color: Colors.grey[500])),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── 发帖 Sheet ─────────────────────────────────────────────────────────────────

class _NewPostSheet extends StatefulWidget {
  final Dio dio;
  final AuthProvider auth;
  final VoidCallback onPosted;
  const _NewPostSheet({required this.dio, required this.auth, required this.onPosted});

  @override
  State<_NewPostSheet> createState() => _NewPostSheetState();
}

class _NewPostSheetState extends State<_NewPostSheet> {
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  String _postType = 'question';
  final List<String> _tags = [];
  bool _posting = false;

  static const _allTags = ['医学','生物','化学','物理','统计','编程','机器学习','神经科学'];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_titleCtrl.text.trim().isEmpty || _contentCtrl.text.trim().isEmpty) return;
    setState(() => _posting = true);
    try {
      await widget.dio.post(
        '/community/posts',
        data: {
          'title': _titleCtrl.text.trim(),
          'content': _contentCtrl.text.trim(),
          'post_type': _postType,
          'tags': _tags,
        },
        options: Options(headers: {'Authorization': 'Bearer ${widget.auth.token}'}),
      );
      widget.onPosted();
      if (mounted) Navigator.pop(context);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16, right: 16, top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('发帖', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Spacer(),
              FilledButton(onPressed: _posting ? null : _submit, child: const Text('发布')),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'question', label: Text('求助')),
              ButtonSegment(value: 'share', label: Text('分享')),
              ButtonSegment(value: 'collab', label: Text('寻找合作')),
            ],
            selected: {_postType},
            onSelectionChanged: (s) => setState(() => _postType = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: '标题', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _contentCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: '内容', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          const Text('标签', style: TextStyle(fontWeight: FontWeight.w500)),
          Wrap(
            spacing: 6,
            children: _allTags.map((t) => FilterChip(
              label: Text(t),
              selected: _tags.contains(t),
              onSelected: (v) => setState(() => v ? _tags.add(t) : _tags.remove(t)),
            )).toList(),
          ),
        ],
      ),
    );
  }
}

// ── 帖子详情 ──────────────────────────────────────────────────────────────────

class _PostDetailScreen extends StatefulWidget {
  final Map<String, dynamic> post;
  final Dio dio;
  final AuthProvider auth;
  const _PostDetailScreen({required this.post, required this.dio, required this.auth});

  @override
  State<_PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<_PostDetailScreen> {
  List<Map<String, dynamic>> _comments = [];
  final _commentCtrl = TextEditingController();
  bool _loadingComments = true;

  @override
  void initState() {
    super.initState();
    _fetchComments();
  }

  Future<void> _fetchComments() async {
    try {
      final resp = await widget.dio.get('/community/posts/${widget.post['id']}');
      final data = resp.data as Map<String, dynamic>;
      setState(() {
        _comments = List<Map<String, dynamic>>.from(data['comments'] as List? ?? []);
        _loadingComments = false;
      });
    } catch (_) {
      setState(() => _loadingComments = false);
    }
  }

  Future<void> _addComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty || !widget.auth.isLoggedIn) return;
    try {
      await widget.dio.post(
        '/community/posts/${widget.post['id']}/comments',
        data: {'content': text},
        options: Options(headers: {'Authorization': 'Bearer ${widget.auth.token}'}),
      );
      _commentCtrl.clear();
      _fetchComments();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('帖子详情')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(widget.post['title'] as String? ?? '',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(widget.post['content'] as String? ?? ''),
                const Divider(height: 32),
                const Text('评论', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                if (_loadingComments)
                  const Center(child: CircularProgressIndicator())
                else
                  ..._comments.map((c) => ListTile(
                    leading: CircleAvatar(
                      child: Text((c['user']?['username'] as String? ?? '?')[0].toUpperCase()),
                    ),
                    title: Text(c['content'] as String? ?? ''),
                    subtitle: Text(c['user']?['username'] as String? ?? ''),
                  )),
              ],
            ),
          ),
          if (widget.auth.isLoggedIn)
            Padding(
              padding: EdgeInsets.only(
                left: 12, right: 12, bottom: MediaQuery.of(context).viewInsets.bottom + 12, top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentCtrl,
                      decoration: const InputDecoration(
                        hintText: '写评论...', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    icon: const Icon(Icons.send),
                    onPressed: _addComment,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
