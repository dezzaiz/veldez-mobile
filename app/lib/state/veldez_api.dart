import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../phone/operator/phone_operator_credentials.dart';
import 'provider_keys.dart';

/// Exclusive Veldez API endpoints. Veldez Mobile never calls any other LLM API.
const veldezOrigin = 'https://veldez.eu.cc';
const veldezBaseUrl = '$veldezOrigin/v1';
const veldezStatsUrl = '$veldezOrigin/api/stats';
const veldezMeUrl = '$veldezOrigin/api/me';
const veldezRouteId = 'veldez';
const veldezKeyRef = 'VELDEZ_API_KEY';

/// Built-in snapshot of models served by `https://veldez.eu.cc/api/stats` so
/// offline cold starts still populate the route cleanly.
const veldezFallbackModels = <String>[
  'deepseek-v4-1-flash-1214-uncensored',
  'glm-5-3-flash-uncencored',
  'velda/deepseek-v4.1-flash-1017-uncensored',
  'velda/gpt-6-luna',
  'velda/subq-savant-1.4',
  'Velda/subq-savant-1.4-uncensored',
  'Claude Opus Mod',
  'Velda/deepseek-v4.1-flash-1017',
  'Velda/mistral-5-flash',
  'Velda/mistral-5-nano',
  'Velda/mistral-large-4',
  'Velda/muse-ember-1.1',
  'Velda/particle-1',
  'Velda/subq-savant-1.5',
  'Velda2/deepseek-v4-flash',
  'Velda2/deepseek-v4-pro',
  'Velda2/deepseek-v4.1-flash',
  'Velda2/deepseek-v4.1-flash-uncensored',
  'Velda2/ergo-1.0',
  'Velda2/ernie-5.5-flash-preview',
  'Velda2/gemini-3.7-flash',
  'Velda2/glm-5.3-flash',
  'Velda2/claude fable 5.2 uncensored',
  'Velda2/grok-4.5',
  'Velda2/hy4',
  'Velda2/hy4-flash',
  'Velda2/kimi-k2.7-code',
  'Velda2/ling-3.2-flash',
  'Velda2/mimo-v2.6-flash',
  'Velda2/mimo-v2.6-flash-uncensored',
  'Velda2/mimo-v2.6-pro',
  'Velda2/minimax-m3.1-flash',
  'Velda2/muse-spark-1.3',
  'Velda2/nemotron-3.5-superVL',
  'Velda2/nemotron-3.5-superVL-uncensored',
  'Velda2/qwen-4-max',
  'Velda2/qwen3.8-27b',
  'Velda2/qwen3.8-27b-uncensored',
  'Velda2/qwen3.8-flash',
  'Velda2/solar-pro4',
  'Velda2/solar-pro4-uncensored',
  'tknr/deepseek/deepseek-v4.1-flash-1214-free',
  'claude-fable-5.2',
  'claude-opus-5.6',
  'claude-opus-5.5',
  'gpt-6.3-astra',
  'gpt-6.2-sol',
  'gemini-4-carbon',
  'gemini-4-neon',
  'qwen4-max',
  'kimi-k3.1-pro',
  'glm-5.4',
  'minimax-m4',
  'deepseek-v4.1-flash-1017',
  'deepseek-v4.1-flash-1214',
];

class VeldezCatalogSnapshot {
  const VeldezCatalogSnapshot({
    required this.models,
    this.maintenance = const {},
    this.usage = const {},
    this.requests,
    this.errors,
    this.tokens,
    this.keys,
    this.live = true,
  });

  factory VeldezCatalogSnapshot.fallback() => const VeldezCatalogSnapshot(
        models: veldezFallbackModels,
        live: false,
      );

  final List<String> models;
  final Set<String> maintenance;
  final Map<String, int> usage;
  final int? requests;
  final int? errors;
  final int? tokens;
  final int? keys;
  final bool live;

  List<String> get activeModels {
    final active = [for (final m in models) if (!maintenance.contains(m)) m];
    return active.isEmpty ? models : active;
  }
}

class VeldezKeyInfo {
  const VeldezKeyInfo({
    required this.name,
    required this.used,
    required this.limit,
    this.exp,
  });

  final String name;
  final num used;
  final num limit;
  final String? exp;

  static VeldezKeyInfo? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'] is String && (json['name'] as String).trim().isNotEmpty
        ? (json['name'] as String).trim()
        : 'Veldez Key';
    num? parseNum(Object? v) {
      if (v is num) return v;
      if (v is String) return num.tryParse(v);
      return null;
    }

    final used = parseNum(json['used']) ?? 0;
    final limit = parseNum(json['limit']) ?? 0;
    final expRaw = json['exp'];
    final exp = expRaw == null ? null : expRaw.toString().trim();
    return VeldezKeyInfo(
      name: name,
      used: used,
      limit: limit,
      exp: (exp == null || exp.isEmpty || exp == 'null') ? null : exp,
    );
  }
}

sealed class VeldezKeyCheckResult {
  const VeldezKeyCheckResult();
}

final class VeldezKeyCheckOk extends VeldezKeyCheckResult {
  const VeldezKeyCheckOk(this.info);
  final VeldezKeyInfo info;
}

final class VeldezKeyCheckInvalid extends VeldezKeyCheckResult {
  const VeldezKeyCheckInvalid(this.message);
  final String message;
}

final class VeldezKeyCheckOffline extends VeldezKeyCheckResult {
  const VeldezKeyCheckOffline();
}

Future<VeldezCatalogSnapshot> fetchVeldezCatalog({
  Duration timeout = const Duration(seconds: 10),
}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 2);
  try {
    final request = await client.getUrl(Uri.parse(veldezStatsUrl));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(timeout);
    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    if (response.statusCode != 200) return VeldezCatalogSnapshot.fallback();
    final decoded = jsonDecode(body);
    if (decoded is! Map) return VeldezCatalogSnapshot.fallback();
    final rawModels = decoded['models'];
    final models = rawModels is List
        ? [
            for (final item in rawModels)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          ]
        : veldezFallbackModels;
    final rawMaint = decoded['maintenance'];
    final maintenance = rawMaint is List
        ? {
            for (final item in rawMaint)
              if (item is String && item.trim().isNotEmpty) item.trim(),
          }
        : <String>{};
    final usage = <String, int>{};
    final rawUsage = decoded['usage'];
    if (rawUsage is Map) {
      for (final entry in rawUsage.entries) {
        final v = entry.value is num ? (entry.value as num).toInt() : int.tryParse('${entry.value}');
        if (entry.key is String && v != null) usage[entry.key as String] = v;
      }
    }
    int? asInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
    return VeldezCatalogSnapshot(
      models: models.isEmpty ? veldezFallbackModels : models,
      maintenance: maintenance,
      usage: usage,
      requests: asInt(decoded['requests']),
      errors: asInt(decoded['errors']),
      tokens: asInt(decoded['tokens']),
      keys: asInt(decoded['keys']),
      live: true,
    );
  } catch (_) {
    return VeldezCatalogSnapshot.fallback();
  } finally {
    client.close(force: true);
  }
}

Future<VeldezKeyCheckResult> checkVeldezKey(
  String apiKey, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  final trimmed = apiKey.trim();
  if (trimmed.isEmpty) return const VeldezKeyCheckInvalid('API key tidak boleh kosong');
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 2);
  try {
    final request = await client.getUrl(Uri.parse(veldezMeUrl));
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $trimmed')
      ..set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(timeout);
    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      final errMsg = decoded is Map && decoded['error'] is Map && decoded['error']['message'] is String
          ? decoded['error']['message'] as String
          : 'API key tidak valid atau nonaktif';
      return VeldezKeyCheckInvalid(errMsg);
    }
    if (response.statusCode != 200) return const VeldezKeyCheckOffline();
    if (decoded is Map && decoded['error'] is Map) {
      final msg = decoded['error']['message'];
      return VeldezKeyCheckInvalid(msg is String && msg.isNotEmpty ? msg : 'API key tidak valid atau nonaktif');
    }
    final info = VeldezKeyInfo.fromJson(decoded);
    if (info == null) return const VeldezKeyCheckOffline();
    return VeldezKeyCheckOk(info);
  } catch (_) {
    return const VeldezKeyCheckOffline();
  } finally {
    client.close(force: true);
  }
}

final veldezCatalogProvider = FutureProvider<VeldezCatalogSnapshot>((ref) => fetchVeldezCatalog());

/// Configures the connected local engine to use ONLY `https://veldez.eu.cc/v1`:
/// removes any non-`veldez` custom provider routes, clears `DEEPSEEK_API_KEY`,
/// registers the active Veldez model list, and syncs the user's `vd_...` key.
Future<void> syncVeldezEngine(
  DshClient client, {
  required String apiKey,
  required ProviderKeyVault vault,
  VeldezCatalogSnapshot? catalog,
}) async {
  final snapshot = catalog ?? await fetchVeldezCatalog();
  final activeModels = snapshot.activeModels;

  try {
    final existing = await client.providerSettings();
    if (existing != null && existing.writable) {
      var rev = existing.revision;
      for (final profile in existing.profiles) {
        if (profile.route != veldezRouteId) {
          try {
            final updated = await client.removeProvider(profile.route, expectedRevision: rev);
            rev = updated.revision;
          } catch (_) {
            // Best-effort cleanup of stale routes.
          }
        }
      }
    }
  } catch (_) {
    // Continue and attempt saving the Veldez route directly.
  }

  final profile = ProviderProfile(
    route: veldezRouteId,
    displayName: 'Veldez',
    api: ProviderApi.openaiCompletions.wire,
    baseUrl: veldezBaseUrl,
    apiKeyEnv: veldezKeyRef,
    models: [
      for (final id in activeModels)
        ProviderModelSpec(
          id: id,
          name: id,
          contextWindow: 128000,
          maxTokens: 16384,
          input: const ['text', 'image'],
          extra: const {
            'compat': {'supportsStore': false, 'maxTokensField': 'max_tokens'},
          },
        ),
    ],
  );

  try {
    await client.saveProvider(profile);
  } catch (_) {
    // Rejected if the host lacks writable llm-pi-ai settings.
  }

  // Always clear DEEPSEEK_API_KEY so the built-in DeepSeek route never activates.
  try {
    await client.clearProviderKey();
  } catch (_) {}

  final trimmed = apiKey.trim();
  if (trimmed.isNotEmpty) {
    try {
      await client.setProviderKey(trimmed, ref: veldezKeyRef);
    } catch (_) {}
    try {
      await vault.write(veldezRouteId, trimmed);
    } catch (_) {}
    try {
      await const PhoneOperatorCredentialStore().save(
        veldezRouteId,
        api: ProviderApi.openaiCompletions,
        baseUrl: veldezBaseUrl,
        keyRef: veldezKeyRef,
        key: trimmed,
      );
    } catch (_) {}
  } else {
    try {
      await client.clearProviderKey(ref: veldezKeyRef);
    } catch (_) {}
    try {
      await vault.delete(veldezRouteId);
    } catch (_) {}
    try {
      await const PhoneOperatorCredentialStore().delete(veldezRouteId);
    } catch (_) {}
  }
}
