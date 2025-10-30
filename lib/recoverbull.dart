import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:socks5_proxy/socks_client.dart';
import 'package:tor/socks_socket.dart';
import 'package:tor/tor.dart';

Future<void> recoverbullFetchKey({
  required Uri address,
  bool isAlternativeRequest = false,
}) async {
  final request = [
    'POST /fetch HTTP/1.1',
    'Host: ${address.host}',
    'Content-Type: application/json',
    'Content-Length: 169',
    '',
    '{"identifier":"003be7234bc0e5d7c6c5f396c6d957ce72144b339ba0a2bc1c6211eb9e93c4bd","authentication_key":"57564f93804ab429adf7c8f29970154f8a1539efe933028111dc4095141479ed"}',
  ];

  if (isAlternativeRequest) {
    await _torAlternativeRequest(address: address);
  } else {
    http.Response response;
    response = await _torLegacyRequest(
      request: request.join('\r\n'),
      address: address,
    );

    final string = utf8.decode(response.bodyBytes);
    final data = json.decode(string);
    print('recoverbull: $data');
  }

  // /fetch should returns 200 while /trash should returns 202
  // if (response.statusCode != 200 && response.statusCode != 202) {
  //   throw Exception('Failed to fetch key: ${response.statusCode}');
  // }
}

Future<http.Response> _torLegacyRequest({
  required String request,
  required Uri address,
}) async {
  var socks = await SOCKSSocket.create(
    proxyHost: InternetAddress.loopbackIPv4.address,
    proxyPort: Tor.instance.port,
  );
  try {
    await socks.connect(); // Establish SOCKS connection

    final recoverbullPort = 80;
    await socks.connectTo(address.host, recoverbullPort);

    socks.write(request);

    final response = <int>[];

    await for (var bytes in socks.inputStream) {
      response.addAll(bytes);
      break;
    }

    return parseHttpResponse(response); // deserialize bytes
  } catch (e) {
    rethrow;
  } finally {
    await socks.close();
  }
}

Future<void> _torAlternativeRequest({required Uri address}) async {
  final client = HttpClient();

  // Assign SOCKS proxy (Tor)
  SocksTCPClient.assignToHttpClient(client, [
    ProxySettings(
      InternetAddress.loopbackIPv4,
      Tor.instance.port,
      password: null,
    ),
  ]);

  // Construct URL
  final url = address.replace(path: '/fetch');

  // Create POST request
  final request = await client.postUrl(url);

  // Set headers
  request.headers.contentType = ContentType.json;
  request.headers.add('Host', address.host);

  // Create JSON body
  final body = jsonEncode({
    "identifier":
        "003be7234bc0e5d7c6c5f396c6d957ce72144b339ba0a2bc1c6211eb9e93c4bd",
    "authentication_key":
        "57564f93804ab429adf7c8f29970154f8a1539efe933028111dc4095141479ed",
  });

  // Write body
  request.write(body);

  // Send and wait for response
  final response = await request.close();

  // Read and decode response
  final responseBody = await response.transform(utf8.decoder).join();

  print('Status: ${response.statusCode}');
  print('Response: $responseBody');

  client.close();
}

http.Response parseHttpResponse(List<int> bytes) {
  try {
    final decoded = utf8.decode(bytes, allowMalformed: true);
    final parts = decoded.split('\r\n\r\n');
    if (parts.length < 2) throw Exception('Invalid HTTP response format');

    final body = parts.sublist(1).join('\r\n\r\n');

    final lines = parts[0].split('\r\n');
    if (lines.isEmpty) {
      throw Exception('Malformed HTTP response: Missing status line');
    }

    final statusParts = lines.first.split(' ');
    if (statusParts.length < 3) {
      throw Exception('Malformed HTTP status line: ${lines.first}');
    }

    final statusCode = int.tryParse(statusParts[1]);
    if (statusCode == null) {
      throw Exception('Malformed HTTP status code: ${statusParts[1]}');
    }

    return http.Response.bytes(utf8.encode(body), statusCode);
  } catch (_) {
    rethrow;
  }
}
