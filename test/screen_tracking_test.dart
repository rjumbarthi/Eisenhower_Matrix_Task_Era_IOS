import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kaal_app/services/analytics_service.dart';

void main() {
  testWidgets('screen name is the route pattern, for go and push', (t) async {
    Widget page(_, __) => const SizedBox();
    final router = GoRouter(initialLocation: '/a', routes: [
      ShellRoute(builder: (_, __, child) => child, routes: [
        GoRoute(path: '/paywall', builder: page),
      ]),
      StatefulShellRoute.indexedStack(builder: (_, __, shell) => shell, branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/a', builder: page, routes: [GoRoute(path: 'item/:id', builder: page)]),
        ]),
      ]),
    ]);
    await t.pumpWidget(MaterialApp.router(routerConfig: router));
    String name() => AnalyticsService.routeName(router.routerDelegate.currentConfiguration);
    Future<void> settle() => t.pumpAndSettle();

    expect(name(), '/a');
    router.go('/a/item/42');
    await settle();
    expect(name(), '/a/item/:id');
    router.push('/paywall?from=onboard'); // into another shell
    await settle();
    expect(name(), '/paywall');
    router.pop();
    await settle();
    expect(name(), '/a/item/:id');
  });
}
