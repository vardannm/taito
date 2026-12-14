import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

/// Uses an HTTPS server's clock, never the editable device wall clock.
/// Each claim requires a fresh response; offline claims fail closed.
Future<DateTime> fetchRewardTime({http.Client? client}) async {
  final connection = client ?? http.Client();
  try {
    final response = await connection
        .get(
          Uri.https('www.google.com', '/generate_204', {
            'rollrise': Random.secure().nextInt(1 << 32).toString(),
          }),
          headers: {'Cache-Control': 'no-cache, no-store'},
        )
        .timeout(const Duration(seconds: 10));
    final date = response.headers['date'];
    final age = int.tryParse(response.headers['age'] ?? '0');
    if (response.statusCode != 204 || date == null || age != 0) {
      throw const FormatException('Fresh server time unavailable');
    }
    return parseHttpDate(date).toUtc();
  } finally {
    if (client == null) connection.close();
  }
}
