// SPDX-FileCopyrightText: 2023 Foundation Devices Inc.
// SPDX-FileCopyrightText: 2024 Foundation Devices Inc.
//
// SPDX-License-Identifier: MIT

// Flutter dependencies not necessarily needed for tor usage:
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
// Example application dependencies you can replace with any that works for you:
import 'package:socks5_proxy/socks_client.dart';
import 'package:tor/socks_socket.dart';
// The only real import needed for basic usage:
import 'package:tor/tor.dart';
import 'package:tor_example/recoverbull.dart'; // This would go at the top, but dart autoformatter doesn't like it there.

void main() {
  Logger.init(() {
    runApp(const MyApp());
  });
}

class Logger {
  static final List<String> _logs = [];
  static final StreamController<void> _controller =
      StreamController<void>.broadcast();

  static void init(void Function() appRunner) {
    if (_printHijacked) return;

    _printHijacked = true;

    final ZoneSpecification spec = ZoneSpecification(
      print: (self, parent, zone, line) {
        _logs.add(line);
        if (_logs.length > 2000) {
          _logs.removeRange(0, _logs.length - 2000);
        }
        _controller.add(null);
        parent.print(zone, line);
      },
    );

    runZonedGuarded(appRunner, (e, st) {
      print('Uncaught error: $e');
      print('Stack trace: $st');
    }, zoneSpecification: spec);
  }

  static bool _printHijacked = false;

  static List<String> get logs => _logs;

  static Stream<void> get stream => _controller.stream;

  static void dispose() {
    _controller.close();
  }

  static void clear() {
    _logs.clear();
    _controller.add(null);
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: Home());
  }
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _MyAppState();
}

class _MyAppState extends State<Home> {
  // Flag to track if tor has started.
  bool torStarted = false;
  bool isLoading = false;

  // Set the default text for the host input field.
  final hostController = TextEditingController(text: 'https://icanhazip.com/');
  // https://check.torproject.org is another good option.

  // Set the default text for the onion input field.
  final onionController = TextEditingController(
    text:
        'https://cflarexljc3rw355ysrkrzwapozws6nre6xsy3n4yrj7taye3uiby3ad.onion',
  );
  // See https://blog.cloudflare.com/cloudflare-onion-service/ for more options...

  final bitcoinOnionController = TextEditingController(
    text:
        'qly7g5n5t3f3h23xvbp44vs6vpmayurno4basuu5rcvrupli7y2jmgid.onion:50001',
  );
  // For more options, see https://bitnodes.io/nodes/addresses/?q=onion and
  // https://sethforprivacy.com/about/

  final recoverbullController = TextEditingController(
    text:
        'http://5m7enm5y77tdgmaf3d5xuwa5c7fjma7v5ljtwxu4q5jtq6b5utspmpyd.onion',
  );

  var isBitcoinWorking = false;
  var isRecoverbullWorking = false;
  var isRecoverbullAlternativeWorking = false;

  StreamSubscription<void>? _logStreamSubscription;
  final ScrollController _logScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    // Listener to auto-scroll to the bottom when logs update
    _logStreamSubscription = Logger.stream.listen((_) {
      if (_logScrollController.hasClients) {
        // Jump to bottom after build completes
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _logScrollController.animateTo(
            _logScrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        });
      }
      setState(() {});
    });
  }

  Future<void> startTor() async {
    await Tor.init();

    // Start the proxy
    await Tor.instance.start();

    // Toggle started flag.
    setState(() {
      torStarted = Tor.instance.started; // Update flag
    });

    print('Done awaiting; tor should be running');
  }

  @override
  void dispose() {
    // Clean up the controller when the widget is disposed.
    hostController.dispose();
    _logStreamSubscription?.cancel();
    Logger.dispose();
    _logScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const spacerSmall = SizedBox(height: 10);
    return Scaffold(
      appBar: AppBar(title: const Text('Tor example')),
      body: Column(
        children: [
          Expanded(
            flex: 0,
            child: SingleChildScrollView(
              child: Container(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        TextButton(
                          onPressed:
                              torStarted
                                  ? null
                                  : () async {
                                    unawaited(
                                      showDialog(
                                        barrierDismissible: false,
                                        context: context,
                                        builder:
                                            (_) => const Dialog(
                                              child: Padding(
                                                padding: EdgeInsets.all(20.0),
                                                child: Text("Starting tor..."),
                                              ),
                                            ),
                                      ),
                                    );

                                    final time = DateTime.now();

                                    print("NOW: $time");

                                    await startTor();

                                    print(
                                      "Starting tor took "
                                      "${DateTime.now().difference(time).inSeconds} "
                                      "seconds. Proxy running on port ${Tor.instance.port}",
                                    );

                                    if (mounted) {
                                      Navigator.of(context).pop();
                                    }
                                  },
                          child: const Text("Start"),
                        ),
                        TextButton(
                          onPressed:
                              !torStarted
                                  ? null
                                  : () async {
                                    await Tor.instance.stop();
                                    setState(() {
                                      torStarted = false; // Update flag
                                    });
                                  },
                          child: const Text("Stop"),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        // Host input field.
                        Expanded(
                          child: TextField(
                            controller: hostController,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              hintText: 'Host to request',
                            ),
                          ),
                        ),
                        spacerSmall,
                        TextButton(
                          onPressed:
                              torStarted && !isLoading
                                  ? () async {
                                    setState(() {
                                      isLoading = true;
                                    });
                                    // `socks5_proxy` package example, use another socks5
                                    // connection of your choice.

                                    // Create HttpClient object
                                    final client = HttpClient();

                                    // Assign connection factory.
                                    SocksTCPClient.assignToHttpClient(client, [
                                      ProxySettings(
                                        InternetAddress.loopbackIPv4,
                                        Tor.instance.port,
                                        password: null,
                                      ), // TODO Need to get from tor config file.
                                    ]);

                                    // GET request.
                                    final url = Uri.parse(hostController.text);
                                    final request = await client.getUrl(url);
                                    final response = await request.close();

                                    // Print response.
                                    var responseString = await utf8
                                        .decodeStream(response);
                                    print(responseString);

                                    // Close client
                                    client.close();
                                    setState(() {
                                      isLoading = false;
                                    });
                                  }
                                  : null,
                          child: const Text("Make proxied request"),
                        ),
                      ],
                    ),
                    spacerSmall,
                    Row(
                      children: [
                        // Bitcoin onion input field.
                        Expanded(
                          child: TextField(
                            controller: bitcoinOnionController,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              hintText: 'Bitcoin onion address to test',
                            ),
                          ),
                        ),
                        spacerSmall,
                        TextButton.icon(
                          onPressed:
                              torStarted && !isLoading
                                  ? () async {
                                    // Validate the onion address.
                                    if (!onionController.text.contains(
                                      ".onion",
                                    )) {
                                      print("Invalid onion address");
                                      return;
                                    } else if (!onionController.text.contains(
                                      ":",
                                    )) {
                                      print(
                                        "Invalid onion address (needs port)",
                                      );
                                      return;
                                    }
                                    try {
                                      String domain =
                                          bitcoinOnionController.text
                                              .split(":")
                                              .first;
                                      int port = int.parse(
                                        bitcoinOnionController.text
                                            .split(":")
                                            .last,
                                      );

                                      setState(() {
                                        isLoading = true;
                                      });

                                      // Instantiate a socks socket at localhost and on the port selected by the tor service.
                                      var socksSocket =
                                          await SOCKSSocket.create(
                                            proxyHost:
                                                InternetAddress
                                                    .loopbackIPv4
                                                    .address,
                                            proxyPort: Tor.instance.port,
                                            sslEnabled:
                                                !domain.endsWith(
                                                  ".onion",
                                                ), // For SSL connections.
                                          );

                                      // Connect to the socks instantiated above.
                                      await socksSocket.connect();

                                      // Connect to onion node via socks socket.
                                      await socksSocket.connectTo(domain, port);

                                      // Send a server features command.
                                      await socksSocket
                                          .sendServerFeaturesCommand();

                                      await socksSocket.close();
                                      setState(() {
                                        isBitcoinWorking = true;
                                      });
                                    } catch (e) {
                                      print("Error: $e");
                                      setState(() {
                                        isBitcoinWorking = false;
                                      });
                                    } finally {
                                      setState(() {
                                        isLoading = false;
                                      });
                                    }
                                  }
                                  // A mutex should be added to this example to prevent
                                  // multiple connections from being made at once.  TODO
                                  : null,
                          label: const Text(
                            "Test Bitcoin onion node connection",
                          ),
                          icon:
                              isBitcoinWorking
                                  ? const Icon(
                                    Icons.check_circle,
                                    color: Colors.green,
                                  )
                                  : const Icon(Icons.cancel, color: Colors.red),
                        ),
                      ],
                    ),
                    spacerSmall,
                    Row(
                      children: [
                        // Monero onion input field.
                        Expanded(
                          child: TextField(
                            readOnly: true,
                            controller: recoverbullController,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              hintText: 'Recoverbull legacy test',
                            ),
                          ),
                        ),
                        spacerSmall,
                        TextButton.icon(
                          onPressed:
                              torStarted && !isLoading
                                  ? () async {
                                    try {
                                      setState(() {
                                        isLoading = true;
                                      });

                                      await recoverbullFetchKey(
                                        address: Uri.parse(
                                          recoverbullController.text,
                                        ),
                                        isAlternativeRequest: false,
                                      );

                                      setState(() {
                                        isRecoverbullWorking = true;
                                      });
                                    } catch (e) {
                                      print("Error: $e");
                                      setState(() {
                                        isRecoverbullWorking = false;
                                      });
                                    } finally {
                                      setState(() {
                                        isLoading = false;
                                      });
                                    }
                                  }
                                  : null,
                          label: const Text("Test Recoverbull legacy"),
                          icon:
                              isRecoverbullWorking
                                  ? const Icon(
                                    Icons.check_circle,
                                    color: Colors.green,
                                  )
                                  : const Icon(Icons.cancel, color: Colors.red),
                        ),
                      ],
                    ),
                    spacerSmall,
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            readOnly: true,
                            controller: recoverbullController,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              hintText: 'Recoverbull Alternative test',
                            ),
                          ),
                        ),
                        spacerSmall,
                        TextButton.icon(
                          onPressed:
                              torStarted && !isLoading
                                  ? () async {
                                    try {
                                      setState(() {
                                        isLoading = true;
                                      });

                                      await recoverbullFetchKey(
                                        address: Uri.parse(
                                          recoverbullController.text,
                                        ),
                                        isAlternativeRequest: true,
                                      );

                                      setState(() {
                                        isRecoverbullAlternativeWorking = true;
                                      });
                                    } catch (e) {
                                      print("Error: $e");
                                      setState(() {
                                        isRecoverbullAlternativeWorking = false;
                                      });
                                    } finally {
                                      setState(() {
                                        isLoading = false;
                                      });
                                    }
                                  }
                                  : null,
                          label: const Text("Test Recoverbull alternative"),
                          icon:
                              isRecoverbullAlternativeWorking
                                  ? const Icon(
                                    Icons.check_circle,
                                    color: Colors.green,
                                  )
                                  : const Icon(Icons.cancel, color: Colors.red),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1, thickness: 1),
          // ---- LOG DISPLAY WIDGET ----
          // Add a flexible widget for logs at the bottom
          Expanded(
            flex: 1,
            child: Container(
              color: Colors.black,
              child: Column(
                children: [
                  Row(
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(8.0),
                        child: Text(
                          "Logs",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.white),
                        onPressed:
                            Logger.logs.isEmpty
                                ? null
                                : () {
                                  Logger.clear();
                                },
                        tooltip: "Clear log",
                      ),
                    ],
                  ),
                  Expanded(
                    child: Scrollbar(
                      thumbVisibility: true,
                      controller: _logScrollController,
                      child: ListView.builder(
                        controller: _logScrollController,
                        itemCount: Logger.logs.length,
                        itemBuilder: (context, index) {
                          String line = Logger.logs[index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 1,
                              horizontal: 8,
                            ),
                            child: Text(
                              line,
                              style: const TextStyle(
                                color: Colors.white,
                                fontFamily: 'RobotoMono',
                                fontSize: 13,
                              ),
                              softWrap: true,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
