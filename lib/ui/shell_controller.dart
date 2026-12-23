import 'dart:async';

import 'package:material_ui/material_ui.dart';

enum KodaTab { home, search, library }

/// Where the listener is. Each tab keeps its own stack of pages, so switching
/// tabs, or resizing between the phone and desktop layouts, loses nothing.
class ShellController extends ChangeNotifier {
  KodaTab _tab = KodaTab.home;
  bool _queueOpen = false;
  final searchFocus = FocusNode();

  final navigators = {
    for (final tab in KodaTab.values) tab: GlobalKey<NavigatorState>(),
  };
  late final Map<KodaTab, PageNames> observers = {
    for (final tab in KodaTab.values) tab: PageNames(_pagesChanged),
  };

  KodaTab get tab => _tab;

  /// The name of the page on screen, or null at the start of a tab.
  String? get page => observers[_tab]!.current;

  /// Whether the desktop layout shows the queue beside the content.
  bool get queueOpen => _queueOpen;

  void toggleQueue() {
    _queueOpen = !_queueOpen;
    notifyListeners();
  }

  /// Goes to [tab], or back to its start when it is already open. On phones,
  /// focusing the search field brings up the keyboard, so there it is optional.
  void select(KodaTab tab, {bool focusSearch = true}) {
    if (tab == _tab) {
      navigators[tab]!.currentState?.popUntil((route) => route.isFirst);
    }
    _tab = tab;
    if (tab == KodaTab.search && focusSearch) {
      // A page that isn't on screen yet can't take the focus.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) searchFocus.requestFocus();
      });
    }
    notifyListeners();
  }

  /// Opens a page on top of the current one.
  void open(Widget page, {required String name}) {
    if (this.page == name) return;
    unawaited(navigators[_tab]!.currentState!.push(_route(page, name)));
  }

  /// Opens a page from the sidebar, directly under the library.
  void openFromSidebar(Widget page, {required String name}) {
    if (_tab == KodaTab.library && this.page == name) return;
    _tab = KodaTab.library;
    unawaited(
      navigators[KodaTab.library]!.currentState!.pushAndRemoveUntil(
        _route(page, name),
        (route) => route.isFirst,
      ),
    );
    notifyListeners();
  }

  /// Handles the Android back button. Returns false when there is nothing to go
  /// back to.
  bool back() {
    final navigator = navigators[_tab]!.currentState!;
    if (navigator.canPop()) {
      navigator.pop();
    } else if (_tab != KodaTab.home) {
      select(KodaTab.home);
    } else {
      return false;
    }
    return true;
  }

  bool get canGoBack => page != null || _tab != KodaTab.home;

  static Route<void> _route(Widget page, String name) => MaterialPageRoute(
    builder: (_) => page,
    settings: RouteSettings(name: name),
  );

  // Pages can change while widgets are being built, so wait for that to finish.
  void _pagesChanged() => scheduleMicrotask(() {
    if (!_disposed) notifyListeners();
  });

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    searchFocus.dispose();
    super.dispose();
  }
}

/// Follows which page is on top of one tab.
class PageNames extends NavigatorObserver {
  PageNames(this._onChange);
  final VoidCallback _onChange;
  final List<Route<dynamic>> _pages = [];

  String? get current => _pages.length < 2 ? null : _pages.last.settings.name;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PageRoute) return;
    _pages.add(route);
    _onChange();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _remove(route);

  void _remove(Route<dynamic> route) {
    if (_pages.remove(route)) _onChange();
  }
}

class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.controller, required super.child});
  final ShellController controller;

  @override
  bool updateShouldNotify(ShellScope oldWidget) =>
      controller != oldWidget.controller;
}

extension ShellContext on BuildContext {
  ShellController get shell =>
      getInheritedWidgetOfExactType<ShellScope>()!.controller;
}
