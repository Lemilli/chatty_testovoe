// Data models mirroring docs/api.md. Parsing is lenient: missing optional
// fields fall back to safe defaults so a partial backend never crashes the UI.

DateTime _date(Object? v) => v is String ? (DateTime.tryParse(v)?.toLocal() ?? DateTime.now()) : DateTime.now();
List<String> _strings(Object? v) => v is List ? v.map((e) => '$e').toList() : const [];

enum Level {
  beginner('beginner', 'Beginner', 'A1–A2', '“I like coffee. I work in an office. I want to travel.”'),
  intermediate('intermediate', 'Intermediate', 'B1', '“Last summer I went to Turkey and the food was really good.”'),
  upperIntermediate(
    'upper_intermediate',
    'Upper-intermediate',
    'B2',
    '“I’ve been meaning to travel more, but work keeps getting in the way.”',
  ),
  advanced('advanced', 'Advanced', 'C1+', '“Honestly, I’d rather wander around a city than rush between landmarks.”');

  const Level(this.id, this.title, this.cefr, this.sample);
  final String id, title, cefr, sample;

  static Level fromId(String? id) => Level.values.firstWhere((l) => l.id == id, orElse: () => Level.intermediate);
}

enum SpeechRate {
  slow('slow', 'Slow', 0.38),
  normal('normal', 'Normal', 0.5),
  fast('fast', 'Fast', 0.56);

  const SpeechRate(this.id, this.title, this.iosRate);
  final String id, title;
  final double iosRate;

  static SpeechRate fromId(String? id) =>
      SpeechRate.values.firstWhere((r) => r.id == id, orElse: () => SpeechRate.normal);
}

class UserSettings {
  const UserSettings({this.autoplay = false, this.speechRate = SpeechRate.normal});
  final bool autoplay;
  final SpeechRate speechRate;

  factory UserSettings.fromJson(Map<String, dynamic>? j) =>
      UserSettings(autoplay: j?['autoplay'] == true, speechRate: SpeechRate.fromId(j?['speech_rate'] as String?));
  Map<String, dynamic> toJson() => {'autoplay': autoplay, 'speech_rate': speechRate.id};
  UserSettings copyWith({bool? autoplay, SpeechRate? speechRate}) =>
      UserSettings(autoplay: autoplay ?? this.autoplay, speechRate: speechRate ?? this.speechRate);
}

class User {
  const User({
    required this.name,
    required this.nativeLanguage,
    required this.level,
    required this.interests,
    required this.settings,
  });

  final String name;
  final String nativeLanguage;
  final Level level;
  final List<String> interests;
  final UserSettings settings;

  factory User.fromJson(Map<String, dynamic> j) => User(
    name: (j['name'] as String?) ?? '',
    nativeLanguage: (j['native_language'] as String?) ?? 'ru',
    level: Level.fromId(j['level'] as String?),
    interests: _strings(j['interests']),
    settings: UserSettings.fromJson(j['settings'] as Map<String, dynamic>?),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'native_language': nativeLanguage,
    'level': level.id,
    'interests': interests,
    'settings': settings.toJson(),
  };

  User copyWith({
    String? name,
    String? nativeLanguage,
    Level? level,
    List<String>? interests,
    UserSettings? settings,
  }) => User(
    name: name ?? this.name,
    nativeLanguage: nativeLanguage ?? this.nativeLanguage,
    level: level ?? this.level,
    interests: interests ?? this.interests,
    settings: settings ?? this.settings,
  );
}

class Stats {
  const Stats({this.streakDays = 0, this.wordsToday = 0, this.accuracy, this.messagesTotal = 0});
  final int streakDays, wordsToday, messagesTotal;
  final double? accuracy;

  factory Stats.fromJson(Map<String, dynamic> j) => Stats(
    streakDays: (j['streak_days'] as num?)?.toInt() ?? 0,
    wordsToday: (j['words_today'] as num?)?.toInt() ?? 0,
    accuracy: (j['accuracy'] as num?)?.toDouble(),
    messagesTotal: (j['messages_total'] as num?)?.toInt() ?? 0,
  );
}

class Conversation {
  const Conversation({
    required this.id,
    required this.topicId,
    required this.title,
    required this.subtitle,
    required this.lastMessagePreview,
    required this.messageCount,
    required this.updatedAt,
  });

  final String id;
  final String? topicId;
  final String title, subtitle, lastMessagePreview;
  final int messageCount;
  final DateTime updatedAt;

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
    id: '${j['id']}',
    topicId: j['topic_id'] as String?,
    title: (j['title'] as String?) ?? 'Free talk',
    subtitle: (j['subtitle'] as String?) ?? '',
    lastMessagePreview: (j['last_message_preview'] as String?) ?? '',
    messageCount: (j['message_count'] as num?)?.toInt() ?? 0,
    updatedAt: _date(j['updated_at'] ?? j['created_at']),
  );
}

enum SegmentType { equal, del, ins }

class Segment {
  const Segment(this.type, this.text);
  final SegmentType type;
  final String text;

  factory Segment.fromJson(Map<String, dynamic> j) => Segment(switch (j['type']) {
    'del' => SegmentType.del,
    'ins' => SegmentType.ins,
    _ => SegmentType.equal,
  }, (j['text'] as String?) ?? '');
}

class Edit {
  const Edit({required this.from, required this.to, required this.category, required this.rule});
  final String from, to, category, rule;

  factory Edit.fromJson(Map<String, dynamic> j) => Edit(
    from: (j['from'] as String?) ?? '',
    to: (j['to'] as String?) ?? '',
    category: (j['category'] as String?) ?? '',
    rule: (j['rule'] as String?) ?? '',
  );
}

enum CorrectionType { none, fixed, translated }

class Correction {
  const Correction({
    required this.type,
    required this.correctedText,
    required this.segments,
    required this.edits,
    this.followUpSuggestions = const [],
  });
  final CorrectionType type;
  final String correctedText;
  final List<Segment> segments;
  final List<Edit> edits;

  /// Questions the learner can tap in Explain ("Still unsure?"), in their native language.
  final List<String> followUpSuggestions;

  bool get isPerfect => type == CorrectionType.none;

  factory Correction.fromJson(Map<String, dynamic> j) => Correction(
    type: switch (j['type']) {
      'fixed' => CorrectionType.fixed,
      'translated' => CorrectionType.translated,
      _ => CorrectionType.none,
    },
    correctedText: (j['corrected_text'] as String?) ?? '',
    segments: ((j['segments'] as List?) ?? const []).map((e) => Segment.fromJson(e as Map<String, dynamic>)).toList(),
    edits: ((j['edits'] as List?) ?? const []).map((e) => Edit.fromJson(e as Map<String, dynamic>)).toList(),
    followUpSuggestions: _strings(j['follow_up_suggestions']),
  );
}

/// A question the learner asked in Explain and Chatty's answer (in their native language).
class FollowUp {
  const FollowUp({required this.question, required this.answer, required this.createdAt});
  final String question, answer;
  final DateTime createdAt;

  factory FollowUp.fromJson(Map<String, dynamic> j) => FollowUp(
    question: (j['question'] as String?) ?? '',
    answer: (j['answer'] as String?) ?? '',
    createdAt: _date(j['created_at']),
  );
}

class Hint {
  const Hint({required this.question, required this.ideas, required this.phrases, required this.example});
  final String question, example;
  final List<String> ideas, phrases;

  factory Hint.fromJson(Map<String, dynamic> j) => Hint(
    question: (j['question'] as String?) ?? '',
    ideas: _strings(j['ideas']),
    phrases: _strings(j['phrases']),
    example: (j['example'] as String?) ?? '',
  );
}

enum MessageRole { user, tutor }

enum SendStatus { sent, sending, failed }

class Message {
  const Message({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.input = 'text',
    this.clientId,
    this.correction,
    this.translation,
    this.hint,
    this.quickReplies = const [],
    this.followUps = const [],
    this.status = SendStatus.sent,
  });

  final String id;
  final MessageRole role;
  final String text;
  final DateTime createdAt;
  final String input;
  final String? clientId;
  final Correction? correction;
  final String? translation;
  final Hint? hint;
  final List<String> quickReplies;

  /// Questions asked about this (user) message in Explain, oldest first.
  final List<FollowUp> followUps;
  final SendStatus status;

  bool get isUser => role == MessageRole.user;
  bool get isVoice => input == 'voice';

  factory Message.fromJson(Map<String, dynamic> j) => Message(
    id: '${j['id']}',
    role: j['role'] == 'user' ? MessageRole.user : MessageRole.tutor,
    text: (j['text'] as String?) ?? '',
    createdAt: _date(j['created_at']),
    input: (j['input'] as String?) ?? 'text',
    clientId: j['client_id'] as String?,
    correction: j['correction'] is Map<String, dynamic> ? Correction.fromJson(j['correction']) : null,
    translation: (j['translation'] as String?)?.trim().isEmpty ?? true ? null : j['translation'] as String,
    hint: j['hint'] is Map<String, dynamic> ? Hint.fromJson(j['hint']) : null,
    quickReplies: _strings(j['quick_replies']),
    followUps: ((j['follow_ups'] as List?) ?? const [])
        .map((e) => FollowUp.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  factory Message.pending({required String clientId, required String text, required String input}) => Message(
    id: 'local-$clientId',
    role: MessageRole.user,
    text: text,
    createdAt: DateTime.now(),
    input: input,
    clientId: clientId,
    status: SendStatus.sending,
  );

  Message withStatus(SendStatus s) => copyWith(status: s);

  Message copyWith({SendStatus? status, List<FollowUp>? followUps}) => Message(
    id: id,
    role: role,
    text: text,
    createdAt: createdAt,
    input: input,
    clientId: clientId,
    correction: correction,
    translation: translation,
    hint: hint,
    quickReplies: quickReplies,
    followUps: followUps ?? this.followUps,
    status: status ?? this.status,
  );
}

class WordCard {
  const WordCard({
    required this.word,
    required this.ipa,
    required this.partOfSpeech,
    required this.translation,
    required this.definition,
    required this.example,
    this.note,
  });

  final String word, ipa, partOfSpeech, translation, definition, example;
  final String? note;

  factory WordCard.fromJson(Map<String, dynamic> j) => WordCard(
    word: (j['word'] as String?) ?? '',
    ipa: (j['ipa'] as String?) ?? '',
    partOfSpeech: (j['part_of_speech'] as String?) ?? '',
    translation: (j['translation'] as String?) ?? '',
    definition: (j['definition'] as String?) ?? '',
    example: (j['example'] as String?) ?? '',
    note: (j['note'] as String?)?.trim().isEmpty ?? true ? null : j['note'] as String,
  );

  Map<String, dynamic> toJson() => {
    'word': word,
    'ipa': ipa,
    'part_of_speech': partOfSpeech,
    'translation': translation,
    'definition': definition,
    'example': example,
    'note': note,
  };
}

class SavedWord {
  const SavedWord({required this.id, required this.card, required this.context, required this.createdAt});
  final String id;
  final WordCard card;
  final String context;
  final DateTime createdAt;

  factory SavedWord.fromJson(Map<String, dynamic> j) => SavedWord(
    id: '${j['id']}',
    card: WordCard.fromJson(j),
    context: (j['context'] as String?) ?? '',
    createdAt: _date(j['created_at']),
  );
}
