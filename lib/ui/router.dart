import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers.dart';
import 'admin/stores_screen.dart';
import 'admin/users_screen.dart';
import 'auth/login_screen.dart';
import 'auth/pin_reset_screen.dart';
import 'devices/devices_screen.dart';
import 'devices/pairing_screen.dart';
import 'ledger/ledger_screens.dart';
import 'onboarding/join_business_screen.dart';
import 'onboarding/register_otp_screen.dart';
import 'onboarding/register_screen.dart';
import 'onboarding/restore_screen.dart';
import 'onboarding/splash_screen.dart';
import 'onboarding/welcome_screen.dart';
import 'products/product_details_screen.dart';
import 'products/product_form_screen.dart';
import 'products/products_screen.dart';
import 'reports/reports_screen.dart';
import 'sell/checkout_screen.dart';
import 'sell/receipt_screen.dart';
import 'sell/sales_history_screen.dart';
import 'sell/sell_screen.dart';
import 'settings/backup_screen.dart';
import 'settings/categories_screen.dart';
import 'settings/company_info_screen.dart';
import 'settings/connection_screen.dart';
import 'settings/more_screen.dart';
import 'settings/my_account_screen.dart';
import 'settings/parties_screen.dart';
import 'settings/payment_types_screen.dart';
import 'settings/preferences_screen.dart';
import 'settings/taxes_screen.dart';
import 'shell/app_shell.dart';
import 'stock/adjust_screen.dart';
import 'stock/purchase_screen.dart';
import 'stock/stock_count_screen.dart';
import 'stock/stock_screen.dart';
import 'stock/transfer_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

/// Re-runs the router's redirect whenever device setup or the session
/// changes, without rebuilding the router (which would reset navigation).
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(bootstrapProvider, (_, __) => notifyListeners());
    ref.listen(sessionProvider, (_, __) => notifyListeners());
  }
}

/// Gates, in order: device not set up → onboarding; nobody signed in →
/// login; otherwise the app.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final bootstrap = ref.read(bootstrapProvider);
      if (bootstrap.isLoading && !bootstrap.hasValue) {
        return loc == '/splash' ? null : '/splash';
      }
      final setUp = bootstrap.valueOrNull?.onboardingDone ?? false;
      final signedIn = ref.read(sessionProvider) != null;
      final inOnboarding = loc.startsWith('/onboarding');
      final inLogin = loc.startsWith('/login');

      if (!setUp) return inOnboarding ? null : '/onboarding';
      if (!signedIn) return inLogin ? null : '/login';
      if (inOnboarding || inLogin || loc == '/splash') return '/sell';
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: '/onboarding',
        builder: (_, _) => const WelcomeScreen(),
        routes: [
          GoRoute(
            path: 'register',
            builder: (_, _) => const RegisterScreen(),
            routes: [
              GoRoute(path: 'otp', builder: (_, _) => const RegisterOtpScreen()),
            ],
          ),
          GoRoute(path: 'join', builder: (_, _) => const JoinBusinessScreen()),
          GoRoute(path: 'restore', builder: (_, _) => const RestoreScreen()),
        ],
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
        routes: [
          GoRoute(path: 'reset-pin', builder: (_, _) => const PinResetScreen()),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/sell',
              builder: (_, _) => const SellScreen(),
              routes: [
                _full('checkout', (_) => const CheckoutScreen()),
                _full('history', (_) => const SalesHistoryScreen(purchases: false)),
                _full('receipt/:id',
                    (s) => ReceiptScreen(receiptId: s.pathParameters['id']!)),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/stock',
              builder: (_, _) => const StockScreen(),
              routes: [
                _full('purchase', (_) => const PurchaseScreen()),
                _full('purchases', (_) => const SalesHistoryScreen(purchases: true)),
                _full('transfer', (_) => const TransferScreen()),
                _full('adjust', (_) => const AdjustScreen()),
                _full('count', (_) => const StockCountScreen()),
                _full('receipt/:id',
                    (s) => ReceiptScreen(receiptId: s.pathParameters['id']!)),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/products',
              builder: (_, _) => const ProductsScreen(),
              routes: [
                _full('add', (_) => const ProductFormScreen()),
                GoRoute(
                  path: ':id',
                  builder: (_, s) =>
                      ProductDetailsScreen(productId: s.pathParameters['id']!),
                  routes: [
                    _full('edit',
                        (s) => ProductFormScreen(productId: s.pathParameters['id'])),
                  ],
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/reports', builder: (_, _) => const ReportsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/more',
              builder: (_, _) => const MoreScreen(),
              routes: [
                GoRoute(path: 'company', builder: (_, _) => const CompanyInfoScreen()),
                GoRoute(path: 'account', builder: (_, _) => const MyAccountScreen()),
                GoRoute(
                    path: 'categories', builder: (_, _) => const CategoriesScreen()),
                GoRoute(
                    path: 'customers',
                    builder: (_, _) => const PartiesScreen(kind: PartyKind.customer)),
                GoRoute(
                    path: 'suppliers',
                    builder: (_, _) => const PartiesScreen(kind: PartyKind.supplier)),
                GoRoute(
                    path: 'payment-types',
                    builder: (_, _) => const PaymentTypesScreen()),
                GoRoute(path: 'taxes', builder: (_, _) => const TaxesScreen()),
                GoRoute(
                    path: 'preferences', builder: (_, _) => const PreferencesScreen()),
                GoRoute(path: 'stores', builder: (_, _) => const StoresScreen()),
                GoRoute(path: 'users', builder: (_, _) => const UsersScreen()),
                GoRoute(
                    path: 'debtors',
                    builder: (_, _) => const LedgerScreen(customers: true)),
                GoRoute(
                    path: 'creditors',
                    builder: (_, _) => const LedgerScreen(customers: false)),
                GoRoute(
                  path: 'devices',
                  builder: (_, _) => const DevicesScreen(),
                  routes: [_full('pair', (_) => const PairingScreen())],
                ),
                GoRoute(path: 'backup', builder: (_, _) => const BackupScreen()),
                GoRoute(
                    path: 'connection', builder: (_, _) => const ConnectionScreen()),
              ],
            ),
          ]),
        ],
      ),
    ],
  );
});

/// A route that covers the bottom navigation (full-screen task).
GoRoute _full(String path, Widget Function(GoRouterState s) build) => GoRoute(
      path: path,
      parentNavigatorKey: _rootNavigatorKey,
      builder: (_, s) => build(s),
    );
