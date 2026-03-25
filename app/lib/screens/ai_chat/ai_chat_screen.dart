import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../services/auth_provider.dart';
import '../../config/api_config.dart';
import '../auth/login_screen.dart';

class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _auth = AuthProvider();
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<Map<String, dynamic>> _messages = [];
  bool _streaming = false;
  String _currentModel = 'deepseek-chat';
  int? _sessionId;
  String _streamingText = '';
  String _reasoningText = '';

  static const _models = [
    {'id': 'deepseek-chat', 'name': 'DeepSeek 聊天版'},
    {'id': 'deepseek-reasoner', 'name': 'DeepSeek 思考版'},
    {'id': 'qwen-plus', 'name': '通义千问'},
    {'id': 'qwen-long', 'name': '千问 Long'},
    {'id': 'moonshot-v1-8k', 'name': 'Kimi'},
    {'id': 'MiniMax-Text-01', 'name': 'MiniMax'},
  ];

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _streaming) return;
    if (!_auth.isLoggedIn) {
      _showLogin();
      return;
    }

    _msgCtrl.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _streaming = true;
      _streamingText = '';
      _reasoningText = '';
    });
    _scrollToBottom();

    try {
      final dio = Dio(BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        headers: {'Authorization': 'Bearer ${_auth.token}'},
        responseType: ResponseType.stream,
      ));

      final resp = await dio.post('/ai/chat/stream', data: {
        'message': text,
        'model': _currentModel,
        if (_sessionId != null) 'session_id': _sessionId,
      });

      final stream = resp.data.stream as Stream<List<int>>;
      String buffer = '';

      await for (final chunk in stream) {
        buffer += utf8.decode(chunk, allowMalformed: true);
        final lines = buffer.split('\n');
        buffer = lines.removeLast();

        for (final line in lines) {
          if (line.startsWith('data: ')) {
            final json = line.substring(6).trim();
            if (json.isEmpty) continue;
            try {
              final data = _parseJson(json);
              if (data['type'] == 'start' && data['session_id'] != null) {
                _sessionId = data['session_id'] as int;
              } else if (data['type'] == 'reasoning') {
                setState(() => _reasoningText += data['content'] as String? ?? '');
                _scrollToBottom();
              } else if (data['type'] == 'delta') {
                setState(() => _streamingText += data['content'] as String? ?? '');
                _scrollToBottom();
              } else if (data['type'] == 'done') {
                setState(() {
                  _messages.add({
                    'role': 'assistant',
                    'content': _streamingText,
                    if (_reasoningText.isNotEmpty) 'reasoning': _reasoningText,
                  });
                  _streamingText = '';
                  _reasoningText = '';
                  _streaming = false;
                });
              } else if (data['type'] == 'error') {
                setState(() {
                  _messages.add({'role': 'error', 'content': '模型调用失败：请在后端 .env 中配置 API Key'});
                  _streaming = false;
                  _streamingText = '';
                });
              }
            } catch (_) {}
          }
        }
      }
    } catch (e) {
      setState(() {
        _messages.add({'role': 'error', 'content': '连接失败，请确认后端正在运行'});
        _streaming = false;
        _streamingText = '';
      });
    }
  }

  Map<String, dynamic> _parseJson(String s) {
    return jsonDecode(s) as Map<String, dynamic>;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showLogin() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.9,
        child: LoginScreen(onSuccess: () => Navigator.pop(context)),
      ),
    );
  }

  void _newChat() => setState(() {
    _messages = [];
    _sessionId = null;
    _streamingText = '';
    _reasoningText = '';
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 科研助手'),
        actions: [
          // 模型选择
          PopupMenuButton<String>(
            initialValue: _currentModel,
            onSelected: (v) => setState(() => _currentModel = v),
            itemBuilder: (_) => _models
                .map((m) => PopupMenuItem(
                      value: m['id'],
                      child: Text(m['name']!),
                    ))
                .toList(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Chip(
                label: Text(_models.firstWhere(
                    (m) => m['id'] == _currentModel)['name']!),
                avatar: const Icon(Icons.smart_toy_outlined, size: 16),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_comment_outlined),
            tooltip: '新对话',
            onPressed: _newChat,
          ),
        ],
      ),
      body: Column(
        children: [
          // 未登录提示
          if (!_auth.isLoggedIn)
            MaterialBanner(
              content: const Text('登录后可使用 AI 助手，并保存对话历史'),
              actions: [
                TextButton(onPressed: _showLogin, child: const Text('去登录')),
              ],
            ),

          // 消息列表
          Expanded(
            child: _messages.isEmpty && _streamingText.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length + ((_streamingText.isNotEmpty || _reasoningText.isNotEmpty) ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i == _messages.length && (_streamingText.isNotEmpty || _reasoningText.isNotEmpty)) {
                        return _buildBubble({
                          'role': 'assistant',
                          'content': _streamingText,
                          if (_reasoningText.isNotEmpty) 'reasoning': _reasoningText,
                        }, streaming: true);
                      }
                      return _buildBubble(_messages[i]);
                    },
                  ),
          ),

          // 输入框
          _buildInput(cs),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.smart_toy_outlined, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text('AI 科研助手', style: TextStyle(fontSize: 18, color: Colors.grey[600])),
          const SizedBox(height: 8),
          Text('可以问论文、统计、编程、做图...', style: TextStyle(color: Colors.grey[500])),
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              '帮我解释这篇论文的方法',
              '怎么用R做生存分析？',
              '帮我写 Python 画散点图',
              '这个统计结果说明什么？',
            ].map((q) => ActionChip(
              label: Text(q, style: const TextStyle(fontSize: 12)),
              onPressed: () {
                _msgCtrl.text = q;
                _sendMessage();
              },
            )).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildBubble(Map<String, dynamic> msg, {bool streaming = false}) {
    final isUser = msg['role'] == 'user';
    final isError = msg['role'] == 'error';
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: isError ? cs.errorContainer : cs.primaryContainer,
              child: Icon(
                isError ? Icons.error_outline : Icons.smart_toy_outlined,
                size: 16,
                color: isError ? cs.error : cs.primary,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isUser
                    ? cs.primary
                    : isError
                        ? cs.errorContainer
                        : cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 思考过程（R1模型）
                  if (!isUser && msg['reasoning'] != null && (msg['reasoning'] as String).isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.withOpacity(0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.psychology, size: 14, color: Colors.amber[700]),
                              const SizedBox(width: 4),
                              Text('思考过程', style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600,
                                color: Colors.amber[700],
                              )),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            msg['reasoning'] as String,
                            style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                          ),
                        ],
                      ),
                    ),
                  Text(
                    msg['content'] as String,
                    style: TextStyle(
                      color: isUser ? cs.onPrimary : null,
                    ),
                  ),
                  if (streaming) ...[
                    const SizedBox(height: 4),
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary),
                    ),
                  ]
                ],
              ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: cs.primaryContainer,
              child: Icon(Icons.person_outline, size: 16, color: cs.primary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInput(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _msgCtrl,
              maxLines: 4,
              minLines: 1,
              decoration: const InputDecoration(
                hintText: '问任何科研问题...',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onSubmitted: (_) => _sendMessage(),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _streaming ? null : _sendMessage,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.all(14),
            ),
            child: _streaming
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send),
          ),
        ],
      ),
    );
  }
}
