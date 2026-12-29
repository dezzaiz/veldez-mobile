import 'package:flutter/material.dart';

import 'api_key_page.dart';

/// First-run connection step locked exclusively to Veldez API (`https://veldez.eu.cc`).
class ConnectPage extends StatelessWidget {
  const ConnectPage({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return ApiKeyPage(onDone: onDone);
  }
}
