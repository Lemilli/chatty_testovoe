import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'appearance.dart';
import 'models.dart';
import 'providers.dart';
import 'voice.dart';

/// Interface language. Chatty herself always speaks English; this only changes the app around her.
enum AppLang {
  en('en', 'English'),
  ru('ru', 'Русский');

  const AppLang(this.code, this.nativeName);
  final String code, nativeName;

  static AppLang fromCode(String? code) => code == 'ru' ? AppLang.ru : AppLang.en;

  /// Russian if the phone is set to Russian, English otherwise. The user can switch on the Welcome screen.
  static AppLang fromDevice() => ui.PlatformDispatcher.instance.locale.languageCode == 'ru' ? AppLang.ru : AppLang.en;
}

class AppLangNotifier extends Notifier<AppLang> {
  static const _key = 'ui_lang';

  @override
  AppLang build() {
    final saved = ref.read(prefsProvider).getString(_key);
    return saved == null ? AppLang.fromDevice() : AppLang.fromCode(saved);
  }

  void set(AppLang lang) {
    ref.read(prefsProvider).setString(_key, lang.code);
    state = lang;
  }
}

final appLangProvider = NotifierProvider<AppLangNotifier, AppLang>(AppLangNotifier.new);

/// All interface strings. English and Russian.
abstract class S {
  const S();

  static S of(AppLang lang) => lang == AppLang.ru ? const _Ru() : const _En();

  String get localeName;
  DateFormat dateFormat(String pattern) => DateFormat(pattern, localeName);

  // Common
  String get continueLabel;
  String get save;
  String get cancel;
  String get delete;
  String get retry;
  String get tryAgain;
  String get done;
  String get gotIt;
  String get close;
  String get back;
  String get today;
  String get yesterday;
  String get justNow;
  String minutesAgo(int n);
  String get freeTalk;
  String get freeTalkSubtitle;

  // Errors
  String get errOffline;
  String get errTimeout;
  String get errAi;
  String get errGeneric;
  String get cantReachChatty;

  /// The model labels each edit with a short English tag (Tense, Articles…) and a part of
  /// speech (noun, verb…). Shown in the interface language; unknown tags stay as they are.
  Map<String, String> get _tagNames => const {};
  String grammarTag(String tag) => _tagNames[tag.trim().toLowerCase()] ?? tag;
  String partOfSpeech(String pos) => _tagNames[pos.trim().toLowerCase()] ?? pos;

  String error(Object e) {
    if (e is ApiException) {
      return switch (e.kind) {
        ApiErrorKind.offline => errOffline,
        ApiErrorKind.timeout => errTimeout,
        ApiErrorKind.ai => errAi,
        ApiErrorKind.other => errGeneric,
      };
    }
    return errGeneric;
  }

  // Welcome & onboarding
  String get welcomeTitle;
  String get welcomeSubtitle;
  String get welcomeRule;
  String get getStarted;
  String get setupTime;
  String stepOf(int step, int total);
  String get aboutBubble;
  String get whatsYourName;
  String get yourName;
  String get namePlaceholder;
  String get explanationsIn;

  /// Short row title in Settings (the question form wrapped awkwardly on an iPhone SE).
  String get explanationsLanguage;
  String get explanationsInHint;
  String get levelTitle;
  String levelSubtitle(String name);
  String get soundsLike;
  String get changeAnytime;
  String get interestsTitle;
  String get interestsSubtitle;
  String firstUp(String topic);
  String get switchTopicsLater;
  String get startFirstConversation;
  String get pickAtLeastOne;
  String selectedCount(int n);

  // Catalog
  String topicTitle(String id);
  String topicSubtitle(String id);
  String levelTitle_(Level l);
  String speechRate(SpeechRate r);
  String languageName(String code);

  // Home
  String greeting(DateTime now);

  /// Labels under the numbers: [n] picks the plural form (null stats use the "many" form).
  String dayStreak(int n);
  String wordsToday(int n);
  String get accuracy;
  String get yourProgress;
  String get streakAbout;
  String get wordsTodayAbout;
  String get accuracyAbout;
  String get accuracyEmpty;
  String get continueSection;
  String get topicsSection;
  String get chattyStartsTheChat;
  String get recentConversations;
  String get swipeToDelete;
  String get sayHi;
  String get couldntLoadConversations;
  String get tabHome;
  String get tabWords;
  String get tabSettings;

  // Chat
  String get thinking;
  String get speaking;
  String get chattyIsThinking;
  String get conversationOptions;
  String get changeLevel;
  String get deleteConversation;
  String get deleteConversationTitle;
  String get deleteConversationBody;
  String levelChanged(String level);
  String get couldntStartChat;
  String get couldntOpenChat;
  String get offlineTitle;
  String get offlineBody;
  String get tapToAnswer;
  String get play;
  String get stop;
  String get readAloud;
  String get stopReading;
  String get translate;
  String get hideTranslation;
  String get inEnglishLabel;
  String get notSent;
  String get voiceLabel;
  String get perfect;
  String get explain;
  String get inEnglish;
  String fixes(int n);
  String get whatToSay;
  String get replyPlaceholder;
  String get send;
  String get recordVoice;
  String get fromYourVoice;
  String get editIfNeeded;
  String get micStarting;
  String get listening;
  String get finishing;
  String get startSpeaking;
  String get cancelRecording;
  String get voiceGoesToField;
  String voiceFailure(VoiceFailure f);
  String get micOff;
  String get micSheetTitle;
  String get micSheetBody;
  List<String> get micSteps;
  String get micListensOnly;
  String get openSettings;
  String get typeInstead;
  String get micRestrictedTitle;
  String get micRestrictedBody;
  String get micDeclined;
  String get micReady;
  String get microphone;
  String micStatus(MicAccess a);
  String get milestoneFirst;
  String get milestoneNext;
  String milestoneStats(int messages, int fixes, int minutes);

  // Sheets
  String get explanation;
  String get sayItInEnglish;
  String get useThis;
  String get youWrote;
  String get tryInEnglish;
  String get yourMessageCorrected;
  String whatChanged(int n);
  String rulesIn(String language);
  String get removed;

  /// VoiceOver words for crossed-out / added text in a correction.
  String get srRemoved;
  String get srAdded;
  String get stillUnsure;
  String get askFollowUp;
  String get followUpLimit;
  String get chattyAsked;
  String get ideas;
  String get usefulPhrases;
  String get tapToAdd;
  String get exampleAnswer;
  String get showExample;
  String get tryOwnAnswerFirst;
  String get saveWord;
  String get savedToWords;
  String get couldntLookUp;
  String get fromYourChat;
  String get removeFromWords;

  // Words
  String get words;
  String savedCount(int n);
  String get searchWords;
  String get earlier;
  String get couldntLoadWords;
  String get noSavedWords;
  String get tapWordToSave;
  String nothingFound(String q);
  String get pronounce;

  // Settings
  String get settings;
  String get profile;
  String get name;
  String get appLanguage;
  String get appearance;
  String appearanceName(Appearance a);
  String get learning;
  String get level;
  String get interests;
  String get none;
  String get voice;
  String get autoplay;
  String get speechSpeed;
  String get autoplayOn;
  String get autoplayOff;
  String get data;
  String get resetProgress;
  String get resetProgressHint;
  String get resetTitle;
  String get resetBody;
  String get resetDone;
  String couldntSave(String reason);
  String get about;
  String get aboutChatty;
  String get version;
  String get aboutText;
}

/// Russian plural: 1 исправление, 2 исправления, 5 исправлений.
String _ruPlural(int n, String one, String few, String many) {
  final m10 = n % 10, m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

class _En extends S {
  const _En();
  @override
  String get localeName => 'en';

  @override
  String get continueLabel => 'Continue';
  @override
  String get save => 'Save';
  @override
  String get cancel => 'Cancel';
  @override
  String get delete => 'Delete';
  @override
  String get retry => 'Retry';
  @override
  String get tryAgain => 'Try again';
  @override
  String get done => 'Done';
  @override
  String get gotIt => 'Got it';
  @override
  String get close => 'Close';
  @override
  String get back => 'Back';
  @override
  String get today => 'Today';
  @override
  String get yesterday => 'Yesterday';
  @override
  String get justNow => 'Just now';
  @override
  String minutesAgo(int n) => '$n min ago';
  @override
  String get freeTalk => 'Free talk';
  @override
  String get freeTalkSubtitle => 'Chat with Chatty about anything';

  @override
  String get errOffline => 'You’re offline or the server is unreachable.';
  @override
  String get errTimeout => 'Chatty is taking too long to answer. Please try again.';
  @override
  String get errAi => 'Chatty can’t answer right now. Please try again in a moment.';
  @override
  String get errGeneric => 'Something went wrong. Please try again.';
  @override
  String get cantReachChatty => 'Can’t reach Chatty';

  @override
  String get welcomeTitle => 'Speak English with an AI tutor that corrects you gently';
  @override
  String get welcomeSubtitle => 'Low-pressure practice, 5–10 minutes a day. Every mistake becomes a one-tap lesson.';
  @override
  String get welcomeRule => 'Past Simple — the trip is over';
  @override
  String get getStarted => 'Get started';
  @override
  String get setupTime => 'Takes about a minute to set up';
  @override
  String stepOf(int step, int total) => '$step of $total';
  @override
  String get aboutBubble => 'Nice to meet you! A few quick questions so I can tailor our chats.';
  @override
  String get whatsYourName => 'What should I call you?';
  @override
  String get yourName => 'Your name';
  @override
  String get namePlaceholder => 'e.g. Alibek';
  @override
  String get explanationsIn => 'Explain mistakes in';
  @override
  String get explanationsLanguage => 'Explanations';
  @override
  String get explanationsInHint => 'Rules, translations and word cards will be in this language.';
  @override
  String get levelTitle => 'What’s your English level?';
  @override
  String levelSubtitle(String name) => 'Pick the one that sounds most like you, $name.';
  @override
  String get soundsLike => 'Sounds like: ';
  @override
  String get changeAnytime => 'You can change this anytime.';
  @override
  String get interestsTitle => 'What do you like to talk about?';
  @override
  String get interestsSubtitle => 'Pick at least one. Chatty will bring these up in your conversations.';
  @override
  String firstUp(String topic) => 'First up: $topic. ';
  @override
  String get switchTopicsLater => 'You can switch topics anytime from Home.';
  @override
  String get startFirstConversation => 'Start my first conversation';
  @override
  String get pickAtLeastOne => 'Pick at least one';
  @override
  String selectedCount(int n) => '$n selected';

  static const _topics = {
    'travel': ('Travel', 'Your best trip'),
    'food': ('Food', 'A dish you could eat every day'),
    'movies': ('Movies & TV', 'What you’re watching now'),
    'music': ('Music', 'The song on repeat'),
    'sports': ('Sports', 'How you stay active'),
    'technology': ('Technology', 'An app you can’t live without'),
    'work': ('Work & Career', 'Your dream job'),
    'games': ('Games', 'A game you love'),
    'books': ('Books', 'A book that changed you'),
    'science': ('Science', 'Something that amazes you'),
    'relationships': ('Relationships', 'Friends and family'),
    'daily_life': ('Daily life', 'Your perfect weekend'),
  };
  @override
  String topicTitle(String id) => _topics[id]?.$1 ?? freeTalk;
  @override
  String topicSubtitle(String id) => _topics[id]?.$2 ?? freeTalkSubtitle;
  @override
  String levelTitle_(Level l) => l.title;
  @override
  String speechRate(SpeechRate r) => r.title;
  @override
  String languageName(String code) => code == 'en' ? 'English' : 'Russian';

  @override
  String greeting(DateTime now) {
    final h = now.hour;
    if (h >= 5 && h < 12) return 'Good morning';
    if (h >= 12 && h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  String dayStreak(int n) => 'day streak';
  @override
  String wordsToday(int n) => n == 1 ? 'word today' : 'words today';
  @override
  String get accuracy => 'no mistakes';
  @override
  String get yourProgress => 'Your progress';
  @override
  String get streakAbout =>
      'Days in a row you’ve chatted with Chatty. Send at least one message a day to keep the streak going.';
  @override
  String get wordsTodayAbout =>
      'English words in your messages today. Messages Chatty had to translate for you don’t count.';
  @override
  String get accuracyAbout =>
      'How many of your English messages Chatty didn’t need to correct, across all chats. '
      'Capital letters and punctuation don’t count as mistakes.';
  @override
  String get accuracyEmpty => 'Shows up after your first message in English.';
  @override
  String get continueSection => 'Continue';
  @override
  String get topicsSection => 'Topics';
  @override
  String get chattyStartsTheChat => 'Chatty starts the chat';
  @override
  String get recentConversations => 'Recent conversations';
  @override
  String get swipeToDelete => 'Swipe left on a conversation to delete it.';
  @override
  String get sayHi => 'Say hi to Chatty';
  @override
  String get couldntLoadConversations => 'Couldn’t load your conversations.';
  @override
  String get tabHome => 'Home';
  @override
  String get tabWords => 'Words';
  @override
  String get tabSettings => 'Settings';

  @override
  String get thinking => 'thinking…';
  @override
  String get speaking => 'speaking…';
  @override
  String get chattyIsThinking => 'Chatty is thinking…';
  @override
  String get conversationOptions => 'Conversation options';
  @override
  String get changeLevel => 'Change level';
  @override
  String get deleteConversation => 'Delete conversation';
  @override
  String get deleteConversationTitle => 'Delete this conversation?';
  @override
  String get deleteConversationBody => 'The messages will be gone for good. Your streak and saved words stay.';
  @override
  String levelChanged(String level) => 'Got it — Chatty will talk at $level level from the next reply.';
  @override
  String get couldntStartChat => 'Couldn’t start the chat';
  @override
  String get couldntOpenChat => 'Couldn’t open the chat';
  @override
  String get offlineTitle => 'You’re offline. ';
  @override
  String get offlineBody => 'Your message is saved — tap Retry when you’re back online.';
  @override
  String get tapToAnswer => 'Tap to answer';
  @override
  String get play => 'Play';
  @override
  String get stop => 'Stop';
  @override
  String get readAloud => 'Read aloud';
  @override
  String get stopReading => 'Stop reading aloud';
  @override
  String get translate => 'Translate';
  @override
  String get hideTranslation => 'Hide translation';
  @override
  String get inEnglishLabel => 'IN ENGLISH';
  @override
  String get notSent => 'Not sent';
  @override
  String get voiceLabel => 'Voice';
  @override
  String get perfect => 'Perfect';
  @override
  String get explain => 'Explain';
  @override
  String get inEnglish => 'In English';
  @override
  String fixes(int n) => n == 1 ? '1 fix' : '$n fixes';
  @override
  String get whatToSay => 'What to say?';
  @override
  String get replyPlaceholder => 'Reply in English…';
  @override
  String get send => 'Send';
  @override
  String get recordVoice => 'Record a voice reply';
  @override
  String get fromYourVoice => 'From your voice';
  @override
  String get editIfNeeded => ' · edit if needed';
  @override
  String get micStarting => 'Turning on the microphone…';
  @override
  String get listening => 'Listening…';
  @override
  String get finishing => 'Finishing…';
  @override
  String get startSpeaking => 'Start speaking in English…';
  @override
  String get cancelRecording => 'Cancel recording';
  @override
  String get voiceGoesToField => 'Your words go to the message field — edit before sending';
  @override
  String voiceFailure(VoiceFailure f) => switch (f) {
    VoiceFailure.permission =>
      'Chatty needs the microphone and speech recognition. Turn them on in iOS Settings → Chatty.',
    VoiceFailure.noSpeech => 'I didn’t catch that. Try again a little closer to the mic.',
    VoiceFailure.busy => 'The microphone didn’t start. Tap the mic to try again.',
    VoiceFailure.network => 'Speech recognition is unavailable right now. Check your connection or type instead.',
    VoiceFailure.unavailable => 'Speech recognition isn’t available on this device. You can type instead.',
  };
  @override
  String get micOff => 'Microphone is off';
  @override
  String get micSheetTitle => 'Turn on the microphone';
  @override
  String get micSheetBody =>
      'To answer by voice, Chatty needs the microphone and speech recognition. They’re off for Chatty now, '
      'and only iOS Settings can turn them back on.';
  @override
  List<String> get micSteps => const [
    'Tap “Open Settings”.',
    'Turn on Microphone and Speech Recognition.',
    'Come back to Chatty and tap the mic.',
  ];
  @override
  String get micListensOnly => 'Chatty listens only while you’re recording an answer.';
  @override
  String get openSettings => 'Open Settings';
  @override
  String get typeInstead => 'Type instead';
  @override
  String get micRestrictedTitle => 'Microphone is restricted';
  @override
  String get micRestrictedBody =>
      'Voice input is blocked on this iPhone by Screen Time or a device profile, so Chatty can’t turn it on. '
      'You can still type your answers — corrections work the same way.';
  @override
  String get micDeclined =>
      'No problem, you can type. Want to talk later? Tap the mic and I’ll show how to turn it on.';
  @override
  String get micReady => 'The microphone is on — tap it to talk.';
  @override
  String get microphone => 'Microphone';
  @override
  String micStatus(MicAccess a) => switch (a) {
    MicAccess.granted => 'On',
    MicAccess.notAsked => 'Not set up',
    MicAccess.denied => 'Off',
    MicAccess.restricted => 'Restricted',
  };
  @override
  String get milestoneFirst => 'First conversation — done!';
  @override
  String get milestoneNext => 'Great chat!';
  @override
  String milestoneStats(int messages, int fixes, int minutes) =>
      '$messages ${messages == 1 ? 'message' : 'messages'} · $fixes ${fixes == 1 ? 'fix' : 'fixes'} learned · $minutes min';

  @override
  String get explanation => 'Explanation';
  @override
  String get sayItInEnglish => 'Say it in English';
  @override
  String get useThis => 'Use this';
  @override
  String get youWrote => 'You wrote';
  @override
  String get tryInEnglish => 'Try sending it in English — saying it yourself is how it sticks.';
  @override
  String get yourMessageCorrected => 'Your message, corrected';
  @override
  String whatChanged(int n) => 'What changed · $n';
  @override
  String rulesIn(String language) => 'Rules in $language';
  @override
  String get removed => 'removed';
  @override
  String get srRemoved => 'removed';
  @override
  String get srAdded => 'added';
  @override
  String get stillUnsure => 'Still unsure?';
  @override
  String get askFollowUp => 'Ask a follow-up question…';
  @override
  String get followUpLimit => 'That’s enough questions for this message — let’s keep chatting!';
  @override
  String get chattyAsked => 'Chatty asked: ';
  @override
  String get ideas => 'Ideas';
  @override
  String get usefulPhrases => 'Useful phrases';
  @override
  String get tapToAdd => 'tap to add';
  @override
  String get exampleAnswer => 'Example answer';
  @override
  String get showExample => 'Show an example';
  @override
  String get tryOwnAnswerFirst => 'Try answering on your own first';
  @override
  String get saveWord => 'Save word';
  @override
  String get savedToWords => 'Saved to Words';
  @override
  String get couldntLookUp => 'Couldn’t look up this word.';
  @override
  String get fromYourChat => 'From your chat';
  @override
  String get removeFromWords => 'Remove from Words';

  @override
  String get words => 'Words';
  @override
  String savedCount(int n) => '$n saved';
  @override
  String get searchWords => 'Search words or translations';
  @override
  String get earlier => 'Earlier';
  @override
  String get couldntLoadWords => 'Couldn’t load your words';
  @override
  String get noSavedWords => 'No saved words yet';
  @override
  String get tapWordToSave => 'Tap any word in a chat to save it';
  @override
  String nothingFound(String q) => 'Nothing found for “$q”';
  @override
  String get pronounce => 'Pronounce';

  @override
  String get settings => 'Settings';
  @override
  String get profile => 'Profile';
  @override
  String get name => 'Name';
  @override
  String get appLanguage => 'App language';
  @override
  String get appearance => 'Appearance';
  @override
  String appearanceName(Appearance a) => switch (a) {
    Appearance.system => 'System',
    Appearance.light => 'Light',
    Appearance.dark => 'Dark',
  };
  @override
  String get learning => 'Learning';
  @override
  String get level => 'Level';
  @override
  String get interests => 'Interests';
  @override
  String get none => 'None';
  @override
  String get voice => 'Voice';
  @override
  String get autoplay => 'Auto-play replies';
  @override
  String get speechSpeed => 'Speech speed';
  @override
  String get autoplayOn => 'Chatty reads each reply aloud as soon as it arrives.';
  @override
  String get autoplayOff => 'Tap Play under a reply to hear it.';
  @override
  String get data => 'Data';
  @override
  String get resetProgress => 'Reset progress';
  @override
  String get resetProgressHint => 'Deletes conversations, saved words and your streak.';
  @override
  String get resetTitle => 'Reset all progress?';
  @override
  String get resetBody =>
      'This deletes your conversations, saved words and streak. Your name and level stay. This can’t be undone.';
  @override
  String get resetDone => 'Progress reset. Fresh start!';
  @override
  String couldntSave(String reason) => 'Couldn’t save: $reason';
  @override
  String get about => 'About';
  @override
  String get aboutChatty => 'About Chatty';
  @override
  String get version => 'Version 1.0';
  @override
  String get aboutText => 'Practice English by chatting with Chatty, your AI tutor. Test assignment build.';
}

class _Ru extends S {
  @override
  Map<String, String> get _tagNames => const {
    // Edit categories
    'tense': 'Время', 'tenses': 'Время', 'articles': 'Артикли', 'article': 'Артикли',
    'prepositions': 'Предлоги', 'preposition': 'Предлоги', 'spelling': 'Орфография',
    'agreement': 'Согласование', 'subject-verb agreement': 'Согласование',
    'word order': 'Порядок слов', 'word choice': 'Выбор слова', 'vocabulary': 'Лексика',
    'nouns': 'Существительные', 'plural': 'Множ. число', 'plurals': 'Множ. число',
    'verbs': 'Глаголы', 'verb form': 'Форма глагола', 'infinitive': 'Инфинитив',
    '-ed / -ing': '-ed / -ing', 'pronouns': 'Местоимения', 'grammar': 'Грамматика',
    'punctuation': 'Пунктуация', 'missing word': 'Пропущено слово', 'extra word': 'Лишнее слово',
    'adjectives': 'Прилагательные', 'adverbs': 'Наречия', 'comparatives': 'Сравнение',
    'modal verbs': 'Модальные глаголы', 'conditionals': 'Условные предложения',
    'questions': 'Вопросы', 'negation': 'Отрицание', 'possessives': 'Притяжательные',
    'collocation': 'Сочетаемость', 'other': 'Другое',
    // Parts of speech
    'noun': 'существительное', 'verb': 'глагол', 'adjective': 'прилагательное', 'adverb': 'наречие',
    'pronoun': 'местоимение', 'conjunction': 'союз', 'interjection': 'междометие',
    'determiner': 'определитель', 'phrase': 'выражение', 'phrasal verb': 'фразовый глагол',
    'idiom': 'идиома', 'numeral': 'числительное', 'number': 'числительное',
  };
  const _Ru();
  @override
  String get localeName => 'ru';

  @override
  String get continueLabel => 'Продолжить';
  @override
  String get save => 'Сохранить';
  @override
  String get cancel => 'Отмена';
  @override
  String get delete => 'Удалить';
  @override
  String get retry => 'Повторить';
  @override
  String get tryAgain => 'Попробовать снова';
  @override
  String get done => 'Готово';
  @override
  String get gotIt => 'Понятно';
  @override
  String get close => 'Закрыть';
  @override
  String get back => 'Назад';
  @override
  String get today => 'Сегодня';
  @override
  String get yesterday => 'Вчера';
  @override
  String get justNow => 'Только что';
  @override
  String minutesAgo(int n) => '$n мин назад';
  @override
  String get freeTalk => 'Свободный разговор';
  @override
  String get freeTalkSubtitle => 'Болтайте с Chatty о чём угодно';

  @override
  String get errOffline => 'Нет интернета или сервер недоступен.';
  @override
  String get errTimeout => 'Chatty отвечает слишком долго. Попробуйте ещё раз.';
  @override
  String get errAi => 'Chatty сейчас не может ответить. Попробуйте через минуту.';
  @override
  String get errGeneric => 'Что-то пошло не так. Попробуйте ещё раз.';
  @override
  String get cantReachChatty => 'Chatty недоступна';

  @override
  String get welcomeTitle => 'Говорите по‑английски, а Chatty мягко поправит';
  @override
  String get welcomeSubtitle => 'Практика без стресса, 5–10 минут в день. Каждая ошибка — урок в одно касание.';
  @override
  String get welcomeRule => 'Past Simple — поездка уже в прошлом';
  @override
  String get getStarted => 'Начать';
  @override
  String get setupTime => 'Настройка займёт около минуты';
  @override
  String stepOf(int step, int total) => '$step из $total';
  @override
  String get aboutBubble => 'Приятно познакомиться! Пара вопросов — и я подстрою наши разговоры под вас.';
  @override
  String get whatsYourName => 'Как вас зовут?';
  @override
  String get yourName => 'Ваше имя';
  @override
  String get namePlaceholder => 'например, Алибек';
  @override
  String get explanationsIn => 'Объяснять ошибки на';
  @override
  String get explanationsLanguage => 'Язык объяснений';
  @override
  String get explanationsInHint => 'На этом языке будут правила, переводы и карточки слов.';
  @override
  String get levelTitle => 'Какой у вас уровень английского?';
  @override
  String levelSubtitle(String name) => '$name, выберите вариант, который больше похож на вашу речь.';
  @override
  String get soundsLike => 'Звучит так: ';
  @override
  String get changeAnytime => 'Уровень можно поменять в любой момент.';
  @override
  String get interestsTitle => 'О чём вам интересно говорить?';
  @override
  String get interestsSubtitle => 'Выберите хотя бы одну тему — Chatty будет поднимать их в разговорах.';
  @override
  String firstUp(String topic) => 'Начнём с темы «$topic». ';
  @override
  String get switchTopicsLater => 'Сменить тему можно на главном экране.';
  @override
  String get startFirstConversation => 'Начать первый разговор';
  @override
  String get pickAtLeastOne => 'Выберите хотя бы одну';
  @override
  String selectedCount(int n) => 'Выбрано: $n';

  static const _topics = {
    'travel': ('Путешествия', 'Ваша лучшая поездка'),
    'food': ('Еда', 'Блюдо, которое можно есть каждый день'),
    'movies': ('Кино и сериалы', 'Что вы сейчас смотрите'),
    'music': ('Музыка', 'Песня, которая не надоедает'),
    'sports': ('Спорт', 'Как вы поддерживаете форму'),
    'technology': ('Технологии', 'Приложение, без которого никак'),
    'work': ('Работа и карьера', 'Работа мечты'),
    'games': ('Игры', 'Любимая игра'),
    'books': ('Книги', 'Книга, которая вас изменила'),
    'science': ('Наука', 'То, что вас удивляет'),
    'relationships': ('Отношения', 'Друзья и семья'),
    'daily_life': ('Повседневность', 'Идеальные выходные'),
  };
  @override
  String topicTitle(String id) => _topics[id]?.$1 ?? freeTalk;
  @override
  String topicSubtitle(String id) => _topics[id]?.$2 ?? freeTalkSubtitle;
  @override
  String levelTitle_(Level l) => switch (l) {
    Level.beginner => 'Начальный',
    Level.intermediate => 'Средний',
    Level.upperIntermediate => 'Выше среднего',
    Level.advanced => 'Продвинутый',
  };
  @override
  String speechRate(SpeechRate r) => switch (r) {
    SpeechRate.slow => 'Медленно',
    SpeechRate.normal => 'Обычно',
    SpeechRate.fast => 'Быстро',
  };
  @override
  String languageName(String code) => code == 'en' ? 'Английский' : 'Русский';

  @override
  String greeting(DateTime now) {
    final h = now.hour;
    if (h >= 5 && h < 12) return 'Доброе утро';
    if (h >= 12 && h < 18) return 'Добрый день';
    return 'Добрый вечер';
  }

  @override
  String dayStreak(int n) => '${_ruPlural(n, 'день', 'дня', 'дней')} подряд';
  @override
  String wordsToday(int n) => '${_ruPlural(n, 'слово', 'слова', 'слов')} сегодня';
  @override
  String get accuracy => 'без ошибок';
  @override
  String get yourProgress => 'Ваш прогресс';
  @override
  String get streakAbout =>
      'Столько дней подряд вы общаетесь с Chatty. Отправляйте хотя бы одно сообщение в день, чтобы серия не прервалась.';
  @override
  String get wordsTodayAbout =>
      'Английские слова в ваших сообщениях за сегодня. Сообщения, которые Chatty пришлось перевести, не считаются.';
  @override
  String get accuracyAbout =>
      'Какая доля ваших сообщений на английском обошлась без исправлений — по всем разговорам. '
      'Заглавные буквы и знаки препинания ошибками не считаются.';
  @override
  String get accuracyEmpty => 'Появится после первого сообщения на английском.';
  @override
  String get continueSection => 'Продолжить';
  @override
  String get topicsSection => 'Темы';
  @override
  String get chattyStartsTheChat => 'Chatty начнёт первой';
  @override
  String get recentConversations => 'Недавние разговоры';
  @override
  String get swipeToDelete => 'Смахните разговор влево, чтобы удалить его.';
  @override
  String get sayHi => 'Поздоровайтесь с Chatty';
  @override
  String get couldntLoadConversations => 'Не удалось загрузить разговоры.';
  @override
  String get tabHome => 'Главная';
  @override
  String get tabWords => 'Слова';
  @override
  String get tabSettings => 'Настройки';

  @override
  String get thinking => 'думает…';
  @override
  String get speaking => 'говорит…';
  @override
  String get chattyIsThinking => 'Chatty думает…';
  @override
  String get conversationOptions => 'Действия с разговором';
  @override
  String get changeLevel => 'Сменить уровень';
  @override
  String get deleteConversation => 'Удалить разговор';
  @override
  String get deleteConversationTitle => 'Удалить этот разговор?';
  @override
  String get deleteConversationBody => 'Сообщения удалятся навсегда. Серия дней и сохранённые слова останутся.';
  @override
  String levelChanged(String level) => 'Готово — со следующего ответа Chatty будет говорить на уровне «$level».';
  @override
  String get couldntStartChat => 'Не удалось начать разговор';
  @override
  String get couldntOpenChat => 'Не удалось открыть разговор';
  @override
  String get offlineTitle => 'Нет сети. ';
  @override
  String get offlineBody => 'Сообщение сохранено — нажмите «Повторить», когда интернет вернётся.';
  @override
  String get tapToAnswer => 'Нажмите, чтобы ответить';
  @override
  String get play => 'Слушать';
  @override
  String get stop => 'Стоп';
  @override
  String get readAloud => 'Прочитать вслух';
  @override
  String get stopReading => 'Остановить чтение';
  @override
  String get translate => 'Перевод';
  @override
  String get hideTranslation => 'Скрыть перевод';
  @override
  String get inEnglishLabel => 'ПО-АНГЛИЙСКИ';
  @override
  String get notSent => 'Не отправлено';
  @override
  String get voiceLabel => 'Голос';
  @override
  String get perfect => 'Без ошибок';
  @override
  String get explain => 'Разбор';
  @override
  String get inEnglish => 'По-английски';
  @override
  String fixes(int n) => '$n ${_ruPlural(n, 'исправление', 'исправления', 'исправлений')}';
  @override
  String get whatToSay => 'Что ответить?';
  @override
  String get replyPlaceholder => 'Ответьте по-английски…';
  @override
  String get send => 'Отправить';
  @override
  String get recordVoice => 'Записать голосовой ответ';
  @override
  String get fromYourVoice => 'Из голоса';
  @override
  String get editIfNeeded => ' · можно поправить';
  @override
  String get micStarting => 'Включаю микрофон…';
  @override
  String get listening => 'Слушаю…';
  @override
  String get finishing => 'Заканчиваю…';
  @override
  String get startSpeaking => 'Говорите по-английски…';
  @override
  String get cancelRecording => 'Отменить запись';
  @override
  String get voiceGoesToField => 'Текст попадёт в поле ввода — его можно поправить перед отправкой';
  @override
  String voiceFailure(VoiceFailure f) => switch (f) {
    VoiceFailure.permission =>
      'Chatty нужен доступ к микрофону и распознаванию речи. Включите их в Настройках iOS → Chatty.',
    VoiceFailure.noSpeech => 'Не расслышала. Попробуйте ещё раз, чуть ближе к микрофону.',
    VoiceFailure.busy => 'Микрофон не включился. Нажмите на микрофон ещё раз.',
    VoiceFailure.network => 'Распознавание речи сейчас недоступно. Проверьте интернет или напишите текстом.',
    VoiceFailure.unavailable => 'На этом устройстве распознавание речи недоступно. Можно писать текстом.',
  };
  @override
  String get micOff => 'Микрофон выключен';
  @override
  String get micSheetTitle => 'Включите микрофон';
  @override
  String get micSheetBody =>
      'Чтобы отвечать голосом, Chatty нужен доступ к микрофону и распознаванию речи. Сейчас он выключен, '
      'и включить его можно только в Настройках iOS.';
  @override
  List<String> get micSteps => const [
    'Нажмите «Открыть Настройки».',
    'Включите «Микрофон» и «Распознавание речи».',
    'Вернитесь в Chatty и нажмите на микрофон.',
  ];
  @override
  String get micListensOnly => 'Chatty слушает только пока вы записываете ответ.';
  @override
  String get openSettings => 'Открыть Настройки';
  @override
  String get typeInstead => 'Писать текстом';
  @override
  String get micRestrictedTitle => 'Микрофон ограничен';
  @override
  String get micRestrictedBody =>
      'Голосовой ввод на этом iPhone запрещён Экранным временем или профилем устройства, поэтому Chatty не может '
      'его включить. Отвечать можно текстом — исправления работают так же.';
  @override
  String get micDeclined =>
      'Хорошо, можно писать текстом. Захотите говорить — нажмите на микрофон, и я подскажу, как его включить.';
  @override
  String get micReady => 'Микрофон включён — нажмите, чтобы говорить.';
  @override
  String get microphone => 'Микрофон';
  @override
  String micStatus(MicAccess a) => switch (a) {
    MicAccess.granted => 'Включён',
    MicAccess.notAsked => 'Не настроен',
    MicAccess.denied => 'Выключен',
    MicAccess.restricted => 'Ограничен',
  };
  @override
  String get milestoneFirst => 'Первый разговор — готово!';
  @override
  String get milestoneNext => 'Отличный разговор!';
  @override
  String milestoneStats(int messages, int fixes, int minutes) =>
      '$messages ${_ruPlural(messages, 'сообщение', 'сообщения', 'сообщений')} · '
      '$fixes ${_ruPlural(fixes, 'исправление', 'исправления', 'исправлений')} · $minutes мин';

  @override
  String get explanation => 'Разбор';
  @override
  String get sayItInEnglish => 'Как сказать по-английски';
  @override
  String get useThis => 'Вставить';
  @override
  String get youWrote => 'Вы написали';
  @override
  String get tryInEnglish => 'Отправьте это по-английски — так фраза лучше запомнится.';
  @override
  String get yourMessageCorrected => 'Ваше сообщение с исправлениями';
  @override
  String whatChanged(int n) => 'Что исправлено · $n';
  @override
  String rulesIn(String language) => 'Правила: ${language.toLowerCase()}';
  @override
  String get removed => 'убрать';
  @override
  String get srRemoved => 'зачёркнуто';
  @override
  String get srAdded => 'добавлено';
  @override
  String get stillUnsure => 'Остались вопросы?';
  @override
  String get askFollowUp => 'Задайте уточняющий вопрос…';
  @override
  String get followUpLimit => 'На это сообщение вопросов достаточно — давайте продолжим разговор!';
  @override
  String get chattyAsked => 'Chatty спросила: ';
  @override
  String get ideas => 'Идеи';
  @override
  String get usefulPhrases => 'Полезные фразы';
  @override
  String get tapToAdd => 'нажмите, чтобы вставить';
  @override
  String get exampleAnswer => 'Пример ответа';
  @override
  String get showExample => 'Показать пример';
  @override
  String get tryOwnAnswerFirst => 'Сначала попробуйте ответить сами';
  @override
  String get saveWord => 'Сохранить слово';
  @override
  String get savedToWords => 'Сохранено в «Слова»';
  @override
  String get couldntLookUp => 'Не удалось найти это слово.';
  @override
  String get fromYourChat => 'Из вашего разговора';
  @override
  String get removeFromWords => 'Удалить из «Слов»';

  @override
  String get words => 'Слова';
  @override
  String savedCount(int n) => '$n ${_ruPlural(n, 'слово', 'слова', 'слов')}';
  @override
  String get searchWords => 'Поиск по словам и переводам';
  @override
  String get earlier => 'Раньше';
  @override
  String get couldntLoadWords => 'Не удалось загрузить слова';
  @override
  String get noSavedWords => 'Пока нет сохранённых слов';
  @override
  String get tapWordToSave => 'Нажмите на любое слово в разговоре, чтобы сохранить его';
  @override
  String nothingFound(String q) => 'По запросу «$q» ничего не нашлось';
  @override
  String get pronounce => 'Произнести';

  @override
  String get settings => 'Настройки';
  @override
  String get profile => 'Профиль';
  @override
  String get name => 'Имя';
  @override
  String get appLanguage => 'Язык приложения';
  @override
  String get appearance => 'Оформление';
  @override
  String appearanceName(Appearance a) => switch (a) {
    Appearance.system => 'Как в системе',
    Appearance.light => 'Светлое',
    Appearance.dark => 'Тёмное',
  };
  @override
  String get learning => 'Обучение';
  @override
  String get level => 'Уровень';
  @override
  String get interests => 'Интересы';
  @override
  String get none => 'Нет';
  @override
  String get voice => 'Голос';
  @override
  String get autoplay => 'Озвучивать ответы';
  @override
  String get speechSpeed => 'Скорость речи';
  @override
  String get autoplayOn => 'Chatty читает каждый ответ вслух, как только он приходит.';
  @override
  String get autoplayOff => 'Чтобы послушать ответ, нажмите «Слушать» под ним.';
  @override
  String get data => 'Данные';
  @override
  String get resetProgress => 'Сбросить прогресс';
  @override
  String get resetProgressHint => 'Удалит разговоры, сохранённые слова и серию дней.';
  @override
  String get resetTitle => 'Сбросить весь прогресс?';
  @override
  String get resetBody =>
      'Разговоры, сохранённые слова и серия дней удалятся. Имя и уровень останутся. Отменить это нельзя.';
  @override
  String get resetDone => 'Прогресс сброшен. Начинаем с чистого листа!';
  @override
  String couldntSave(String reason) => 'Не удалось сохранить: $reason';
  @override
  String get about => 'О приложении';
  @override
  String get aboutChatty => 'О Chatty';
  @override
  String get version => 'Версия 1.0';
  @override
  String get aboutText =>
      'Практикуйте английский в разговоре с Chatty — вашим ИИ-тьютором. Сборка для тестового задания.';
}

/// Gives the widget tree the strings for the current language.
class L10n extends InheritedWidget {
  const L10n({super.key, required this.strings, required super.child});
  final S strings;

  @override
  bool updateShouldNotify(L10n old) => old.strings.localeName != strings.localeName;
}

extension L10nContext on BuildContext {
  S get s => dependOnInheritedWidgetOfExactType<L10n>()?.strings ?? const _En();
}
