import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/conversation_model.dart';
import '../models/conversation_message_model.dart';
import '../utils/constants.dart';
import 'storage_service.dart';

class ChatService {
  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

  Future<Map<String, String>> _authHeaders() async {
    final token = await StorageService.getToken();
    return {
      ..._headers,
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<List<ConversationModel>> getConversations() async {
    try {
      final headers = await _authHeaders();
      final response = await http.get(
        Uri.parse(ApiConstants.chatConversationsUrl),
        headers: headers,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['data'] as List? ?? data;
        return (list as List).map((e) => ConversationModel.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {
      // Internet yo'q — bo'sh ro'yxat
    }
    return [];
  }

  Future<({bool success, ConversationModel? conversation})> createConversation(int userId) async {
    final headers = await _authHeaders();
    final response = await http.post(
      Uri.parse(ApiConstants.chatConversationsUrl),
      headers: headers,
      body: jsonEncode({'user_id': userId}),
    );

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      final conv = data['conversation'] as Map<String, dynamic>?;
      return (success: true, conversation: conv != null ? ConversationModel.fromJson(conv) : null);
    }
    return (success: false, conversation: null);
  }

  /// Xabarlar — eng yangisi birinchi. Xatolikda null (bo'sh ro'yxatdan farqlash uchun).
  Future<List<ConversationMessageModel>?> getMessages(int conversationId, {int page = 1, int perPage = 30}) async {
    try {
      final headers = await _authHeaders();
      final uri = Uri.parse(ApiConstants.chatConversationMessages(conversationId))
          .replace(queryParameters: {'page': page.toString(), 'per_page': perPage.toString()});
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['data'] as List? ?? [];
        return list.map((e) => ConversationMessageModel.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {}
    return null;
  }

  Future<({bool success, ConversationMessageModel? message})> sendText(
    int conversationId,
    String message, {
    int? elonId,
  }) async {
    final headers = await _authHeaders();
    final response = await http.post(
      Uri.parse(ApiConstants.chatConversationMessages(conversationId)),
      headers: headers,
      body: jsonEncode({'body': message, if (elonId != null) 'elon_id': elonId}),
    );

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      final msg = data['data'] as Map<String, dynamic>?;
      return (success: true, message: msg != null ? ConversationMessageModel.fromJson(msg) : null);
    }
    return (success: false, message: null);
  }

  Future<({bool success, ConversationMessageModel? message})> sendImage(
    int conversationId,
    String filePath, {
    int? elonId,
  }) async {
    final token = await StorageService.getToken();
    if (token == null) return (success: false, message: null);

    final request = http.MultipartRequest(
      'POST',
      Uri.parse(ApiConstants.chatConversationMessages(conversationId)),
    );
    request.headers['Authorization'] = 'Bearer $token';
    request.headers['Accept'] = 'application/json';
    request.files.add(await http.MultipartFile.fromPath('image', filePath));
    if (elonId != null) request.fields['elon_id'] = elonId.toString();

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      final msg = data['data'] as Map<String, dynamic>?;
      return (success: true, message: msg != null ? ConversationMessageModel.fromJson(msg) : null);
    }
    return (success: false, message: null);
  }

  Future<({bool success, ConversationMessageModel? message})> sendVoice(
    int conversationId,
    String filePath, {
    int? elonId,
  }) async {
    final token = await StorageService.getToken();
    if (token == null) return (success: false, message: null);

    final request = http.MultipartRequest(
      'POST',
      Uri.parse(ApiConstants.chatConversationMessages(conversationId)),
    );
    request.headers['Authorization'] = 'Bearer $token';
    request.headers['Accept'] = 'application/json';
    request.files.add(await http.MultipartFile.fromPath('voice', filePath));
    if (elonId != null) request.fields['elon_id'] = elonId.toString();

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      final msg = data['data'] as Map<String, dynamic>?;
      return (success: true, message: msg != null ? ConversationMessageModel.fromJson(msg) : null);
    }
    return (success: false, message: null);
  }

  /// Barcha suhbatlardagi o'qilmagan xabarlar soni (AppBar belgisi uchun).
  Future<int> getUnreadTotal() async {
    final list = await getConversations();
    return list.fold<int>(0, (sum, c) => sum + c.unreadCount);
  }

  Future<List<ChatUserModel>> searchUsers(String query) async {
    final headers = await _authHeaders();
    final uri = Uri.parse(ApiConstants.chatUsersUrl).replace(queryParameters: {'q': query});
    final response = await http.get(uri, headers: headers);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final list = data['data'] as List? ?? [];
      return list.map((e) => ChatUserModel.fromJson(e as Map<String, dynamic>)).toList();
    }
    return [];
  }
}
