class VocabEntry {
  final int? id;
  final String word;
  final String? definition;
  final String? definitionZh;
  final String? contextSentence;
  final String? paperId;
  final String? paperTitle;
  final DateTime? createdAt;

  VocabEntry({
    this.id,
    required this.word,
    this.definition,
    this.definitionZh,
    this.contextSentence,
    this.paperId,
    this.paperTitle,
    this.createdAt,
  });

  factory VocabEntry.fromJson(Map<String, dynamic> json) {
    return VocabEntry(
      id: json['id'],
      word: json['word'] ?? '',
      definition: json['definition'],
      definitionZh: json['definition_zh'],
      contextSentence: json['context_sentence'],
      paperId: json['paper_id'],
      paperTitle: json['paper_title'],
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'])
          : null,
    );
  }
}

class WordDefinition {
  final String word;
  final String? phonetic;
  final List<WordMeaning> definitions;
  final String? definitionZh;
  final List<String> examples;

  WordDefinition({
    required this.word,
    this.phonetic,
    required this.definitions,
    this.definitionZh,
    required this.examples,
  });

  factory WordDefinition.fromJson(Map<String, dynamic> json) {
    return WordDefinition(
      word: json['word'] ?? '',
      phonetic: json['phonetic'],
      definitions: (json['definitions'] as List? ?? [])
          .map((d) => WordMeaning.fromJson(d))
          .toList(),
      definitionZh: json['definition_zh'],
      examples: List<String>.from(json['examples'] ?? []),
    );
  }
}

class WordMeaning {
  final String pos;
  final String definition;
  final String? example;

  WordMeaning({required this.pos, required this.definition, this.example});

  factory WordMeaning.fromJson(Map<String, dynamic> json) {
    return WordMeaning(
      pos: json['pos'] ?? '',
      definition: json['definition'] ?? '',
      example: json['example'],
    );
  }
}
