import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_provider.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback? onSuccess;
  const LoginScreen({super.key, this.onSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  bool _loading = false;
  String? _error;

  // 登录表单
  final _loginUsernameCtrl = TextEditingController();
  final _loginPasswordCtrl = TextEditingController();

  // 注册表单
  final _regEmailCtrl = TextEditingController();
  final _regUsernameCtrl = TextEditingController();
  final _regPasswordCtrl = TextEditingController();
  final _regInstitutionCtrl = TextEditingController();
  final List<String> _selectedFields = [];

  static const _allFields = [
    '医学', '生物', '化学', '物理', '统计', '编程',
    '机器学习', '神经科学', '生态', '材料', '数学', '经济'
  ];

  @override
  void dispose() {
    _tabs.dispose();
    _loginUsernameCtrl.dispose();
    _loginPasswordCtrl.dispose();
    _regEmailCtrl.dispose();
    _regUsernameCtrl.dispose();
    _regPasswordCtrl.dispose();
    _regInstitutionCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() { _loading = true; _error = null; });
    try {
      await context.read<AuthProvider>().login(
        usernameOrEmail: _loginUsernameCtrl.text.trim(),
        password: _loginPasswordCtrl.text,
      );
      widget.onSuccess?.call();
    } catch (e) {
      setState(() => _error = _parseError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _register() async {
    if (_regEmailCtrl.text.isEmpty || _regUsernameCtrl.text.isEmpty ||
        _regPasswordCtrl.text.isEmpty) {
      setState(() => _error = '请填写所有必填项');
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      await context.read<AuthProvider>().register(
        email: _regEmailCtrl.text.trim(),
        username: _regUsernameCtrl.text.trim(),
        password: _regPasswordCtrl.text,
        researchFields: _selectedFields,
        institution: _regInstitutionCtrl.text.trim(),
      );
      widget.onSuccess?.call();
    } catch (e) {
      setState(() => _error = _parseError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _parseError(dynamic e) {
    if (e.toString().contains('该邮箱')) return '该邮箱已注册';
    if (e.toString().contains('用户名已')) return '用户名已被使用';
    if (e.toString().contains('密码错误')) return '用户名或密码错误';
    return '网络错误，请重试';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 32),
              // Logo
              Icon(Icons.science, size: 56, color: cs.primary),
              const SizedBox(height: 8),
              Text('我们爱科研',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold, color: cs.primary)),
              const SizedBox(height: 4),
              Text('科研人的学术社区', style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 32),

              // Tab 切换
              TabBar(
                controller: _tabs,
                tabs: const [Tab(text: '登录'), Tab(text: '注册')],
              ),
              const SizedBox(height: 24),

              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [_buildLogin(), _buildRegister()],
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: cs.error)),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _loading ? null : () {
                    _tabs.index == 0 ? _login() : _register();
                  },
                  child: _loading
                      ? const SizedBox(height: 20, width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(_tabs.index == 0 ? '登录' : '注册'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogin() {
    return Column(
      children: [
        TextField(
          controller: _loginUsernameCtrl,
          decoration: const InputDecoration(
            labelText: '邮箱或用户名',
            prefixIcon: Icon(Icons.person_outline),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _loginPasswordCtrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: '密码',
            prefixIcon: Icon(Icons.lock_outline),
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _login(),
        ),
      ],
    );
  }

  Widget _buildRegister() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _regEmailCtrl,
            decoration: const InputDecoration(
              labelText: '邮箱 *',
              prefixIcon: Icon(Icons.email_outlined),
              border: OutlineInputBorder(),
            ),
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _regUsernameCtrl,
            decoration: const InputDecoration(
              labelText: '用户名 *',
              prefixIcon: Icon(Icons.person_outline),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _regPasswordCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: '密码 *',
              prefixIcon: Icon(Icons.lock_outline),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _regInstitutionCtrl,
            decoration: const InputDecoration(
              labelText: '所属机构（选填）',
              prefixIcon: Icon(Icons.school_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          const Text('研究领域（选填）', style: TextStyle(fontWeight: FontWeight.w500)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: _allFields.map((f) {
              final selected = _selectedFields.contains(f);
              return FilterChip(
                label: Text(f),
                selected: selected,
                onSelected: (v) => setState(() {
                  v ? _selectedFields.add(f) : _selectedFields.remove(f);
                }),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
