import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ids.dart';
import '../../core/platform.dart';
import '../../data/db/daos/app_state_dao.dart';
import '../../data/providers.dart';
import '../../security/pairing.dart';
import '../../sync/discovery/browser.dart';
import '../../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/scanner_page.dart';
import 'onboarding_chrome.dart';

/// Join an existing business: Wi-Fi instruction, QR scan, pairing. After
/// pairing, the Login screen waits for the first sync (staff roster).
class JoinBusinessScreen extends ConsumerStatefulWidget {
  const JoinBusinessScreen({super.key});

  @override
  ConsumerState<JoinBusinessScreen> createState() => _JoinBusinessScreenState();
}

enum _JoinPhase { idle, pairing, success }

class _JoinBusinessScreenState extends ConsumerState<JoinBusinessScreen> {
  _JoinPhase _phase = _JoinPhase.idle;
  String? _error;
  String _businessName = '';

  // Discovery only ever informs the UI — pairing still requires scanning
  // the found shop's QR, so it never bypasses the token/secret exchange.
  final _browser = HubBrowser();

  @override
  void initState() {
    super.initState();
    _browser.start();
  }

  @override
  void dispose() {
    _browser.dispose();
    super.dispose();
  }

  Future<void> _scanAndPair() async {
    final raw = await ScannerPage.scan(
      context,
      title: AppPlatform.hasCameraScanner
          ? 'Scan pairing QR'
          : 'Paste pairing code',
    );
    if (raw == null || !mounted) return;

    final qr = PairingQr.decode(raw);
    if (qr == null) {
      setState(
        () => _error =
            'That is not a StockMesh pairing code. Scan the QR from '
            'More → Devices → Add device on the main phone.',
      );
      return;
    }

    setState(() {
      _phase = _JoinPhase.pairing;
      _error = null;
    });

    final db = ref.read(databaseProvider);
    final deviceId = newId();
    final outcome = await PairingClient(db).pair(
      qr: qr,
      deviceId: deviceId,
      deviceName:
          '${AppPlatform.deviceKind} ${deviceId.substring(deviceId.length - 4)}',
    );
    if (!mounted) return;

    if (!outcome.ok) {
      setState(() {
        _phase = _JoinPhase.idle;
        _error = outcome.error;
      });
      return;
    }

    setState(() {
      _phase = _JoinPhase.success;
      _businessName = outcome.businessName ?? '';
    });
  }

  Future<void> _enter() async {
    final db = ref.read(databaseProvider);
    await db.appStateDao.set(StateKeys.onboardingDone, '1');
    ref.invalidate(bootstrapProvider); // router moves to /login, which waits
    // for the first sync to bring down the staff roster.
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return OnboardingScaffold(
      leading: _phase == _JoinPhase.idle
          ? BackButton(onPressed: () => context.go('/onboarding'))
          : null,
      body: SetupCard(
        child: switch (_phase) {
          _JoinPhase.idle => _idleView(theme),
          _JoinPhase.pairing => _pairingView(theme),
          _JoinPhase.success => _successView(theme),
        },
      ),
    );
  }

  Widget _idleView(ThemeData theme) {
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SetupHeader(
          icon: Icons.person_add_alt_rounded,
          title: 'Join a business',
          subtitle: 'Pair this phone with the main business phone.',
        ),
        Container(
          padding: const EdgeInsets.all(Insets.lg),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(Corners.lg),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: StockMeshTokens.of(context).infoChip,
                  borderRadius: BorderRadius.circular(Corners.md),
                ),
                child: Icon(Icons.wifi_rounded, color: scheme.secondary),
              ),
              const SizedBox(width: Insets.lg),
              Expanded(
                child: Text(
                  'Step 1 — connect this phone to the same Wi-Fi (or the '
                  'hotspot) as the main business phone.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: Insets.lg),
          ErrorBanner(_error!),
        ],
        const SizedBox(height: Insets.xxl),
        _nearbyShopsSection(theme),
        const SizedBox(height: Insets.xxl),
        PrimaryButton(
          onPressed: _scanAndPair,
          icon: Icons.qr_code_scanner_rounded,
          label: AppPlatform.hasCameraScanner
              ? 'Scan pairing QR'
              : 'Enter pairing code',
        ),
      ],
    );
  }

  Widget _nearbyShopsSection(ThemeData theme) {
    final scheme = theme.colorScheme;
    return StreamBuilder<List<DiscoveredHub>>(
      stream: _browser.hubs,
      builder: (context, snapshot) {
        final hubs = snapshot.data ?? const <DiscoveredHub>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FieldLabel('Nearby shops'),
            if (hubs.isEmpty)
              Container(
                padding: const EdgeInsets.all(Insets.lg),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Corners.lg),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: Insets.md),
                    Expanded(
                      child: Text(
                        'Searching… if a shop appears here, tap Connect '
                        'instead of scanning.',
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final (index, hub) in hubs.indexed) ...[
                if (index > 0) const SizedBox(height: Insets.sm),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Corners.lg),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: StockMeshTokens.of(context).successContainer,
                        borderRadius: BorderRadius.circular(Corners.md),
                      ),
                      child: Icon(
                        Icons.storefront_rounded,
                        color: scheme.primary,
                      ),
                    ),
                    title: Text(
                      hub.businessName,
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: const Text('Found on this Wi-Fi network'),
                    trailing: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                      onPressed: _scanAndPair,
                      child: const Text('Connect'),
                    ),
                  ),
                ),
              ],
          ],
        );
      },
    );
  }

  Widget _pairingView(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Insets.xxxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: Insets.xxl),
          Text(
            'Connecting to the main phone…',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Insets.sm),
          Text(
            'Keep both phones on and close together.',
            style: theme.textTheme.bodyMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _successView(ThemeData theme) {
    final tokens = StockMeshTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: tokens.successContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.check_circle_rounded,
              size: 56,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: Insets.xxl),
        Text(
          _businessName.isEmpty ? 'Connected!' : 'Welcome to $_businessName',
          style: theme.textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Insets.sm),
        Text(
          'This phone is paired. Products and prices download '
          'automatically the moment you enter — and selling works even '
          'when the connection drops.',
          style: theme.textTheme.bodyMedium!.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Insets.xxxl),
        PrimaryButton(
          onPressed: _enter,
          icon: Icons.storefront_rounded,
          label: 'Start selling',
        ),
      ],
    );
  }
}
