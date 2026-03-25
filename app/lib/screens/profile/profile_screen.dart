import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../services/auth_provider.dart';
import '../auth/login_screen.dart';
import '../vocab/vocab_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));
  List<Map<String, dynamic>> _uploads = [];
  bool _loadingUploads = false;

  @override
  void initState() {
    super.initState();
    if (_auth.isLoggedIn) _fetchUploads();
  }

  Future<void> _fetchUploads() async {
    setState(() => _loadingUploads = true);
    try {
      final resp = await _dio.get(
        '/uploads',
        options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
      );
      setState(() => _uploads = List<Map<String, dynamic>>.from(resp.data as List));
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingUploads = false);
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
          _fetchUploads();
        }),
      ),
    );
  }

  Future<void> _deleteUpload(int id) async {
    try {
      await _dio.delete(
        '/uploads/$id',
        options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
      );
      _fetchUploads();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (!_auth.isLoggedIn) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.person_outline, size: 80, color: Colors.grey[400]),
              const SizedBox(height: 16),
              const Text('登录后查看个人主页', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 16),
              FilledButton(onPressed: _showLogin, child: const Text('去登录')),
            ],
          ),
        ),
      );
    }

    final user = _auth.user!;
    final fields = List<String>.from(user['research_fields'] as List? ?? []);

    return Scaffold(
      appBar: AppBar(
        title: const Text('个人主页'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await _auth.logout();
              setState(() { _uploads = []; });
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchUploads,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 用户信息卡
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: cs.primaryContainer,
                          child: Text(
                            (user['username'] as String? ?? '?')[0].toUpperCase(),
                            style: TextStyle(fontSize: 24, color: cs.primary),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(user['username'] as String? ?? '',
                                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                              if ((user['institution'] as String?)?.isNotEmpty == true)
                                Text(user['institution'] as String,
                                    style: TextStyle(color: Colors.grey[600])),
                              Text(user['email'] as String? ?? '',
                                  style: TextStyle(color: Colors.grey[500], fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (fields.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        children: fields.map((f) => Chip(
                          label: Text(f, style: const TextStyle(fontSize: 12)),
                          visualDensity: VisualDensity.compact,
                        )).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 快捷入口
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.menu_book_outlined),
                    title: const Text('生词本'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const VocabScreen())),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 上传资料区
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('我的学习资料', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                TextButton.icon(
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('上传'),
                  onPressed: _showUploadDialog,
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (_loadingUploads)
              const Center(child: CircularProgressIndicator())
            else if (_uploads.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(Icons.upload_file_outlined, size: 48, color: Colors.grey[400]),
                      const SizedBox(height: 8),
                      Text('上传教材、论文，AI 助手会学习并记住',
                          style: TextStyle(color: Colors.grey[500]),
                          textAlign: TextAlign.center),
                    ],
                  ),
                ),
              )
            else
              ..._uploads.map((u) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: _fileIcon(u['file_type'] as String? ?? ''),
                  title: Text(u['original_name'] as String? ?? '',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${_formatSize(u['file_size'] as int? ?? 0)}  •  ${(u['summary'] as String? ?? '').substring(0, (u['summary'] as String? ?? '').length.clamp(0, 60))}...',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _deleteUpload(u['id'] as int),
                  ),
                ),
              )),
          ],
        ),
      ),
    );
  }

  Widget _fileIcon(String type) {
    final icons = {
      'pdf': (Icons.picture_as_pdf, Colors.red),
      'txt': (Icons.description_outlined, Colors.blue),
      'md': (Icons.article_outlined, Colors.green),
    };
    final (icon, color) = icons[type] ?? (Icons.insert_drive_file_outlined, Colors.grey);
    return Icon(icon, color: color, size: 32);
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  void _showUploadDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('上传学术资料'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('支持格式：PDF、TXT、Markdown'),
            SizedBox(height: 8),
            Text('上传后 AI 助手会学习你的资料，在对话中给出个性化建议。',
                style: TextStyle(color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('请在手机端使用文件选择器上传，Web 版暂不支持')),
              );
            },
            child: const Text('选择文件'),
          ),
        ],
      ),
    );
  }
}
