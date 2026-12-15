import 'dart:async';
import 'dart:io';
import 'package:djl_travel/djl_travel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'shop_copy.dart';

void main() => runApp(
  Shop(
    publicLinks: Platform.isIOS
        ? const EventChannel(
            'com.djltravel.qa.shop/destinations',
          ).receiveBroadcastStream()
        : null,
  ),
);

/// Only the sample app owns this QA scheme. The module receives allowlisted
/// tab paths, never raw external URLs, credentials or booking identifiers.
TravelDestination? shopDestination(Uri uri) {
  if (!uri.hasScheme) return TravelDestination.parse(uri);
  if (uri.scheme != 'djltravelqa' ||
      uri.authority != 'shop' ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  return TravelDestination.parse(Uri(path: uri.path));
}

/// This independent Flutter app imports only Travel's public library.
/// The shop has its own Navigator, language, state, and route names.
class Shop extends StatefulWidget {
  const Shop({super.key, this.moduleFactory, this.publicLinks});
  final DjlTravelModule Function()? moduleFactory;
  final Stream<Object?>? publicLinks;

  @override
  State<Shop> createState() => _ShopState();
}

class _ShopState extends State<Shop> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  StreamSubscription<Object?>? _links;
  TravelDestination? _pending;
  bool _presented = false;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    binding.addObserver(this);
    // iOS queues the initial public destination until Dart is listening.
    // Android continues to own the normal Flutter route lifecycle.
    _links = widget.publicLinks?.listen((event) {
      if (!mounted || event is! String) return;
      final destination = TravelDestination.values
          .where((tab) => tab.path == event)
          .firstOrNull;
      if (destination != null) _enter(destination);
    });
    final launch = Uri.tryParse(binding.platformDispatcher.defaultRouteName);
    final initial = launch == null ? null : shopDestination(launch);
    if (initial != null) {
      binding.addPostFrameCallback((_) {
        if (mounted && !_presented) _enter(initial);
      });
    }
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation info) async {
    final destination = shopDestination(info.uri);
    if (destination != null && mounted) _enter(destination);
    // Malformed external requests must not fall through to pushNamed.
    return true;
  }

  void _enter(TravelDestination destination) {
    final root = _navigator.currentState;
    if (root == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _enter(destination);
      });
      return;
    }
    if (_presented) {
      // A covered shell rejects the link. Keep the latest valid tab for an
      // explicit return from Shop, without interrupting an active purchase.
      _pending = travel.open(Uri.parse(destination.path)) ? null : destination;
      return;
    }
    _pending = null;
    _presented = true;
    unawaited(
      root.pushNamed<void>(destination.path).whenComplete(() {
        if (mounted) setState(() => _presented = false);
      }),
    );
  }

  int items = 0;
  late final travel =
      widget.moduleFactory?.call() ??
      DjlTravelModule(
        apiOrigin: Uri.parse(
          const String.fromEnvironment('DJL_API_URL').isEmpty
              ? (Platform.isAndroid
                    ? 'http://10.0.2.2:4300'
                    : 'http://127.0.0.1:4300')
              : const String.fromEnvironment('DJL_API_URL'),
        ),
        namespace: 'shop_qa',
        // No Shop credentials. Travel handles synthetic account changes and
        // verifies its mock backend before allowing an internal checkout.
        internalMock: true,
        enableDiscovery: true,
      );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_links?.cancel());
    travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Shop QA',
    supportedLocales: shopCopy.keys,
    localeListResolutionCallback: resolveShopLocale,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    navigatorKey: _navigator,
    onGenerateInitialRoutes: (_) => [
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: Navigator.defaultRouteName),
        builder: _basket,
      ),
    ],
    debugShowCheckedModeBanner: false,
    onGenerateRoute: (settings) {
      final uri = Uri.tryParse(settings.name ?? '');
      if (uri == null || TravelDestination.parse(uri) == null) return null;
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => Scaffold(
          appBar: AppBar(
            toolbarHeight: 44,
            title: Text(shopCopy[Localizations.localeOf(context)]!.back),
          ),
          body: DjlTravelView(module: travel, initialUri: uri),
        ),
      );
    },
  );

  Widget _basket(BuildContext context) {
    final copy = shopCopy[Localizations.localeOf(context)]!;
    return Scaffold(
      appBar: AppBar(title: const Text('Shop QA')),
      body: ListView(
        children: [
          ListTile(title: Text(copy.title), subtitle: Text(copy.note)),
          ListTile(
            title: Text('${copy.basket} ($items)'),
            onTap: () => setState(() => items++),
          ),
          if (_pending case final next?)
            ListTile(
              title: Text('${copy.resume} ${next.path}'),
              onTap: () => _enter(next),
            ),
          for (final destination in TravelDestination.values)
            ListTile(
              title: Text('${copy.open} ${destination.path}'),
              onTap: () => _enter(destination),
            ),
        ],
      ),
    );
  }
}
