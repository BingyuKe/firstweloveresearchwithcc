import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../services/auth_provider.dart';
import '../auth/login_screen.dart';
import '../messaging/chat_screen.dart';

class MatchingScreen extends StatefulWidget {
  const MatchingScreen({super.key});

  @override
  State<MatchingScreen> createState() => _MatchingScreenState();
}

class _MatchingScreenState extends State<MatchingScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));
  List<Map<String, dynamic>> _recommendations = [];
  bool _loading = false;
  bool _profileSet = false;

  @override
  void initState() {
    super.initState();
    if (_auth.isLoggedIn) _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      // 检查用户是否已设置匹配资料
      final profile = await _dio.get('/matching/profile',
          options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}));
      final data = profile.data as Map<String, dynamic>;
      _profileSet = (data['skills'] as List?)?.isNotEmpty == true ||
          (data['collaboration_needs'] as List?)?.isNotEmpty == true;

      // 获取推荐
      final resp = await _dio.get('/matching/recommend',
          options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}));
      setState(() => _recommendations = List<Map<String, dynamic>>.from(resp.data as List));
    } catch (_) {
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
          _loadData();
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!_auth.isLoggedIn) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text('登录后可以找到合作伙伴'),
            const SizedBox(height: 16),
            FilledButton(onPressed: _showLogin, child: const Text('去登录')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 设置匹配资料提示
          if (!_profileSet)
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('完善匹配资料，更容易找到合作伙伴',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    FilledButton.tonal(
                      onPressed: () => _showProfileEditor(),
                      child: const Text('填写技能和需求'),
                    ),
                  ],
                ),
              ),
            ),

          if (!_profileSet) const SizedBox(height: 16),

          // 推荐列表
          if (_loading)
            const Center(child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ))
          else if (_recommendations.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    Icon(Icons.search_off, size: 48, color: Colors.grey[400]),
                    const SizedBox(height: 8),
                    Text('暂无推荐，先完善资料吧', style: TextStyle(color: Colors.grey[500])),
                  ],
                ),
              ),
            )
          else
            ..._recommendations.map((u) => _UserMatchCard(
              user: u,
              onTap: () => _showUserProfile(u),
              onMessage: () => _openChat(u),
            )),
        ],
      ),
    );
  }

  void _showProfileEditor() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MatchingProfileSheet(
        dio: _dio,
        auth: _auth,
        onSaved: _loadData,
      ),
    );
  }

  void _showUserProfile(Map<String, dynamic> user) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _UserProfileSheet(user: user, onMessage: () => _openChat(user)),
    );
  }

  void _openChat(Map<String, dynamic> user) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => PrivateChatScreen(
        userId: user['id'] as int,
        username: user['username'] as String? ?? '',
      ),
    ));
  }
}


// ── 推荐用户卡片 ─────────────────────────────────────────────────────────────

class _UserMatchCard extends StatelessWidget {
  final Map<String, dynamic> user;
  final VoidCallback onTap;
  final VoidCallback onMessage;

  const _UserMatchCard({required this.user, required this.onTap, required this.onMessage});

  @override
  Widget build(BuildContext context) {
    final fields = List<String>.from(user['research_fields'] as List? ?? []);
    final skills = List<String>.from(user['skills'] as List? ?? []);
    final needs = List<String>.from(user['collaboration_needs'] as List? ?? []);
    final cs = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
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
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: cs.primaryContainer,
                    child: Text(
                      (user['username'] as String? ?? '?')[0].toUpperCase(),
                      style: TextStyle(fontSize: 18, color: cs.primary),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user['username'] as String? ?? '',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        if ((user['institution'] as String?)?.isNotEmpty == true)
                          Text(user['institution'] as String,
                              style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                        if (user['education_level'] != null)
                          Text(user['education_level'] as String,
                              style: TextStyle(color: Colors.grey[500], fontSize: 12)),
                      ],
                    ),
                  ),
                  // 匹配分数
                  if ((user['match_score'] as int? ?? 0) > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text('匹配 ${user['match_score']}',
                          style: TextStyle(fontSize: 11, color: cs.primary, fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
              if (fields.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: fields.map((f) => Chip(
                    label: Text(f, style: const TextStyle(fontSize: 11)),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  )).toList(),
                ),
              ],
              if (skills.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('擅长：${skills.join("、")}',
                    style: TextStyle(fontSize: 13, color: Colors.green[700])),
              ],
              if (needs.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('需要：${needs.join("、")}',
                    style: TextStyle(fontSize: 13, color: Colors.orange[700])),
              ],
              if ((user['goals'] as String?)?.isNotEmpty == true) ...[
                const SizedBox(height: 4),
                Text(user['goals'] as String,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: Colors.grey[600])),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FollowButton(userId: user['id'] as int, compact: true),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.chat_outlined, size: 16),
                    label: const Text('私信'),
                    onPressed: onMessage,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}


// ── 匹配资料编辑 ─────────────────────────────────────────────────────────────

class _MatchingProfileSheet extends StatefulWidget {
  final Dio dio;
  final AuthProvider auth;
  final VoidCallback onSaved;
  const _MatchingProfileSheet({required this.dio, required this.auth, required this.onSaved});

  @override
  State<_MatchingProfileSheet> createState() => _MatchingProfileSheetState();
}

class _MatchingProfileSheetState extends State<_MatchingProfileSheet> {
  final _goalsCtrl = TextEditingController();
  final List<String> _skills = [];
  final List<String> _needs = [];
  String? _educationLevel;
  bool _saving = false;

  static const _allSkills = [
    '统计分析', 'Python', 'R语言', '机器学习', '深度学习',
    '实验设计', '数据可视化', '文献综述', '论文写作',
    '生物信息', '分子生物', '临床研究', '流行病学',
    '图像处理', 'MATLAB', 'SPSS', 'SAS',
  ];

  static const _allNeeds = [
    '统计分析', '编程', '做图', '数据处理', '实验操作',
    '论文润色', '文献翻译', '临床数据', '样本收集',
    '机器学习建模', '生物信息分析',
  ];

  static const _levels = ['本科生', '硕士', '博士', '博士后', '教职'];

  @override
  void dispose() {
    _goalsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.dio.put(
        '/matching/profile',
        data: {
          'skills': _skills,
          'goals': _goalsCtrl.text.trim(),
          'collaboration_needs': _needs,
          'education_level': _educationLevel,
        },
        options: Options(headers: {'Authorization': 'Bearer ${widget.auth.token}'}),
      );
      widget.onSaved();
      if (mounted) Navigator.pop(context);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          controller: scrollCtrl,
          children: [
            Row(
              children: [
                const Text('匹配资料', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const Spacer(),
                FilledButton(onPressed: _saving ? null : _save, child: const Text('保存')),
              ],
            ),
            const SizedBox(height: 16),

            // 学历
            const Text('学历阶段', style: TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _levels.map((l) => ChoiceChip(
                label: Text(l),
                selected: _educationLevel == l,
                onSelected: (v) => setState(() => _educationLevel = v ? l : null),
              )).toList(),
            ),
            const SizedBox(height: 16),

            // 技能
            const Text('我擅长的（选择技能）', style: TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _allSkills.map((s) => FilterChip(
                label: Text(s, style: const TextStyle(fontSize: 12)),
                selected: _skills.contains(s),
                onSelected: (v) => setState(() => v ? _skills.add(s) : _skills.remove(s)),
              )).toList(),
            ),
            const SizedBox(height: 16),

            // 需求
            const Text('我需要的（寻找合作方向）', style: TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _allNeeds.map((n) => FilterChip(
                label: Text(n, style: const TextStyle(fontSize: 12)),
                selected: _needs.contains(n),
                onSelected: (v) => setState(() => v ? _needs.add(n) : _needs.remove(n)),
              )).toList(),
            ),
            const SizedBox(height: 16),

            // 目标
            const Text('合作目标（选填）', style: TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            TextField(
              controller: _goalsCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: '例如：医学生，想找会Python的同学帮做数据分析和可视化',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// ── 用户详情 Sheet ───────────────────────────────────────────────────────────

class _UserProfileSheet extends StatelessWidget {
  final Map<String, dynamic> user;
  final VoidCallback onMessage;
  const _UserProfileSheet({required this.user, required this.onMessage});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fields = List<String>.from(user['research_fields'] as List? ?? []);
    final skills = List<String>.from(user['skills'] as List? ?? []);
    final needs = List<String>.from(user['collaboration_needs'] as List? ?? []);

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.8,
      expand: false,
      builder: (_, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: CircleAvatar(
              radius: 40,
              backgroundColor: cs.primaryContainer,
              child: Text(
                (user['username'] as String? ?? '?')[0].toUpperCase(),
                style: TextStyle(fontSize: 32, color: cs.primary),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(child: Text(user['username'] as String? ?? '',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
          if ((user['institution'] as String?)?.isNotEmpty == true)
            Center(child: Text(user['institution'] as String, style: TextStyle(color: Colors.grey[600]))),
          if (user['education_level'] != null)
            Center(child: Text(user['education_level'] as String, style: TextStyle(color: Colors.grey[500], fontSize: 13))),
          const SizedBox(height: 16),

          if (fields.isNotEmpty) ...[
            const Text('研究领域', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, children: fields.map((f) => Chip(label: Text(f, style: const TextStyle(fontSize: 12)), visualDensity: VisualDensity.compact)).toList()),
            const SizedBox(height: 12),
          ],

          if (skills.isNotEmpty) ...[
            const Text('擅长技能', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, children: skills.map((s) => Chip(
              label: Text(s, style: const TextStyle(fontSize: 12)),
              backgroundColor: Colors.green.withOpacity(0.1),
              visualDensity: VisualDensity.compact,
            )).toList()),
            const SizedBox(height: 12),
          ],

          if (needs.isNotEmpty) ...[
            const Text('合作需求', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, children: needs.map((n) => Chip(
              label: Text(n, style: const TextStyle(fontSize: 12)),
              backgroundColor: Colors.orange.withOpacity(0.1),
              visualDensity: VisualDensity.compact,
            )).toList()),
            const SizedBox(height: 12),
          ],

          if ((user['goals'] as String?)?.isNotEmpty == true) ...[
            const Text('合作目标', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(user['goals'] as String, style: TextStyle(color: Colors.grey[700])),
            const SizedBox(height: 12),
          ],

          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FollowButton(userId: user['id'] as int),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.chat),
                  label: const Text('发私信'),
                  onPressed: () {
                    Navigator.pop(context);
                    onMessage();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}


// ── 关注按钮 / Follow button ──────────────────────────────────────────────────
//
// 自管理状态：加载时拉 /follows/status/{userId}，点击后切换，同步 UI。
// Self-contained: fetches follow state on init, toggles on tap.

class FollowButton extends StatefulWidget {
  final int userId;
  final bool compact;
  const FollowButton({super.key, required this.userId, this.compact = false});

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  final _auth = AuthProvider();
  late final Dio _dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));
  bool _loading = true;
  bool _following = false;
  bool _followsMe = false;
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    _fetchStatus();
  }

  Future<void> _fetchStatus() async {
    if (!_auth.isLoggedIn) { setState(() => _loading = false); return; }
    try {
      final resp = await _dio.get(
        '/follows/status/${widget.userId}',
        options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
      );
      if (!mounted) return;
      final data = resp.data as Map;
      setState(() {
        _following = data['following'] as bool? ?? false;
        _followsMe = data['follows_me'] as bool? ?? false;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    if (!_auth.isLoggedIn || _pending) return;
    setState(() => _pending = true);
    try {
      if (_following) {
        await _dio.delete(
          '/follows/${widget.userId}',
          options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
        );
        if (mounted) setState(() => _following = false);
      } else {
        await _dio.post(
          '/follows/${widget.userId}',
          options: Options(headers: {'Authorization': 'Bearer ${_auth.token}'}),
        );
        if (mounted) setState(() => _following = true);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return SizedBox(
        height: widget.compact ? 32 : 40,
        width: widget.compact ? 64 : 90,
        child: const Center(
          child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    }

    String label;
    IconData icon;
    if (_following && _followsMe) {
      label = '互相关注';
      icon = Icons.swap_horiz;
    } else if (_following) {
      label = '已关注';
      icon = Icons.check;
    } else if (_followsMe) {
      label = '回关';
      icon = Icons.person_add_alt_1;
    } else {
      label = '关注';
      icon = Icons.person_add_alt_1;
    }

    if (widget.compact) {
      return _following
          ? OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(icon, size: 14),
              label: Text(label, style: const TextStyle(fontSize: 12)),
              onPressed: _pending ? null : _toggle,
            )
          : FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
              icon: Icon(icon, size: 14),
              label: Text(label, style: const TextStyle(fontSize: 12)),
              onPressed: _pending ? null : _toggle,
            );
    }

    return _following
        ? OutlinedButton.icon(
            icon: Icon(icon),
            label: Text(label),
            onPressed: _pending ? null : _toggle,
          )
        : FilledButton.tonalIcon(
            icon: Icon(icon),
            label: Text(label),
            onPressed: _pending ? null : _toggle,
          );
  }
}
