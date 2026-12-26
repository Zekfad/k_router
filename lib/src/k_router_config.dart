import 'package:flutter/widgets.dart';

import 'deep_link_result.dart';
import 'k_route_information_parser.dart';
import 'k_route_information_provider.dart';
import 'k_router_delegate.dart';
import 'location.dart';
import 'location_codec.dart';
import 'location_error_page_builder.dart';
import 'location_stack.dart';


/// {@template k_router_router_config}
/// Router config crates and configures router delegate, parser, provider and
/// back handler.
///
/// This is the only intended router initialization, because some parts are very
/// tightly connected and requires specific configuration to work property.
/// {@endtemplate}
class KRouterConfig extends RouterConfig<LocationStack> {
  /// {@macro k_router_router_config}
  ///
  /// [initialLocation] is used as initial location and may be build at least
  /// once even if it's never used.
  ///
  /// [locationCodecs] map is used to (de)serialize locations for state
  /// restoration and browser navigation. This map is required and __MUST__
  /// contain codecs for every user [Location].
  ///
  /// [onDeepLink] is a deep link handler. Pass `null` to disable deep links
  /// handling (which is fine for mobile apps, but can leave you in broken
  /// state in browser when user changes URL).
  /// Initial deep link is also handled using this function.
  /// Handler execution is delayed until [onDidInitialize] completes if it's
  /// provided or until router is initialized/restored `otherwise`.
  ///
  /// [onDidInitialize] is a callback that allows you to run logic after router
  /// initialization and tells you whether app was restored or cold started.
  ///
  /// [restorationDataValidator] is a validator that allows you to reject
  /// restoration data before it's parsed.
  ///
  /// [errorBuilder] is a builder for a replacement widget in case location's
  /// page is built with an error.
  factory KRouterConfig({
    required Location<Object?> initialLocation,
    required LocationCodecMap locationCodecs,
    DeepLinkHandler? onDeepLink,
    OnDidInitialize? onDidInitialize,
    RestorationDataValidator? restorationDataValidator,
    LocationErrorPageBuilder? errorBuilder,
  }) {
    final delegate = KRouterDelegate(
      initialLocation: initialLocation,
      onDidInitialize: onDidInitialize,
      errorBuilder: errorBuilder,
    );
    final parser = KRouteInformationParser(
      delegate: delegate,
      locationCodecs: locationCodecs,
      restorationDataValidator: restorationDataValidator,
    );
    final provider = KRouteInformationProvider(
      delegate: delegate,
      initialRouteInformation: RouteInformation(
        uri: delegate.currentConfiguration.leafActiveItem.location.uri,
        state: delegate.currentConfiguration,
      ),
      deepLinkHandler: onDeepLink,
    );
    final initialUri = WidgetsFlutterBinding.ensureInitialized().platformDispatcher.defaultRouteName;
    if (initialUri != '/' && onDeepLink != null) {
      provider.didPushRouteInformation(RouteInformation(
        uri: Uri.parse(initialUri),
      )).ignore();
    }
    return KRouterConfig._(
      routeInformationProvider: provider,
      routeInformationParser: parser,
      routerDelegate: delegate,
      backButtonDispatcher: RootBackButtonDispatcher(),
    );
  }

  KRouterConfig._({
    required KRouteInformationProvider super.routeInformationProvider,
    required KRouteInformationParser super.routeInformationParser,
    required KRouterDelegate super.routerDelegate,
    required RootBackButtonDispatcher super.backButtonDispatcher,
  });

  @override
  KRouteInformationProvider get routeInformationProvider => super.routeInformationProvider! as KRouteInformationProvider;
  @override
  KRouteInformationParser get routeInformationParser => super.routeInformationParser! as KRouteInformationParser;
  @override
  KRouterDelegate get routerDelegate => super.routerDelegate as KRouterDelegate;
  @override
  RootBackButtonDispatcher get backButtonDispatcher => super.backButtonDispatcher! as RootBackButtonDispatcher;

  /// Dispose this router and it's associated resources.
  void dispose() {
    routeInformationProvider.dispose();
    routerDelegate.dispose();
  }
}
