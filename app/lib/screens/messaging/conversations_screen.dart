import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../services/auth_provider.dart';
import 'chat_screen.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));
  List<Map<String, dynamic>> _conversations = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (_auth.isLoggedIn) _fetch();
  }

  Future<void> _fetch() async {
    try {
      final resp = await _dio.get('/messages/conversations',
          options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}));
      setState(() {
        _conversations = List<Map<String, dynamic>>.from(resp.data as List);
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_auth.isLoggedIn) {
      return const Center(child: Text('请先登录'));
    }

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_conversations.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.chat_outlined, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 8),
            Text('还没有私信', style: TextStyle(color: Colors.grey[500])),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetch,
      child: ListView.builder(
        itemCount: _conversations.length,
        itemBuilder: (_, i) {
          final conv = _conversations[i];
          final user = conv['user'] as Map<String, dynamic>;
          final unread = conv['unread'] as int? ?? 0;

          return ListTile(
            leading: CircleAvatar(
              child: Text((user['username'] as String? ?? '?')[0].toUpperCase()),
            ),
            title: Text(user['username'] as String? ?? ''),
            subtitle: Text(
              conv['last_message'] as String? ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: unread > 0
                ? Badge(label: Text('$unread'), child: const Icon(Icons.chat_bubble_outline))
                : null,
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(
                builder: (_) => PrivateChatScreen(
                  userId: user['id'] as int,
                  username: user['username'] as String? ?? '',
                ),
              ));
              _fetch(); // 刷新未读状态
            },
          );
        },
      ),
    );
  }
}
