import 'package:dio/dio.dart';

import 'models.dart';

/// Base URL of the backend. The iOS simulator reaches the host machine at localhost;
/// for a real device run with `--dart-define=API_URL=http://<your-mac-ip>:8000`.
const apiBaseUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8000');

enum ApiErrorKind { offline, timeout, ai, other }

/// An API failure. The UI turns [kind] into a message in the interface language (see `S.error`);
/// [message] is the server's own English text, kept for logs.
class ApiException implements Exception {
  const ApiException(this.message, {this.kind = ApiErrorKind.other, this.code, this.status});
  final String message;
  final ApiErrorKind kind;
  final String? code;
  final int? status;

  bool get isOffline => kind == ApiErrorKind.offline;

  bool get isNotFound => status == 404;

  @override
  String toString() => message;
}

class ChattyApi {
  ChattyApi({required String deviceId, required String timezone})
    : _dio = Dio(
        BaseOptions(
          baseUrl: apiBaseUrl,
          connectTimeout: const Duration(seconds: 8),
          // A reply (correction + answer + hint) can take the server up to ~90 s: a 45 s model timeout
          // plus one retry. Giving up sooner would make Retry pay for a second model call.
          receiveTimeout: const Duration(seconds: 100),
          headers: {'X-Device-Id': deviceId, 'X-Timezone': timezone},
        ),
      );

  final Dio _dio;

  Future<T> _call<T>(Future<Response<dynamic>> Function() request, T Function(dynamic data) parse) async {
    try {
      final res = await request();
      return parse(res.data);
    } on DioException catch (e) {
      throw _map(e);
    } on ApiException {
      rethrow;
    } catch (e) {
      // Not our JSON: a captive-portal page, a proxy error, a field of an unexpected type.
      // Surface it as an ordinary failure so screens show an error instead of spinning forever.
      throw ApiException('Unexpected response: $e');
    }
  }

  ApiException _map(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
        return const ApiException('offline', kind: ApiErrorKind.offline);
      case DioExceptionType.receiveTimeout:
        return const ApiException('timeout', kind: ApiErrorKind.timeout);
      default:
        break;
    }
    final status = e.response?.statusCode;
    final data = e.response?.data;
    final err = data is Map ? data['error'] : null;
    final code = err is Map ? err['code'] as String? : null;
    if (code == 'ai_unavailable') {
      return ApiException('ai unavailable', kind: ApiErrorKind.ai, code: code, status: status);
    }
    final message = err is Map ? (err['message'] as String?) : null;
    return ApiException(message ?? 'Something went wrong. Please try again.', code: code, status: status);
  }

  // --- Profile ---

  /// Returns null when this device hasn't finished onboarding yet.
  Future<User?> getMe() async {
    try {
      return await _call(() => _dio.get('/v1/me'), (d) => User.fromJson(d as Map<String, dynamic>));
    } on ApiException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }

  Future<User> putMe(Map<String, dynamic> body) =>
      _call(() => _dio.put('/v1/me', data: body), (d) => User.fromJson(d as Map<String, dynamic>));

  Future<void> resetProgress() => _call(() => _dio.delete('/v1/me/progress'), (_) {});

  Future<Stats> getStats() => _call(() => _dio.get('/v1/stats'), (d) => Stats.fromJson(d as Map<String, dynamic>));

  // --- Conversations ---

  Future<List<Conversation>> getConversations() => _call(
    () => _dio.get('/v1/conversations'),
    (d) => (d as List).map((e) => Conversation.fromJson(e as Map<String, dynamic>)).toList(),
  );

  Future<({Conversation conversation, List<Message> messages})> createConversation(String? topicId) =>
      _call(() => _dio.post('/v1/conversations', data: {'topic_id': topicId}), _thread);

  Future<({Conversation conversation, List<Message> messages})> getConversation(String id) =>
      _call(() => _dio.get('/v1/conversations/$id'), _thread);

  Future<void> deleteConversation(String id) => _call(() => _dio.delete('/v1/conversations/$id'), (_) {});

  Future<({Message user, Message tutor})> sendMessage(
    String conversationId, {
    required String text,
    required String clientId,
    required String input,
  }) => _call(
    () => _dio.post(
      '/v1/conversations/$conversationId/messages',
      data: {'text': text, 'client_id': clientId, 'input': input},
    ),
    (d) {
      final m = d as Map<String, dynamic>;
      return (
        user: Message.fromJson(m['user_message'] as Map<String, dynamic>),
        tutor: Message.fromJson(m['tutor_message'] as Map<String, dynamic>),
      );
    },
  );

  /// Asks Chatty about the corrections in a user message. The Q&A is stored on the message.
  Future<FollowUp> askFollowUp(String messageId, String question) => _call(
    () => _dio.post('/v1/messages/$messageId/follow-ups', data: {'question': question}),
    (d) => FollowUp.fromJson(d as Map<String, dynamic>),
  );

  ({Conversation conversation, List<Message> messages}) _thread(dynamic d) {
    final m = d as Map<String, dynamic>;
    return (
      conversation: Conversation.fromJson(m['conversation'] as Map<String, dynamic>),
      messages: ((m['messages'] as List?) ?? const []).map((e) => Message.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  // --- Words ---

  Future<WordCard> lookupWord(String word, String context) => _call(
    () => _dio.post('/v1/words/lookup', data: {'word': word, 'context': context}),
    (d) => WordCard.fromJson(d as Map<String, dynamic>),
  );

  Future<List<SavedWord>> getWords() => _call(
    () => _dio.get('/v1/words'),
    (d) => (d as List).map((e) => SavedWord.fromJson(e as Map<String, dynamic>)).toList(),
  );

  Future<SavedWord> saveWord(WordCard card, String context) => _call(
    () => _dio.post('/v1/words', data: {...card.toJson(), 'context': context}),
    (d) => SavedWord.fromJson(d as Map<String, dynamic>),
  );

  Future<void> deleteWord(String id) => _call(() => _dio.delete('/v1/words/$id'), (_) {});
}
