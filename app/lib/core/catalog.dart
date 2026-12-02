import 'package:flutter/cupertino.dart';

/// Static catalog shared with the backend (same ids as `GET /v1/topics`).
class Topic {
  const Topic(this.id, this.title, this.subtitle, this.icon);
  final String id, title, subtitle;
  final IconData icon;
}

const topics = <Topic>[
  Topic('travel', 'Travel', 'Your best trip', CupertinoIcons.airplane),
  Topic('food', 'Food', 'A dish you could eat every day', CupertinoIcons.flame),
  Topic('movies', 'Movies & TV', 'What you’re watching now', CupertinoIcons.tv),
  Topic('music', 'Music', 'The song on repeat', CupertinoIcons.music_note_2),
  Topic('sports', 'Sports', 'How you stay active', CupertinoIcons.sportscourt),
  Topic('technology', 'Technology', 'An app you can’t live without', CupertinoIcons.device_laptop),
  Topic('work', 'Work & Career', 'Your dream job', CupertinoIcons.briefcase),
  Topic('games', 'Games', 'A game you love', CupertinoIcons.game_controller),
  Topic('books', 'Books', 'A book that changed you', CupertinoIcons.book),
  Topic('science', 'Science', 'Something that amazes you', CupertinoIcons.lab_flask),
  Topic('relationships', 'Relationships', 'Friends and family', CupertinoIcons.person_2),
  Topic('daily_life', 'Daily life', 'Your perfect weekend', CupertinoIcons.sun_max),
];

const freeTalk = Topic('free', 'Free talk', 'Chat with Chatty about anything', CupertinoIcons.chat_bubble_2);

Topic topicById(String? id) => topics.firstWhere((t) => t.id == id, orElse: () => freeTalk);

class Language {
  const Language(this.code, this.name, this.nativeName);
  final String code, name, nativeName;
}

/// The three most common choices are shown first in onboarding; the rest live under "More languages".
const featuredLanguages = <Language>[
  Language('ru', 'Russian', 'Русский'),
  Language('kk', 'Kazakh', 'Қазақша'),
  Language('uk', 'Ukrainian', 'Українська'),
];

const moreLanguages = <Language>[
  Language('uz', 'Uzbek', 'Oʻzbekcha'),
  Language('ky', 'Kyrgyz', 'Кыргызча'),
  Language('be', 'Belarusian', 'Беларуская'),
  Language('az', 'Azerbaijani', 'Azərbaycanca'),
  Language('hy', 'Armenian', 'Հայերեն'),
  Language('ka', 'Georgian', 'ქართული'),
  Language('tr', 'Turkish', 'Türkçe'),
  Language('de', 'German', 'Deutsch'),
  Language('es', 'Spanish', 'Español'),
  Language('fr', 'French', 'Français'),
  Language('it', 'Italian', 'Italiano'),
  Language('pt', 'Portuguese', 'Português'),
  Language('pl', 'Polish', 'Polski'),
  Language('ar', 'Arabic', 'العربية'),
  Language('zh', 'Chinese', '中文'),
  Language('ja', 'Japanese', '日本語'),
  Language('ko', 'Korean', '한국어'),
];

Language languageByCode(String code) =>
    [...featuredLanguages, ...moreLanguages].firstWhere((l) => l.code == code, orElse: () => featuredLanguages.first);
