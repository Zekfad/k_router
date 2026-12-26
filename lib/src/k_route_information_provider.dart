import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'deep_link_result.dart';
import 'k_router_delegate.dart';
import 'location_stack.dart';


/// K Router information provider propagates platform route changes (deep links
/// and browser navigation) to router delegate.
class KRouteInformationProvider extends PlatformRouteInformationProvider {
  /// @nodoc
  @internal
  KRouteInformationProvider({
    required this.delegate,
    required super.initialRouteInformation,
    this.deepLinkHandler,
  });

  /// K Router delegate.
  final KRouterDelegate delegate;

  /// Deep link handler.
  ///
  /// If none provided deep linking functionality is disabled and all deep links
  /// are ignored.
  final DeepLinkHandler? deepLinkHandler;

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) {
    if (routeInformation.state == null) {
      // deep link handling
      if (deepLinkHandler case final handler?) {
        // wait for initialization and state restoration before processing deep link
        if (!delegate.isInitialized) {
          return delegate.initializer.then((_) => super.didPushRouteInformation(
            _handleDeepLinkUri(delegate, handler, routeInformation.uri)
          ));
        } else {
          return super.didPushRouteInformation(
            _handleDeepLinkUri(delegate, handler, routeInformation.uri)
          );
        }
      }
      return SynchronousFuture(false);
    }
    return super.didPushRouteInformation(routeInformation);
  }

  RouteInformation _handleDeepLinkUri(
    KRouterDelegate delegate,
    DeepLinkHandler handler,
    Uri uri,
  ) => RouteInformation(
    uri: uri,
    state: switch (handler(uri)) {
      DeepLinkIgnore() =>
        delegate.currentConfiguration,
      DeepLinkPush(:final location) =>
        delegate.currentConfiguration..leafActiveItem.stack.pushLocation(location)
          .$2.catchError(LocationStack.popErrorHandler).ignore(),
      DeepLinkPushToRoot(:final location) =>
        delegate.currentConfiguration..pushLocation(location)
          .$2.catchError(LocationStack.popErrorHandler).ignore(),
      DeepLinkReplaceStack(:final location) =>
        LocationStack.initial(location),
    },
  );
}
