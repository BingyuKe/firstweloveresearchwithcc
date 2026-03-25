import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/vocab_entry.dart';
import '../models/paper.dart';
import '../services/api_service.dart';
import '../services/vocab_provider.dart';

class WordPopup extends StatefulWidget {
  final String word;
  final String? contextSentence;
  final Paper paper;

  const WordPopup({
    super.key,
    required this.word,
    this.contextSentence,
    required this.paper,
  });

  static Future<void> show(
    BuildContext context, {
    required String word,
    String? contextSentence,
    required Paper paper,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WordPopup(
        word: word,
        contextSentence: contextSentence,
        paper: paper,
      ),
    );
  }

  @override
  State<WordPopup> createState() => _WordPopupState();
}

class _WordPopupState extends State<WordPopup> {
  final _api = ApiService();
  WordDefinition? _definition;
  bool _loading = true;
  bool _added = false;

  @override
  void initState() {
    super.initState();
    _load();
    _checkAdded();
  }

  void _checkAdded() {
    final vocab = context.read<VocabProvider>();
    setState(() => _added = vocab.contains(widget.word));
  }

  Future<void> _load() async {
    try {
      final def = await _api.lookupWord(widget.word);
      setState(() {
        _definition = def;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _toggleVocab() async {
    final vocab = context.read<VocabProvider>();
    if (_added) return; // 已添加不重复添加
    final ok = await vocab.addWord(
      word: widget.word,
      contextSentence: widget.contextSentence,
      paperId: widget.paper.id,
      paperTitle: widget.paper.title,
    );
    if (ok && mounted) {
      setState(() => _added = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('「${widget.word}」已加入生词本'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      builder: (_, controller) {
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // 拖动手柄
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // 单词标题行
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.word,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (_definition?.phonetic != null)
                            Text(
                              _definition!.phonetic!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.outline,
                              ),
                            ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _added ? null : _toggleVocab,
                      icon: Icon(_added ? Icons.check : Icons.add),
                      label: Text(_added ? '已收藏' : '加入生词本'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _added
                            ? theme.colorScheme.secondaryContainer
                            : null,
                        foregroundColor: _added
                            ? theme.colorScheme.onSecondaryContainer
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              // 内容区
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        controller: controller,
                        padding: const EdgeInsets.all(20),
                        children: [
                          // 中文翻译
                          if (_definition?.definitionZh != null) ...[
                            _SectionTitle('中文翻译'),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer
                                    .withOpacity(0.4),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _definition!.definitionZh!,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          // 英文释义
                          if (_definition?.definitions.isNotEmpty ?? false) ...[
                            _SectionTitle('英文释义'),
                            ...(_definition!.definitions.map((d) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.secondary
                                              .withOpacity(0.15),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          d.pos,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: theme.colorScheme.secondary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          d.definition,
                                          style: theme.textTheme.bodyMedium,
                                        ),
                                      ),
                                    ],
                                  ),
                                ))),
                          ],
                          // 上下文句子
                          if (widget.contextSentence != null) ...[
                            _SectionTitle('原文语境'),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                              ),
                              child: _HighlightedSentence(
                                sentence: widget.contextSentence!,
                                word: widget.word,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.outline,
              letterSpacing: 1,
            ),
      ),
    );
  }
}

class _HighlightedSentence extends StatelessWidget {
  final String sentence;
  final String word;
  const _HighlightedSentence({required this.sentence, required this.word});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lower = sentence.toLowerCase();
    final wordLower = word.toLowerCase();
    final idx = lower.indexOf(wordLower);
    if (idx == -1) {
      return Text(sentence, style: theme.textTheme.bodyMedium);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: sentence.substring(0, idx)),
          TextSpan(
            text: sentence.substring(idx, idx + word.length),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
              backgroundColor: theme.colorScheme.primaryContainer,
            ),
          ),
          TextSpan(text: sentence.substring(idx + word.length)),
        ],
        style: theme.textTheme.bodyMedium,
      ),
    );
  }
}
