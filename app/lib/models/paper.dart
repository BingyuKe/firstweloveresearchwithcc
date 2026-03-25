class Paper {
  final String id;
  final String title;
  final String? titleZh;
  final String? abstract;
  final String? abstractZh;
  final List<String> authors;
  final String? journal;
  final String? doi;
  final String? url;
  final String? pdfUrl;
  final DateTime? publishedAt;
  final String source;
  final List<String> categories;
  final List<BilingualParagraph>? paragraphs;

  Paper({
    required this.id,
    required this.title,
    this.titleZh,
    this.abstract,
    this.abstractZh,
    required this.authors,
    this.journal,
    this.doi,
    this.url,
    this.pdfUrl,
    this.publishedAt,
    required this.source,
    required this.categories,
    this.paragraphs,
  });

  factory Paper.fromJson(Map<String, dynamic> json) {
    List<BilingualParagraph>? paragraphs;
    if (json['paragraphs'] != null) {
      paragraphs = (json['paragraphs'] as List)
          .map((p) => BilingualParagraph.fromJson(p))
          .toList();
    }
    return Paper(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      titleZh: json['title_zh'],
      abstract: json['abstract'],
      abstractZh: json['abstract_zh'],
      authors: List<String>.from(json['authors'] ?? []),
      journal: json['journal'],
      doi: json['doi'],
      url: json['url'],
      pdfUrl: json['pdf_url'],
      publishedAt: json['published_at'] != null
          ? DateTime.tryParse(json['published_at'])
          : null,
      source: json['source'] ?? 'unknown',
      categories: List<String>.from(json['categories'] ?? []),
      paragraphs: paragraphs,
    );
  }

  String get shortAbstract {
    final text = abstract ?? '';
    if (text.length <= 180) return text;
    return '${text.substring(0, 180)}...';
  }

  String get authorsDisplay {
    if (authors.isEmpty) return '';
    if (authors.length <= 3) return authors.join(', ');
    return '${authors.take(3).join(', ')} et al.';
  }
}

class BilingualParagraph {
  final String en;
  final String zh;

  BilingualParagraph({required this.en, required this.zh});

  factory BilingualParagraph.fromJson(Map<String, dynamic> json) {
    return BilingualParagraph(
      en: json['en'] ?? '',
      zh: json['zh'] ?? '',
    );
  }
}
