import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/paper.dart';
import '../../services/api_service.dart';
import '../../widgets/word_popup.dart';

class ReaderScreen extends StatefulWidget {
  final Paper paper;

  const ReaderScreen({super.key, required this.paper});

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final _api = ApiService();

  List<BilingualParagraph> _paragraphs = [];
  String? _titleZh;
  bool _loading = true;
  String? _error;

  // 同步滚动控制器
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadBilingual();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadBilingual() async {
    // 先用本地数据显示英文，避免等待
    if (widget.paper.paragraphs != null && widget.paper.paragraphs!.isNotEmpty) {
      setState(() {
        _paragraphs = widget.paper.paragraphs!;
        _titleZh = widget.paper.titleZh;
        _loading = false;
      });
      return;
    }

    try {
      final data = await _api.getBilingualPaper(widget.paper.id);
      final List<BilingualParagraph> paragraphs = (data['paragraphs'] as List?)
              ?.map((p) => BilingualParagraph.fromJson(p))
              .toList() ??
          [];

      // 如果服务器没有段落，用摘要构建段落
      if (paragraphs.isEmpty && widget.paper.abstract != null) {
        paragraphs.add(BilingualParagraph(
          en: widget.paper.abstract!,
          zh: data['abstract_zh'] ?? widget.paper.abstract!,
        ));
      }

      setState(() {
        _paragraphs = paragraphs;
        _titleZh = data['title_zh'];
        _loading = false;
      });
    } catch (e) {
      // 降级：用摘要英文展示
      setState(() {
        _error = '$e';
        _loading = false;
        if (widget.paper.abstract != null) {
          _paragraphs = [
            BilingualParagraph(
              en: widget.paper.abstract!,
              zh: '（翻译加载失败，请检查网络）',
            )
          ];
        }
      });
    }
  }

  void _onWordTap(String word, String sentence) {
    WordPopup.show(
      context,
      word: word,
      contextSentence: sentence,
      paper: widget.paper,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.paper.journal ?? widget.paper.source,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            Text(
              '双语阅读',
              style: theme.textTheme.titleSmall,
            ),
          ],
        ),
        actions: [
          if (widget.paper.url != null)
            IconButton(
              icon: const Icon(Icons.open_in_browser),
              tooltip: '原文链接',
              onPressed: () => launchUrl(Uri.parse(widget.paper.url!)),
            ),
        ],
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('正在生成双语翻译…'),
                ],
              ),
            )
          : CustomScrollView(
              controller: _scrollController,
              slivers: [
                // 标题块
                SliverToBoxAdapter(
                  child: _TitleBlock(
                    titleEn: widget.paper.title,
                    titleZh: _titleZh,
                    authors: widget.paper.authorsDisplay,
                    publishedAt: widget.paper.publishedAt,
                    journal: widget.paper.journal,
                    onWordTap: _onWordTap,
                  ),
                ),

                // 提示栏
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.tertiaryContainer
                          .withOpacity(0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.touch_app,
                            size: 14,
                            color: theme.colorScheme.tertiary),
                        const SizedBox(width: 6),
                        Text(
                          '长按英文单词可加入生词本',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onTertiaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 段落列表
                SliverList.builder(
                  itemCount: _paragraphs.length,
                  itemBuilder: (_, i) => _BilingualParagraphWidget(
                    paragraph: _paragraphs[i],
                    index: i,
                    onWordTap: _onWordTap,
                  ),
                ),

                const SliverToBoxAdapter(child: SizedBox(height: 60)),
              ],
            ),
    );
  }
}

// ─── 标题块 ───────────────────────────────────────────────

class _TitleBlock extends StatelessWidget {
  final String titleEn;
  final String? titleZh;
  final String authors;
  final DateTime? publishedAt;
  final String? journal;
  final void Function(String word, String sentence) onWordTap;

  const _TitleBlock({
    required this.titleEn,
    this.titleZh,
    required this.authors,
    this.publishedAt,
    this.journal,
    required this.onWordTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 英文标题
          _SelectableEnglishText(
            text: titleEn,
            style: theme.textTheme.titleMedium!.copyWith(
              fontWeight: FontWeight.bold,
              height: 1.5,
            ),
            onWordTap: (w) => onWordTap(w, titleEn),
          ),
          if (titleZh != null) ...[
            const SizedBox(height: 8),
            Text(
              titleZh!,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          if (authors.isNotEmpty)
            Row(
              children: [
                Icon(Icons.person_outline,
                    size: 13, color: theme.colorScheme.outline),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    authors,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ─── 双语段落 ─────────────────────────────────────────────

class _BilingualParagraphWidget extends StatelessWidget {
  final BilingualParagraph paragraph;
  final int index;
  final void Function(String word, String sentence) onWordTap;

  const _BilingualParagraphWidget({
    required this.paragraph,
    required this.index,
    required this.onWordTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEven = index % 2 == 0;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isEven ? null : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 英文段落（可点词）
          _SelectableEnglishText(
            text: paragraph.en,
            style: theme.textTheme.bodyMedium!.copyWith(
              height: 1.7,
              color: theme.colorScheme.onSurface,
            ),
            onWordTap: (w) => onWordTap(w, paragraph.en),
          ),
          const SizedBox(height: 8),
          Container(height: 1, color: theme.colorScheme.outlineVariant.withOpacity(0.4)),
          const SizedBox(height: 8),
          // 中文翻译
          Text(
            paragraph.zh,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.7,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 可点击英文文本 ───────────────────────────────────────

class _SelectableEnglishText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final void Function(String word) onWordTap;

  const _SelectableEnglishText({
    required this.text,
    required this.style,
    required this.onWordTap,
  });

  @override
  Widget build(BuildContext context) {
    final words = _tokenize(text);
    return Text.rich(
      TextSpan(
        children: words.map((token) {
          if (token.isWord) {
            return WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: GestureDetector(
                onLongPress: () => onWordTap(token.text),
                child: Text(
                  token.text,
                  style: style,
                ),
              ),
            );
          }
          return TextSpan(text: token.text, style: style);
        }).toList(),
      ),
    );
  }

  List<_Token> _tokenize(String text) {
    final tokens = <_Token>[];
    final regex = RegExp(r"[a-zA-Z]+(?:[-'][a-zA-Z]+)*");
    int last = 0;
    for (final match in regex.allMatches(text)) {
      if (match.start > last) {
        tokens.add(_Token(text.substring(last, match.start), false));
      }
      tokens.add(_Token(match.group(0)!, true));
      last = match.end;
    }
    if (last < text.length) {
      tokens.add(_Token(text.substring(last), false));
    }
    return tokens;
  }
}

class _Token {
  final String text;
  final bool isWord;
  _Token(this.text, this.isWord);
}
