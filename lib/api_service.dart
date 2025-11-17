import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl = "http://10.0.2.2:8000";
  static const int maxRetries = 2;
  static const Duration requestTimeout = Duration(seconds: 45);

  // ✅ Send chat query with history - OPTIMIZED with retry logic
  static Future<String> sendQuery(
      String message,
      List<Map<String, dynamic>> chatHistory,
      String sessionId,
      ) async {
    int retryCount = 0;

    while (retryCount <= maxRetries) {
      try {
        final url = Uri.parse("$baseUrl/chat");

        final response = await http
            .post(
          url,
          headers: {"Content-Type": "application/json"},
          body: jsonEncode({
            "message": message,
            "chat_history": chatHistory,
            "session_id": sessionId,
          }),
        )
            .timeout(
          requestTimeout,
          onTimeout: () {
            throw TimeoutException(
              'Request timed out after ${requestTimeout.inSeconds} seconds',
            );
          },
        );

        if (response.statusCode == 200) {
          try {
            final data = jsonDecode(response.body);
            final reply = data["response"] ?? "No response from bot.";
            final responseTime = data["response_time"] ?? 0;

            print("✅ Response received in ${responseTime}s");
            return reply;
          } catch (e) {
            return "Error: Could not parse server response. Please try again.";
          }
        } else if (response.statusCode == 500) {
          // Server error - retry makes sense
          if (retryCount < maxRetries) {
            retryCount++;
            print("⚠️ Server error, retrying ($retryCount/$maxRetries)...");
            await Future.delayed(Duration(seconds: 2 * retryCount));
            continue;
          }
          return "Server error: ${response.statusCode}. Please try again later.";
        } else {
          return "Server error: ${response.statusCode}. Please check your backend.";
        }
      } on SocketException {
        if (retryCount < maxRetries) {
          retryCount++;
          print("⚠️ Network error, retrying ($retryCount/$maxRetries)...");
          await Future.delayed(Duration(seconds: 2 * retryCount));
          continue;
        }
        return "Connection error: Please check your network connection.";
      } on TimeoutException {
        if (retryCount < maxRetries) {
          retryCount++;
          print("⚠️ Timeout, retrying ($retryCount/$maxRetries)...");
          await Future.delayed(Duration(seconds: 2 * retryCount));
          continue;
        }
        return "Connection timeout: The server took too long to respond. Please try again.";
      } catch (e) {
        if (retryCount < maxRetries) {
          retryCount++;
          print("⚠️ Unexpected error, retrying ($retryCount/$maxRetries)...");
          await Future.delayed(Duration(seconds: 2 * retryCount));
          continue;
        }
        return "An unexpected error occurred: $e";
      }
    }

    return "Failed after $maxRetries retries. Please try again later.";
  }

  // ✅ Submit rating for a response
  static Future<bool> submitRating({
    required String message,
    required String response,
    required int rating,
    String? feedback,
    required String sessionId,
  }) async {
    try {
      final url = Uri.parse("$baseUrl/rate");

      final apiResponse = await http
          .post(
        url,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "message": message,
          "response": response,
          "rating": rating,
          "feedback": feedback,
          "session_id": sessionId,
        }),
      )
          .timeout(const Duration(seconds: 10));

      if (apiResponse.statusCode == 200) {
        final data = jsonDecode(apiResponse.body);
        return data["status"] == "success";
      }
      return false;
    } catch (e) {
      print("Rating submission error: $e");
      return false;
    }
  }

  // ✅ Get rating statistics (for admin features)
  static Future<Map<String, dynamic>?> getRatingStats() async {
    try {
      final url = Uri.parse("$baseUrl/ratings/stats");
      final response = await http.get(url).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      print("Error fetching stats: $e");
      return null;
    }
  }

  // ✅ NEW: Health check endpoint
  static Future<bool> checkServerHealth() async {
    try {
      final url = Uri.parse("$baseUrl/health");
      final response = await http.get(url).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data["status"] == "ok";
      }
      return false;
    } catch (e) {
      print("Health check failed: $e");
      return false;
    }
  }
}