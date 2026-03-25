import 'package:flutter/material.dart';
import '../community/community_screen.dart';
import '../matching/matching_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('发现'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(icon: Icon(Icons.forum_outlined), text: '社区'),
            Tab(icon: Icon(Icons.people_outline), text: '找合作'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          CommunityTab(),
          MatchingScreen(),
        ],
      ),
    );
  }
}
