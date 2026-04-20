import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../services/auth_provider.dart';
import '../community/post_detail_screen.dart';

/// 通知中心 / Notifications hub
///
/// 展示 like / comment / reply / follow / message 五类站内消息。
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));

  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    if (!_auth.isLoggedIn) { setState(() => _loading = false); return; }
    try {
      final resp = await _dio.get(
        '/notifications',
        options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
      );
      if (!mounted) return;
      setState(() {
        _items = List<Map<String, dynamic>>.from(resp.data as List);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    if (!_auth.isLoggedIn) return;
    try {
      await _dio.post(
        '/notifications/read_all',
        options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
      );
      await _fetch();
    } catch (_) {}
  }

  Future<void> _onItemTap(Map<String, dynamic> item) async {
    // 标记已读 / mark as read
    final id = item['id'] as int?;
    if (id != null && !(item['is_read'] as bool? ?? false)) {
      try {
        await _dio.post(
          '/notifications/$id/read',
          options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
        );
      } catch (_) {}
    }

    if (!mounted) return;
    final postId = item['post_id'] as int?;
    if (postId != null) {
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => PostDetailScreen(postId: postId),
      ));
      _fetch();
    } else {
      _fetch();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('通知'),
        actions: [
          TextButton(onPressed: _markAllRead, child: const Text('全部已读')),
        ],
      ),
      body: !_auth.isLoggedIn
          ? const Center(child: Text('登录后查看通知'))
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.notifications_none,
                              size: 64, color: Colors.grey[400]),
                          const SizedBox(height: 12),
                          Text('暂无通知',
                              style: TextStyle(color: Colors.grey[500])),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _fetch,
                      child: ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) => _NotificationTile(
                          item: _items[i],
                          onTap: () => _onItemTap(_items[i]),
                        ),
                      ),
                    ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  const _NotificationTile({required this.item, required this.onTap});

  static const _typeLabels = {
    'like': '赞了你的帖子',
    'comment': '评论了你的帖子',
    'reply': '回复了你的评论',
    'follow': '关注了你',
    'message': '给你发了私信',
  };
  static const _typeIcons = {
    'like': Icons.favorite,
    'comment': Icons.chat_bubble_outline,
    'reply': Icons.reply,
    'follow': Icons.person_add_alt_1,
    'message': Icons.mail_outline,
  };
  static const _typeColors = {
    'like': Colors.redAccent,
    'comment': Colors.blue,
    'reply': Colors.teal,
    'follow': Colors.green,
    'message': Colors.purple,
  };

  @override
  Widget build(BuildContext context) {
    final actor = item['actor'] as Map<String, dynamic>?;
    final type = item['type'] as String? ?? '';
    final isRead = item['is_read'] as bool? ?? false;
    final preview = item['preview'] as String?;
    final postTitle = item['post_title'] as String?;
    final time = item['created_at'] as String? ?? '';
    final timeLabel = time.length >= 16 ? time.substring(5, 16).replaceAll('T', ' ') : time;

    final icon = _typeIcons[type] ?? Icons.notifications;
    final color = _typeColors[type] ?? Colors.grey;
    final label = _typeLabels[type] ?? '新通知';
    final cs = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Container(
        color: isRead ? null : cs.primaryContainer.withOpacity(0.15),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: cs.primaryContainer,
                  child: Text(
                    ((actor?['username'] as String?) ?? '?')[0].toUpperCase(),
                    style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600),
                  ),
                ),
                Positioned(
                  right: 0, bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          width: 1.5),
                    ),
                    child: Icon(icon, size: 10, color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: TextSpan(
                      style: DefaultTextStyle.of(context).style.copyWith(fontSize: 14),
                      children: [
                        TextSpan(
                          text: actor?['username'] as String? ?? '某用户',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: ' $label'),
                      ],
                    ),
                  ),
                  if (postTitle != null) ...[
                    const SizedBox(height: 4),
                    Text('《$postTitle》',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.grey[700], fontSize: 13)),
                  ],
                  if (preview != null && preview.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                  ],
                  const SizedBox(height: 4),
                  Text(timeLabel,
                      style: TextStyle(color: Colors.grey[500], fontSize: 11)),
                ],
              ),
            ),
            if (!isRead)
              Container(
                margin: const EdgeInsets.only(left: 8, top: 6),
                width: 8, height: 8,
                decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }
}
