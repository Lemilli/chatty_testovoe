import 'package:dio/dio.dart';

import 'models.dart';

/// Base URL of the backend. The iOS simulator reaches the host machine at localhost;
/// for a real device run with `--dart-define=API_URL=http://<your-mac-ip>:8000`.
const apiBaseUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8000');

/// A user-facing error. [isOffline] means the request never reached the server.
class ApiException implements Exception {
  const ApiException(this.message, {this.code, this.status, this.isOffline = false});
  final String message;
  final String? code;
  final int? status;
  final bool isOffline;

  bool get isNotFound => status == 404;

  @override
  String toString() => message;
}

class ChattyApi {
  ChattyApi({required String deviceId, required String timezone})
      : _dio = Dio(BaseOptions(
          baseUrl: apiBaseUrl,
          connectTimeout: const Duration(seconds: 8),
          // Generating a reply (correction + answer + hint) can take a while on a slow network.
          receiveTimeout: const Duration(seconds: 60),
          headers: {'X-Device-Id': deviceId, 'X-Timezone': timezone},
        ));

  final Dio _dio;

  Future<T> _call<T>(Future<Response<dynamic>> Function() request, T Function(dynamic data) parse) async {
    try {
      final res = await request();
      return parse(res.data);
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  ApiException _map(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
        return const ApiException('You’re offline or the server is unreachable.', isOffline: true);
      case DioExceptionType.receiveTimeout:
        return const ApiException('Chatty is taking too long to answer. Please try again.');
      default:
        break;
    }
    final status = e.response?.statusCode;
    final data = e.response?.data;
    final err = data is Map ? data['error'] : null;
    final code = err is Map ? err['code'] as String? : null;
    if (code == 'ai_unavailable') {
      return ApiException('Chatty can’t answer right now. Please try again in a moment.', code: code, status: status);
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

  Future<Stats> getStats() =>
      _call(() => _dio.get('/v1/stats'), (d) => Stats.fromJson(d as Map<String, dynamic>));

  // --- Conversations ---

  Future<List<Conversation>> getConversations() => _call(
        () => _dio.get('/v1/conversations'),
        (d) => (d as List).map((e) => Conversation.fromJson(e as Map<String, dynamic>)).toList(),
      );

  Future<({Conversation conversation, List<Message> messages})> createConversation(String? topicId) => _call(
        () => _dio.post('/v1/conversations', data: {'topic_id': topicId}),
        _thread,
      );

  Future<({Conversation conversation, List<Message> messages})> getConversation(String id) =>
      _call(() => _dio.get('/v1/conversations/$id'), _thread);

  Future<void> deleteConversation(String id) => _call(() => _dio.delete('/v1/conversations/$id'), (_) {});

  Future<({Message user, Message tutor})> sendMessage(
    String conversationId, {
    required String text,
    required String clientId,
    required String input,
  }) =>
      _call(
        () => _dio.post('/v1/conversations/$conversationId/messages',
            data: {'text': text, 'client_id': clientId, 'input': input}),
        (d) {
          final m = d as Map<String, dynamic>;
          return (
            user: Message.fromJson(m['user_message'] as Map<String, dynamic>),
            tutor: Message.fromJson(m['tutor_message'] as Map<String, dynamic>),
          );
        },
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
