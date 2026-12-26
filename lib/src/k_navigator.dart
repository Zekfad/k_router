import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

import 'current_location.dart';
import 'k_error_page.dart';
import 'k_router_delegate.dart';
import 'location.dart';
import 'location_error_page_builder.dart';
import 'location_pop_type.dart';
import 'location_stack.dart';
import 'location_stack_change_notification.dart';
import 'location_stack_item.dart';


@internal
const kNavigatorFactory = KNavigator._;

/// K Router navigator provides location stack controls to descendants.
class KNavigator extends InheritedWidget {
  /// @nodoc
  KNavigator._new({
    required KRouterDelegate delegate,
    required LocationStack stack,
    required this.navigatorKey,
    required String restorationScopeId,
    required bool requestFocus,
    required LocationErrorPageBuilder? errorBuilder,
    super.key,
    bool root = false,
  }) :
    _stack = stack,
    _restorationScopeId = restorationScopeId,
    super(
      child: _KNavigator(
        key: ValueKey(stack),
        delegate: delegate,
        stack: stack,
        navigatorKey: navigatorKey,
        restorationScopeId: restorationScopeId,
        errorBuilder: errorBuilder,
        root: root,
        requestFocus: requestFocus,
      ),
    );

  /// @nodoc
  factory KNavigator._({
    required KRouterDelegate delegate,
    required LocationStack stack,
    required GlobalKey<NavigatorState> navigatorKey,
    required String restorationScopeId,
    required bool requestFocus,
    required LocationErrorPageBuilder? errorBuilder,
    Key? key,
    bool root = false,
  }) => KNavigator._new(
    key: key,
    delegate: delegate,
    stack: stack,
    navigatorKey: navigatorKey,
    restorationScopeId: restorationScopeId,
    errorBuilder: errorBuilder,
    root: root,
    requestFocus: requestFocus,
  );

  /// Raw navigator key.
  ///
  /// Should only be used to compare notification levels via
  /// [LocationStackChangeNotification.navigatorKey].
  final GlobalKey<NavigatorState> navigatorKey;
  final LocationStack _stack;
  final String _restorationScopeId;

  /// Pushes new location to this navigator.
  ///
  /// {@template k_router_location_push_result}
  /// Returns opaque ID that can be used to resubscribe to route result after
  /// state restoration and [Future] that completes with result.
  ///
  /// Result of returned [Future] can be `null` even if location was popped with
  /// another value in the following cases:
  ///
  /// - Location was the last child of [ShellLocation] or [MultiLocation].
  ///   In that case pop result will be forwarded to parent.
  /// - Location was a [ShellLocation] that is a direct child of
  ///  [MultiLocation]. In that case result will be forwarded to parent.
  /// - Because removing [MultiLocation] also removes it's children, they will
  ///   be resolved with `null`.
  /// {@endtemplate}
  (int, Future<T?>) pushLocation<T>(Location<T> location) =>
    _stack.pushLocation(location);

  /// Removes current location from this navigator and pushes new location
  /// in place of it.
  ///
  /// Removed location will be resolved with `null`.
  /// For cases when you need to capture result that may came from replaced
  /// location (e.g. replacing sign-in with sign-up) consider creating shell
  /// and listening to it's result, since popping last shell item redirects pop
  /// result to shell itself.
  ///
  /// {@macro k_router_location_push_result}
  (int, Future<T?>) replaceLocation<T>(Location<T> location) {
    final result = _stack.pushLocation(location);
    final removed = _stack.activeItem!.previous!.remove();
    assert(removed, 'failed to remove previous item during replace');
    return result;
  }

  /// Try to get location result from previously retrieved opaque ID.
  ///
  /// This method allows to resubscribe to location result after state
  /// restoration.
  Future<T?>? getLocationResult<T>(int locationId) =>
    LocationStack.getLocationResult(locationId);

  /// Checks if navigator can pop current location.
  bool canPop() => navigatorKey.currentState!.canPop();

  /// Tries to pop current location of this navigator from the navigation stack.
  Future<bool> maybePop<T extends Object>([ T? result, ]) {
    _checkPopType(activeLocation, result);
    return navigatorKey.currentState!.maybePop(result);
  }

  /// Forcefully pops current location of this navigator location disregarding
  /// [Page.canPop].
  ///
  /// You must be careful when using this method because it can easily lead to
  /// irrecoverable invalid state of router.
  void forcePop<T extends Object>([ T? result, ]) {
    _checkPopType(activeLocation, result);
    return navigatorKey.currentState!.pop(result);
  }

  /// Attempts to remove [location] from it's navigator.
  ///
  /// It's considered an error to attempt removing unmounted location.
  ///
  /// Returns whether location was removed or not.
  static bool maybeRemoveLocation<T>(Location<T> location, [ T? result ]) {
    _checkPopType(location, result);
    final item = LocationStackItem.locationCache[location];
    assert(item != null, 'Unmounted location.');
    return item?.remove(result) ?? false;
  }

  /// Attempts to bring to top [location] and all of it's parents.
  ///
  /// It's considered an error to attempt removing unmounted location.
  ///
  /// Returns whether location was brought to top.
  static bool maybeBringToTopLocation<T>(Location<T> location) {
    var item = LocationStackItem.locationCache[location];
    assert(item != null, 'Unmounted location.');
    if (item == null) {
      return false;
    }
    while (item != null) {
      final LocationStackItem(:stack, :index) = item;
      if (!stack.selectChild(index)) {
        return false;
      }
      item = stack.parentItem;
    }
    return true;
  }

  static void _checkPopType(Location<Object?>? location, Object? result) {
    if (location == null) {
      return;
    }
    // check location that will actually receive result
    final targetLocation = LocationStackItem.locationCache[location]
      ?.removeTarget?.location;
    // this check is only valid for locations extended from base location
    if (
      targetLocation case final LocationPopType<Object?> activeLocation
      when !activeLocation.canPopWith(result)
    ) {
      throw ArgumentError.value(
        result,
        'result',
        'Location popped with invalid type of value: '
        'expected ${activeLocation.popType} or null, got ${result.runtimeType}',
      );
    }
  }

  /// Brings to top existing location on a given index.
  void bringToTopLocationAt(int index) {
    final result = _stack.selectChild(index);
    assert(result, 'Cannot select requested child: index is out of bounds');
  }

  /// Retrieves immediate active location of this navigator.
  Location<Object?>? get activeLocation {
    if (_stack.items.isEmpty) {
      return null;
    }
    // active item is always present for non empty stacks
    return _stack.activeItem!.location;
  }

  /// Retrieves deepest leaf active location of this navigator.
  Location<Object?>? get leafActiveLocation {
    if (_stack.items.isEmpty) {
      return null;
    }
    // active item is always present for non empty stacks
    return _stack.leafActiveItem.location;
  }

  /// Retrieves current locations stack of this navigator.
  ///
  /// Returned list is ordered by push calls which means [activeLocation] is
  /// __NOT__ always the last item.
  ///
  /// This getter is relatively expensive (required full linked list iteration)
  /// and returns snapshot of current stack.
  /// You're free to modify returned list, it wont affect routing.
  ///
  /// If you only need to check for length use [locationsStackLength] which
  /// doesn't need to iterate linked list.
  List<Location<Object?>> get locationsStack =>
    _stack.items.map((e) => e.location).toList();

  /// Retrieves length of current locations stack of this navigator.
  int get locationsStackLength => _stack.items.length;

  /// The first [Location] in stack satisfying [test], or `null` if there are
  /// none.
  Location<Object?>? firstLocationWhereOrNull(
    bool Function(Location<Object?> location) test
  ) => _stack.items.firstWhereOrNull(
    (element) => test(element.location),
  )?.location;

  /// The first [Location] whose value and index satisfies [test].
  ///
  /// Returns `null` if there are no element and index satisfying [test].
  Location<Object?>? firstLocationWhereIndexedOrNull(
    bool Function(int index, Location<Object?> location) test
  ) => _stack.items.firstWhereIndexedOrNull(
    (index, element) => test(index, element.location),
  )?.location;

  /// Returns stack path for the [location] if it is mounted.
  @experimental
  String? stackPathOf<T>(Location<T> location) {
    var item = LocationStackItem.locationCache[location];
    String? path;
    while (item != null) {
      if (path == null) {
        path = item.index.toString();
      } else {
        path = '${item.index}/$path';
      }
      item = item.stack.parentItem;
    }
    assert(path != null, 'Unmounted location.');
    return path;
  }

  /// Returns hero prefix for the [location] if it is mounted.
  ///
  /// It will end with `/*` for most of location except for shell locations that
  /// are direct descendants of multi location for which it will end with slash
  /// plus corresponding index of shell.
  ///
  /// If you want to animate hero to a specific shell in multi location, replace
  /// `*` with target shell index.
  ///
  /// Beware that Flutter allows animating hero from outer navigator to inner
  /// if it is part of the top-most route in that nested Navigator and if that
  /// route is also a PageRoute.
  ///
  /// If you expect your hero to be present twice (as top location and inside of
  /// nested navigator consider disabling [allowCrossBorders], that will make
  /// returned prefix unique to [location]'s level of nesting).
  @experimental
  String? heroPrefixFor<T>(Location<T> location, { bool allowCrossBorders = true, }) {
    var item = LocationStackItem.locationCache[location];
    assert(item != null, 'Unmounted location.');
    if (allowCrossBorders) {
      if (item == null) {
        return null;
      }
      final parent = item.stack.parentItem;
        return parent?.location is! MultiLocation
          ? '*'
        : item.index.toString();
    }
    String? path;
    while (item != null) {
      final parent = item.stack.parentItem;
      if (path == null) {
        path = parent?.location is! MultiLocation ? '*' : item.index.toString();
      } else {
        path = '${item.index}/$path';
      }
      item = parent;
    }
    return path;
  }

  /// Retrieves location that accept system back gesture such as predictive back
  /// on Android or slide on iOS.
  ///
  /// This may require expensive widget and navigation tree traversal, intended
  /// for usage inside of [PredictiveBackRoute.popGestureEnabled] which is
  /// efficiently culled by [PredictiveBackRoute.isCurrent].
  ///
  /// This should only be used between frames, not during build.
  static Location<Object?>? getPopTargetLocation(BuildContext context) {
    final leaf = of(context, listen: false, rootNavigator: true)._stack.leafActiveItem;

    // check if leaf's navigator has some blocking overlay, such as drawer.
    late Route<Object?> leafsNavigatorTopRoute;
    leaf.outerNavigatorKey.currentState!.popUntil((route) {
      leafsNavigatorTopRoute = route;
      return true;
    });
    if (leafsNavigatorTopRoute.willHandlePopInternally) {
      return leaf.location;
    }

    // popping leaf is possible, so we traverse up to nearest navigator that can
    // pop
    // may target outer shell or multi shell, and [outerNavigatorKey] is of that
    // target shell/multi shell
    var result = leaf.removeTarget?.location;
    var parentRoute = ModalRoute.of(leaf.outerNavigatorKey.currentContext!);
    while (parentRoute != null) {
      // parent route is blocked by dialog: we target it's navigator
      if (!parentRoute.isCurrent) {
        final parentNavigator = parentRoute.navigator!;
        final surroundingLocation = CurrentLocation.maybeOf(parentNavigator.context, listen: false);
        if (surroundingLocation == null) {
          // its root navigator and it doesn't have any surrounding location
          // and since it's not active it means there is a dialog in root
          // navigator
          return null;
        }
        final parentItem = LocationStackItem.locationCache[surroundingLocation]!;
        result = parentItem.removeTarget?.location;
        parentRoute = ModalRoute.of(parentItem.outerNavigatorKey.currentContext!);
      } else {
        parentRoute = ModalRoute.of(parentRoute.navigator!.context);
      }
    }
    return result;
  }

  /// Checks whether [context] is part of leaf active location of root navigator.
  ///
  /// {@template k_router_di_listen_param}
  /// If [listen] is `false` this call doesn't add change dependencies of
  /// [context].
  /// {@endtemplate}
  static bool isContextActive(BuildContext context, { bool listen = true, }) =>
    // of(context, listen: listen)._delegate.currentConfiguration.leafActiveItem
    //   .location == CurrentLocation.of(context, listen: listen);
    of(context, listen: listen, rootNavigator: true)
      .leafActiveLocation == CurrentLocation.of(context, listen: listen);

  /// Try to get [BuildContext] of shell inside of [location].
  static BuildContext? getContextOfShell(ShellLocation<Object?> location) {
    final item = LocationStackItem.locationCache[location];
    assert(item != null, 'Unmounted location.');
    // activeItem is always present, because it's impossible to create item for
    // multi location with no children
    final context = item?.shellNavigatorKey?.currentContext;
    if (context == null) {
      return null;
    }
    return (context.mounted) ? context : null;
  }

  /// Try to get [BuildContext] of active shell inside of [location].
  static BuildContext? getContextOfActiveShell(MultiLocation<Object?> location) {
    final item = LocationStackItem.locationCache[location];
    assert(item != null, 'Unmounted location.');
    // activeItem is always present, because it's impossible to create item for
    // multi location with no children
    return item?.children.activeItem!.shellNavigatorKey?.currentContext;
  }

  /// Try to get [KNavigator] from this [context].
  ///
  /// {@macro k_router_di_listen_param}
  ///
  /// {@template k_router_di_root_navigator_param}
  /// If [rootNavigator] is `true` this call returns furthest available
  /// navigator.
  /// {@endtemplate}
  static KNavigator? maybeOf(BuildContext context, {
    bool listen = true,
    bool rootNavigator = false,
  }) {
    if (!rootNavigator) {
      return listen
        ? context.dependOnInheritedWidgetOfExactType<KNavigator>()
        : context.getInheritedWidgetOfExactType<KNavigator>();
    }

    var previousAncestor = context.getElementForInheritedWidgetOfExactType<KNavigator>();
    while (previousAncestor != null) {
      Element? parent;
      previousAncestor.visitAncestorElements((element) {
        parent = element;
        return false;
      });
      final ancestor = parent?.getElementForInheritedWidgetOfExactType<KNavigator>();
      if (ancestor == null) {
        // no more elements on above available
        return (listen
          ? context.dependOnInheritedElement(previousAncestor)
          : previousAncestor.widget
        ) as KNavigator;
      }
      previousAncestor = ancestor;
    }
    return null;
  }

  /// Try to get [KNavigator] from context of shell inside of [location].
  static KNavigator? maybeOfShell(ShellLocation<Object?> location) {
    final item = LocationStackItem.locationCache[location];
    assert(item != null, 'Unmounted location.');
    return item?.shellNavigator;
  }

  /// Try to get [KNavigator] from context of active shell inside of [location].
  static KNavigator? maybeOfActiveShell(MultiLocation<Object?> location) {
    final item = LocationStackItem.locationCache[location];
    assert(item != null, 'Unmounted location.');
    return item?.children.activeItem!.shellNavigator;
  }

  /// Require [KNavigator] from this [context].
  ///
  /// {@macro k_router_di_listen_param}
  ///
  /// {@macro k_router_di_root_navigator_param}
  static KNavigator of(BuildContext context, {
    bool listen = true,
    bool rootNavigator = false,
  }) {
    final result = maybeOf(context, listen: listen, rootNavigator: rootNavigator);
    assert(result != null, 'No KNavigator found in context');
    return result!;
  }

  /// Require [KNavigator] from context of shell inside of [location].
  static KNavigator ofShell(ShellLocation<Object?> location) {
    final result = maybeOfShell(location);
    assert(result != null, 'No KNavigator found in shell context');
    return result!;
  }

  /// Require [KNavigator] from context of active shell inside of [location].
  static KNavigator ofActiveShell(MultiLocation<Object?> location) {
    final result = maybeOfActiveShell(location);
    assert(result != null, 'No KNavigator found in active shell context');
    return result!;
  }

  @override
  bool updateShouldNotify(covariant KNavigator oldWidget) =>
    !identical(oldWidget._stack, _stack) ||
    !identical(oldWidget.navigatorKey, navigatorKey) ||
    oldWidget._restorationScopeId != _restorationScopeId;

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(DiagnosticsProperty('navigatorKey', navigatorKey))
      ..add(DiagnosticsProperty('activeLocation', activeLocation))
      ..add(DiagnosticsProperty('leafActiveLocation', leafActiveLocation))
      ..add(IterableProperty('locationsStack', locationsStack))
      ..add(IntProperty('locationsStackLength', locationsStackLength))
      ..add(DiagnosticsProperty('_stack', _stack))
      ..add(StringProperty('_restorationScopeId', _restorationScopeId));
  }
}

class _KNavigator extends StatefulWidget {
  const _KNavigator({
    required this.delegate,
    required this.stack,
    required this.navigatorKey,
    required this.restorationScopeId,
    required this.errorBuilder,
    required this.root,
    required this.requestFocus,
    super.key,
  });

  final KRouterDelegate delegate;
  final LocationStack stack;
  final GlobalKey<NavigatorState> navigatorKey;
  final String restorationScopeId;
  final LocationErrorPageBuilder? errorBuilder;
  final bool root;
  final bool requestFocus;

  @override
  State<_KNavigator> createState() => _KNavigatorState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('restorationScopeId', restorationScopeId))
      ..add(DiagnosticsProperty('navigatorKey', navigatorKey))
      ..add(DiagnosticsProperty('delegate', delegate))
      ..add(DiagnosticsProperty('stack', stack))
      ..add(DiagnosticsProperty('errorBuilder', errorBuilder))
      ..add(FlagProperty('root', value: root, ifTrue: 'root', ifFalse: 'nested'))
      ..add(FlagProperty('requestFocus', value: requestFocus, ifTrue: 'autofocus on new route', ifFalse: 'no autofocus on new route'));
  }
}

class _KNavigatorState extends State<_KNavigator> {
  late final List<NavigatorObserver> _observers = [
    _KNavigatorObserver(
      didPopRoute: _didPopOrRemoveRoute,
      didRemoveRoute: _didPopOrRemoveRoute,
    ),
  ];
  HeroController? _heroController;

  var _initialized = false;

  @override
  void initState() {
    super.initState();
    if (!widget.root) {
      _heroController = HeroController();
    }
    widget.stack.navigatorKey = widget.navigatorKey;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      for (final item in widget.stack.items) {
        // only rebuild page without resetting encoding state
        item.page = null;
      }
    } else {
      _initialized = true;
    }
  }

  @override
  void didUpdateWidget(covariant _KNavigator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.root && widget.root) {
      _heroController!.dispose();
    }
    if (oldWidget.root && !widget.root) {
      _heroController = HeroController();
    }
    if (oldWidget.navigatorKey != widget.navigatorKey) {
      widget.stack.navigatorKey = widget.navigatorKey;
    }
  }

  @override
  void reassemble() {
    super.reassemble();
    // trigger rebuild for all pages during hot reload
    for (final item in widget.stack.items) {
      item.reset();
    }
    widget.stack.triggerUpdate();
  }

  @override
  void dispose() {
    _heroController?.dispose();
    widget.stack.navigatorKey = null;
    _observers.clear();
    super.dispose();
  }


  void _didRemovePage(Page<Object?> page) {
    // called when router finishes pop animation and page is gone
  }

  void _didPopOrRemoveRoute(Route<Object?> route) {
    // called right after pop is confirmed or when route is removed
    if (route.settings case final Page<Object?> page) {
      final item = widget.stack.findPage(page, recursive: true);
      if (item == null) {
        return;
      }
      if (item.remove(route.popped)) {
        item
          ..shellNavigatorKey = null
          ..shellNavigator = null;
      } else {
        // add back last item to prevent black screen
        widget.stack.triggerUpdate();
      }
    }
  }

  Page<Object?> _buildPage(BuildContext context, int index, bool isActive, LocationStackItem item) {
    try {
      return item.page ??= switch (item.location) {
        final ShellLocation<Object?> shell => shell.buildPage(
          context,
          key: ValueKey(item),
          name: shell.uri.toString(),
          restorationId: '$index#${shell.discriminator.discriminator}',
          child: currentLocationFactory(
            key: ValueKey(item),
            location: shell,
            child: shell.build(
              context,
              navigator: item.shellNavigator = kNavigatorFactory(
                key: ValueKey(item),
                delegate: widget.delegate,
                stack: item.children,
                navigatorKey: item.shellNavigatorKey
                  ??= GlobalKey(debugLabel: 'shell nested navigator ${widget.restorationScopeId}/$index'),
                restorationScopeId: '${widget.restorationScopeId}/$index',
                requestFocus: isActive,
                errorBuilder: widget.errorBuilder,
              ),
            ),
          ),
        ),
        final MultiLocation<Object?> location => location.buildPage(
          context,
          key: ValueKey(item),
          name: location.uri.toString(),
          restorationId: '$index#${location.discriminator.discriminator}',
          child: currentLocationFactory(
            key: ValueKey(item),
            location: location,
            child: _StackListener(
              delegate: widget.delegate,
              stack: item.children,
              onChange: () {
                // trigger rebuild of all shells when any of them changes
                item.reset();
                item.stack.triggerUpdate();
              },
              child: location.build(
                context,
                children: [
                  for (final (childIndex, childItem) in item.children.items.indexed)
                    RestorationScope(
                      restorationId: '${widget.restorationScopeId}/$index/$childIndex',
                      // propagate focus changes to router
                      child: _GroupFocusListener(
                        onFocus: () => item.children.selectChild(childIndex),
                        child: Listener(
                          onPointerDown: (event) => item.children.selectChild(childIndex),
                          child: currentLocationFactory(
                            key: ValueKey(childItem),
                            location: childItem.location,
                            child: (childItem.location as ShellLocation<Object?>).build(
                              context,
                              navigator: childItem.shellNavigator = kNavigatorFactory(
                                key: ValueKey(childItem),
                                delegate: widget.delegate,
                                stack: childItem.children,
                                navigatorKey: childItem.shellNavigatorKey
                                  ??= GlobalKey(debugLabel: 'multi nested navigator ${widget.restorationScopeId}/$index/$childIndex'),
                                restorationScopeId: '${widget.restorationScopeId}/$index/$childIndex',
                                errorBuilder: widget.errorBuilder,
                                requestFocus: childItem == item.children.activeItem
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        final location => location.buildPage(
          context,
          key: ValueKey(item),
          name: location.uri.toString(),
          restorationId: '$index#${location.discriminator.discriminator}',
          child: currentLocationFactory(
            key: ValueKey(item),
            location: location,
            child: location.build(context),
          ),
        ),
      };
    } catch (error, stackTrace) {
      return item.page = widget.errorBuilder?.call(
        context,
        key: ValueKey(item),
        name: item.location.uri.toString(),
        restorationId: '$index#${item.location.discriminator.discriminator}',
        error: error,
        stackTrace: stackTrace,
      ) ?? KErrorPage(
        key: ValueKey(item),
        name: item.location.uri.toString(),
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.stack.disposed) {
      // assert(false, 'Used disposed stack');
      // can happen in some cases when transition animation is triggered
      // replacing same page with it self (e.g. changing cupertino/material page
      // class)
      return const SizedBox.shrink();
    }
    final child = _StackListener(
      delegate: widget.delegate,
      stack: widget.stack,
      onChange: () {
        LocationStackChangeNotification(
          navigatorKey: widget.navigatorKey,
        ).dispatch(context);
      },
      builder: (context) {
        if (widget.stack.items.isEmpty) {
          return const SizedBox.expand();
        }
        final List<Page<Object?>> pages;
        assert(widget.stack.activeItem != null, 'no active item');
        if (widget.stack.activeItem case final active?) {
          pages = [];
          late Page<Object?> activePage;
          for (final (index, item) in widget.stack.items.indexed) {
            final isActive = item == active;
            final page = _buildPage(context, index, isActive, item);
            if (isActive) {
              activePage = page;
            } else {
              pages.add(page);
            }
          }
          pages.add(activePage);
        } else {
          pages = <Page<Object?>>[
            for (final (index, item) in widget.stack.items.indexed)
              _buildPage(context, index, true, item)
          ];
        }
        return Navigator(
          key: widget.navigatorKey,
          restorationScopeId: widget.restorationScopeId,
          requestFocus: widget.requestFocus,
          pages: pages,
          onDidRemovePage: _didRemovePage,
          observers: _observers,
        );
      },
    );
    if (_heroController case final controller?) {
      return HeroControllerScope(
        controller: controller,
        child: child,
      );
    }
    return child;
  }
}

class _KNavigatorObserver extends NavigatorObserver {
  _KNavigatorObserver({
    required this.didPopRoute,
    required this.didRemoveRoute,
  });

  void Function(Route<Object?> route) didPopRoute;
  void Function(Route<Object?> route) didRemoveRoute;

  @override
  void didPop(Route<Object?> route, Route<Object?>? previousRoute) =>
    didPopRoute(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
    didRemoveRoute(route);
}

class _StackListener extends StatefulWidget {
  const _StackListener({
    required this.delegate,
    required this.stack,
    this.onChange,
    this.builder,
    this.child,
  }) : assert((child == null) != (builder == null), 'builder or child must be specified');

  final KRouterDelegate delegate;
  final LocationStack stack;
  final VoidCallback? onChange;
  final WidgetBuilder? builder;
  final Widget? child;

  @override
  State<_StackListener> createState() => _StackListenerState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(ObjectFlagProperty.has('onChange', onChange))
      ..add(ObjectFlagProperty.has('builder', builder))
      ..add(DiagnosticsProperty('delegate', delegate))
      ..add(DiagnosticsProperty('stack', stack));
  }
}

class _StackListenerState extends State<_StackListener> {
  @override
  void initState() {
    super.initState();
    widget.stack.addListener(_didUpdateStack);
  }

  @override
  void didUpdateWidget(covariant _StackListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stack != oldWidget.stack) {
      oldWidget.stack.removeListener(_didUpdateStack);
      widget.stack.addListener(_didUpdateStack);
    }
  }

  @override
  void dispose() {
    widget.stack.removeListener(_didUpdateStack);
    super.dispose();
  }

  void _didUpdateStack() {
    if (!mounted) {
      return;
    }
    setState(() {
      // any stack update should be propagated back to router to update Uri
      // and commit restoration data
      widget.delegate.triggerUpdate();
    });
    widget.onChange?.call();
  }

  @override
  Widget build(BuildContext context) =>
    widget.child ?? widget.builder!(context);
}

class _GroupFocusListener extends StatefulWidget {
  const _GroupFocusListener({
    required this.child,
    this.onFocus,
  });

  final Widget child;
  final VoidCallback? onFocus;

  @override
  State<_GroupFocusListener> createState() => _GroupFocusListenerState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(ObjectFlagProperty.has('onFocus', onFocus));
  }
}

class _GroupFocusListenerState extends State<_GroupFocusListener> {
  FocusNode? focusNode;
  bool _focused = false;

  void setFocusNode(FocusNode? value) {
    focusNode?.removeListener(onFocusNodeChange);
    focusNode = value;
    focusNode?.addListener(onFocusNodeChange);
    onFocusNodeChange();
  }

  void onFocusNodeChange() {
    if (!mounted) {
      return;
    }
    final hasFocus = focusNode?.hasFocus ?? false;
    if (!_focused && hasFocus) {
      widget.onFocus?.call();
    }
    _focused = hasFocus;
  }

  @override
  void dispose() {
    focusNode?.removeListener(onFocusNodeChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    onFocusNodeCreated: setFocusNode,
    child: widget.child,
  );

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty('focusNode', focusNode));
  }
}

/// Navigation related utility methods for [CurrentLocation].
extension KNavigatorCurrentLocation on CurrentLocation {
  /// Bring this location top.
  ///
  /// Throws [StateError] if this location is removed from navigation stack.
  ///
  /// Check if [BuildContext] used to obtain [CurrentLocation] is mounted to
  /// prevent errors.
  void bringToTop() {
    if (!KNavigator.maybeBringToTopLocation(location)) {
      throw StateError('Invalid state: cannot bring to top unmounted location');
    }
  }

  /// Bring this location top.
  ///
  /// Throws [StateError] if this location is already removed from the
  /// navigation stack.
  ///
  /// Check if [BuildContext] used to obtain [CurrentLocation] is mounted to
  /// prevent errors.
  void remove<T>([ T? result ]) {
    if (!KNavigator.maybeRemoveLocation(location, result)) {
      throw StateError('Invalid state: cannot remove unmounted location');
    }
  }
}
