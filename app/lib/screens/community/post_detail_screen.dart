import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../services/auth_provider.dart';
import '../auth/login_screen.dart';

/// 帖子详情 + 嵌套评论
/// Post detail screen with nested (parent_id-based) replies.
class PostDetailScreen extends StatefulWidget {
  final int postId;
  final Map<String, dynamic>? preloadedPost;
  const PostDetailScreen({super.key, required this.postId, this.preloadedPost});

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));

  Map<String, dynamic>? _post;
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _togglingLike = false;

  // 回复状态 / reply state
  int? _replyingToId;
  String? _replyingToName;

  final _commentCtrl = TextEditingController();
  final _commentFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _post = widget.preloadedPost;
    _fetch();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    try {
      final resp = await _dio.get(
        '/community/posts/${widget.postId}',
        options: _auth.isLoggedIn
            ? Options(headers: {'Authorization': 'Bearer ${_auth.token}'})
            : null,
      );
      final data = Map<String, dynamic>.from(resp.data as Map);
      if (!mounted) return;
      setState(() {
        _post = data;
        _comments = List<Map<String, dynamic>>.from(data['comments'] as List? ?? []);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleLike() async {
    if (!_auth.isLoggedIn) { _showLogin(); return; }
    if (_togglingLike) return;
    setState(() => _togglingLike = true);
    try {
      final resp = await _dio.post(
        '/community/posts/${widget.postId}/like',
        options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
      );
      final data = Map<String, dynamic>.from(resp.data as Map);
      if (!mounted) return;
      setState(() {
        _post = {
          ...?_post,
          'is_liked': data['liked'] as bool? ?? false,
          'likes': data['likes'] as int? ?? 0,
        };
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _togglingLike = false);
    }
  }

  Future<void> _submitComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    if (!_auth.isLoggedIn) { _showLogin(); return; }
    try {
      await _dio.post(
        '/community/posts/${widget.postId}/comments',
        data: {
          'content': text,
          if (_replyingToId != null) 'parent_id': _replyingToId,
        },
        options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
      );
      _commentCtrl.clear();
      setState(() {
        _replyingToId = null;
        _replyingToName = null;
      });
      await _fetch();
    } catch (_) {}
  }

  void _startReply(Map<String, dynamic> comment) {
    if (!_auth.isLoggedIn) { _showLogin(); return; }
    final user = comment['user'] as Map<String, dynamic>?;
    setState(() {
      _replyingToId = comment['id'] as int;
      _replyingToName = user?['username'] as String? ?? '';
    });
    _commentFocus.requestFocus();
  }

  void _cancelReply() {
    setState(() {
      _replyingToId = null;
      _replyingToName = null;
    });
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
          _fetch();
        }),
      ),
    );
  }

  // 按 parent_id 组织 / organize flat comments into tree
  List<_CommentNode> _buildTree() {
    final topLevel = <Map<String, dynamic>>[];
    final replyMap = <int, List<Map<String, dynamic>>>{};
    for (final c in _comments) {
      final pid = c['parent_id'] as int?;
      if (pid == null) {
        topLevel.add(c);
      } else {
        (replyMap[pid] ??= []).add(c);
      }
    }
    return topLevel
        .map((c) => _CommentNode(comment: c, replies: replyMap[c['id']] ?? []))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('帖子详情')),
      body: _loading && post == null
          ? const Center(child: CircularProgressIndicator())
          : post == null
              ? const Center(child: Text('加载失败'))
              : Column(
                  children: [
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _fetch,
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            _PostHeader(
                              post: post,
                              onLike: _toggleLike,
                              toggling: _togglingLike,
                            ),
                            const Divider(height: 32),
                            Text(
                              '评论 · ${_comments.length}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: cs.onSurface,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (_comments.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 24),
                                child: Center(
                                  child: Text('暂无评论，来抢沙发',
                                      style: TextStyle(color: Colors.grey[500])),
                                ),
                              )
                            else
                              ..._buildTree().map((node) => _CommentThread(
                                    node: node,
                                    onReply: _startReply,
                                  )),
                            const SizedBox(height: 80),
                          ],
                        ),
                      ),
                    ),
                    _CommentComposer(
                      controller: _commentCtrl,
                      focusNode: _commentFocus,
                      replyingToName: _replyingToName,
                      onCancelReply: _cancelReply,
                      onSend: _submitComment,
                      loggedIn: _auth.isLoggedIn,
                      onLoginTap: _showLogin,
                    ),
                  ],
                ),
    );
  }
}


// ── 帖子头部 / Post header ────────────────────────────────────────────────────

class _PostHeader extends StatelessWidget {
  final Map<String, dynamic> post;
  final VoidCallback onLike;
  final bool toggling;
  const _PostHeader({required this.post, required this.onLike, required this.toggling});

  static const _typeLabels = {
    'question': '求助',
    'share': '分享',
    'collab': '寻找合作',
  };
  static const _typeColors = {
    'question': Colors.orange,
    'share': Colors.green,
    'collab': Colors.blue,
  };

  @override
  Widget build(BuildContext context) {
    final user = post['user'] as Map<String, dynamic>?;
    final tags = List<String>.from(post['tags'] as List? ?? []);
    final type = post['post_type'] as String? ?? 'question';
    final isLiked = post['is_liked'] as bool? ?? false;
    final likes = post['likes'] as int? ?? 0;
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: cs.primaryContainer,
              child: Text(
                ((user?['username'] as String?) ?? '?')[0].toUpperCase(),
                style: TextStyle(color: cs.primary),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(user?['username'] as String? ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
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
          ],
        ),
        const SizedBox(height: 12),
        Text(
          post['title'] as String? ?? '',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, height: 1.3),
        ),
        const SizedBox(height: 10),
        Text(post['content'] as String? ?? '', style: const TextStyle(fontSize: 15, height: 1.55)),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            children: tags.map((t) => Chip(
              label: Text(t, style: const TextStyle(fontSize: 11)),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            )).toList(),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            InkWell(
              onTap: toggling ? null : onLike,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      isLiked ? Icons.favorite : Icons.favorite_border,
                      size: 18,
                      color: isLiked ? Colors.redAccent : Colors.grey[600],
                    ),
                    const SizedBox(width: 4),
                    Text('$likes',
                        style: TextStyle(
                            fontSize: 13,
                            color: isLiked ? Colors.redAccent : Colors.grey[700])),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}


// ── 评论线程（顶层评论 + 回复） / Comment thread ───────────────────────────────

class _CommentNode {
  final Map<String, dynamic> comment;
  final List<Map<String, dynamic>> replies;
  _CommentNode({required this.comment, required this.replies});
}

class _CommentThread extends StatelessWidget {
  final _CommentNode node;
  final void Function(Map<String, dynamic>) onReply;
  const _CommentThread({required this.node, required this.onReply});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CommentTile(comment: node.comment, onReply: () => onReply(node.comment)),
          if (node.replies.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(left: 36, top: 4),
              padding: const EdgeInsets.only(left: 8),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: Colors.grey[300]!, width: 2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: node.replies
                    .map((r) => _CommentTile(
                          comment: r,
                          onReply: () => onReply(r),
                          small: true,
                        ))
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  final Map<String, dynamic> comment;
  final VoidCallback onReply;
  final bool small;
  const _CommentTile({required this.comment, required this.onReply, this.small = false});

  @override
  Widget build(BuildContext context) {
    final user = comment['user'] as Map<String, dynamic>?;
    final cs = Theme.of(context).colorScheme;
    final time = comment['created_at'] as String? ?? '';
    final timeLabel = time.length >= 16 ? time.substring(5, 16).replaceAll('T', ' ') : time;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: small ? 4 : 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: small ? 12 : 16,
            backgroundColor: cs.primaryContainer,
            child: Text(
              ((user?['username'] as String?) ?? '?')[0].toUpperCase(),
              style: TextStyle(fontSize: small ? 11 : 13, color: cs.primary),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(user?['username'] as String? ?? '',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: small ? 12 : 13,
                        )),
                    const SizedBox(width: 8),
                    Text(timeLabel,
                        style: TextStyle(color: Colors.grey[500], fontSize: 11)),
                  ],
                ),
                const SizedBox(height: 3),
                Text(comment['content'] as String? ?? '',
                    style: TextStyle(fontSize: small ? 13 : 14, height: 1.4)),
                const SizedBox(height: 2),
                InkWell(
                  onTap: onReply,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('回复',
                        style: TextStyle(
                          color: cs.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        )),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


// ── 底部输入框 / Comment composer ──────────────────────────────────────────────

class _CommentComposer extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String? replyingToName;
  final VoidCallback onCancelReply;
  final VoidCallback onSend;
  final bool loggedIn;
  final VoidCallback onLoginTap;
  const _CommentComposer({
    required this.controller,
    required this.focusNode,
    required this.replyingToName,
    required this.onCancelReply,
    required this.onSend,
    required this.loggedIn,
    required this.onLoginTap,
  });

  @override
  Widget build(BuildContext context) {
    if (!loggedIn) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: onLoginTap,
            child: const Text('登录后发表评论'),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Colors.grey[300]!)),
        ),
        padding: EdgeInsets.only(
          left: 12, right: 12, top: 8,
          bottom: MediaQuery.of(context).viewInsets.bottom + 8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyingToName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(Icons.reply, size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text('回复 @$replyingToName',
                          style: TextStyle(fontSize: 12, color: Colors.grey[700])),
                    ),
                    InkWell(
                      onTap: onCancelReply,
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.close, size: 16),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    decoration: InputDecoration(
                      hintText: replyingToName != null
                          ? '回复 @$replyingToName...'
                          : '写评论...',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                    minLines: 1,
                    maxLines: 4,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  icon: const Icon(Icons.send),
                  onPressed: onSend,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
