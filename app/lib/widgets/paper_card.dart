import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/paper.dart';

class PaperCard extends StatelessWidget {
  final Paper paper;
  final VoidCallback onTap;

  const PaperCard({super.key, required this.paper, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 标签行
              Row(
                children: [
                  _SourceBadge(source: paper.source, journal: paper.journal),
                  const Spacer(),
                  if (paper.publishedAt != null)
                    Text(
                      DateFormat('yyyy-MM-dd').format(paper.publishedAt!),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              // 标题
              Text(
                paper.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              // 摘要
              if (paper.shortAbstract.isNotEmpty)
                Text(
                  paper.shortAbstract,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 8),
              // 作者
              if (paper.authorsDisplay.isNotEmpty)
                Row(
                  children: [
                    Icon(Icons.person_outline,
                        size: 14, color: theme.colorScheme.outline),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        paper.authorsDisplay,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                          fontStyle: FontStyle.italic,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.translate, size: 14,
                        color: theme.colorScheme.primary),
                    const SizedBox(width: 4),
                    Text(
                      '双语阅读',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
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

class _SourceBadge extends StatelessWidget {
  final String source;
  final String? journal;

  const _SourceBadge({required this.source, this.journal});

  @override
  Widget build(BuildContext context) {
    final label = journal ?? source.toUpperCase();
    final color = _colorForSource(source);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        label.length > 18 ? '${label.substring(0, 18)}…' : label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Color _colorForSource(String source) {
    switch (source) {
      case 'arxiv':
        return Colors.deepOrange;
      case 'pubmed':
        return Colors.blue;
      case 'rss':
        return Colors.teal;
      default:
        return Colors.grey;
    }
  }
}
