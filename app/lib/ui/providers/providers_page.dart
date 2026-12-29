// Veldez single-API models hub (`https://veldez.eu.cc`).

import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../state/balance_state.dart';
import '../../state/connection_state.dart';
import '../../state/provider_keys.dart';
import '../../state/settings_state.dart';
import '../../state/veldez_api.dart';
import '../account/account_page.dart';
import '../common/brief_notice.dart';
import '../common/list_page_row.dart';
import '../common/status_chip.dart';
import '../onboarding/api_key_page.dart' show maskApiKey;
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'new_chat_defaults_card.dart';
import 'provider_widgets.dart';

class ProvidersPage extends ConsumerStatefulWidget {
  const ProvidersPage({super.key});

  @override
  ConsumerState<ProvidersPage> createState() => _ProvidersPageState();
}

class _ProvidersPageState extends ConsumerState<ProvidersPage> {
  bool _refreshing = false;

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      ref.invalidate(veldezCatalogProvider);
      ref.invalidate(balanceProvider);
      final snapshot = await ref.read(veldezCatalogProvider.future);
      final conn = ref.read(localConnectionProvider).value;
      if (conn != null) {
        await syncVeldezEngine(
          conn.client,
          apiKey: ref.read(settingsProvider).apiKey,
          vault: ref.read(providerKeyVaultProvider),
          catalog: snapshot,
        );
      }
      if (mounted) showBriefNotice(context, 'Daftar model Veldez diperbarui (${snapshot.activeModels.length})');
    } catch (_) {
      if (mounted) showBriefNotice(context, 'Gagal memperbarui daftar model');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final balance = ref.watch(balanceProvider);
    final catalogAsync = ref.watch(veldezCatalogProvider);
    final snapshot = catalogAsync.value ?? VeldezCatalogSnapshot.fallback();
    final hasKey = settings.hasApiKey;
    final info = balance.balance;
    final statusTone = !hasKey
        ? StatusTone.idle
        : balance.status == BalanceStatus.invalidKey
        ? StatusTone.error
        : StatusTone.ok;
    final subtitle = !hasKey
        ? 'Masukkan API Key (vd_…)'
        : balance.status == BalanceStatus.invalidKey
        ? 'API Key tidak valid'
        : info != null && info.isVeldezQuota
        ? '${info.keyName ?? 'Veldez'} · ${info.quotaSummary}'
        : 'API Key · ${maskApiKey(settings.apiKey)}';

    return AppPage.list(
      title: 'Model Veldez',
      subtitle: Text('${snapshot.activeModels.length} aktif · veldez.eu.cc'),
      actions: [
        GlassIconButton(
          icon: AppIcons.refresh,
          tooltip: 'Refresh model',
          onPressed: _refreshing ? null : () => unawaited(_refresh()),
        ),
      ],
      children: [
        const NewChatDefaultsCard(),
        Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: ListPageCard(
            title: 'API Veldez (Eksklusif)',
            children: [
              ListPageRow(
                leading: const Monogram('Veldez', letter: 'V'),
                title: 'Veldez API',
                subtitle: subtitle,
                trailing: ProviderDot(statusTone),
                chevron: true,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AccountPage()),
                ),
              ),
            ],
          ),
        ),
        ListPageCard(
          title: 'Daftar Model (${snapshot.models.length})',
          children: [
            for (final model in snapshot.models)
              _VeldezModelRow(
                model: model,
                maintenance: snapshot.maintenance.contains(model),
                uses: snapshot.usage[model],
              ),
          ],
        ),
      ],
    );
  }
}

class _VeldezModelRow extends StatelessWidget {
  const _VeldezModelRow({required this.model, required this.maintenance, this.uses});

  final String model;
  final bool maintenance;
  final int? uses;

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    return ListPageRow(
      title: model,
      subtitle: maintenance
          ? 'Maintenance'
          : uses != null
          ? 'Ready · $uses req'
          : 'Ready',
      subtitleColor: maintenance ? colors.warning : null,
      trailing: ProviderDot(maintenance ? StatusTone.warn : StatusTone.ok),
      chevron: false,
    );
  }
}

/// The small sign-in capsule reused by shared remote rows.
class LoginCapsule extends StatelessWidget {
  const LoginCapsule({super.key, required this.onPressed, this.semanticLabel});

  final VoidCallback? onPressed;
  final String? semanticLabel;

  static const height = 32.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      label: semanticLabel,
      button: true,
      excludeSemantics: semanticLabel != null,
      child: FilledButton.tonal(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, height),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          shape: const StadiumBorder(),
          textStyle: Theme.of(context).textTheme.labelLarge,
        ),
        child: Text(l10n.commonSignIn),
      ),
    );
  }
}

/// For callers outside this page (the model sheet, onboarding).
void openProviders(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProvidersPage()));

/// Whether the catalog lists any Veldez models.
bool catalogHasDeepSeek(ModelCatalog? catalog) =>
    catalog?.groups.any((g) => (g.id == veldezRouteId || g.id.startsWith('deepseek')) && g.models.isNotEmpty) ?? false;
