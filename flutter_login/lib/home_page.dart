import 'dart:async';

import 'package:flutter/material.dart';

import 'user/listing_detail_page.dart';
import 'user/seller_store_page.dart';

import 'api_client.dart';

import 'user/create_listing_page.dart';
import 'user/directory_page.dart';
import 'user/marketplace_api.dart';
import 'user/business_page.dart';
import 'user/orders_page.dart';
import 'user/feed_page.dart';
import 'user/map_page.dart';
import 'user/messages_page.dart';
import 'user/profile_page.dart';
import 'user/shared_widgets.dart';
import 'user/store_catalog.dart';
import 'user/workspace.dart';
import 'user_data.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.workspace,
    this.repository,
    this.initialPage = 0,
  });
  final UserWorkspace? workspace;
  final StoreRepository? repository;
  final int initialPage;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const labels = [
    'Нүүр',
    'Газрын зураг',
    'Хадгалсан',
    'Зар нэмэх',
    'Мессеж',
    'Профайл',
    'Захиалга',
    'Миний байгууллага',
  ];
  static const icons = [
    Icons.home_outlined,
    Icons.map_outlined,
    Icons.bookmark_outline,
    Icons.add_circle_outline,
    Icons.chat_bubble_outline,
    Icons.person_outline,
    Icons.receipt_long_outlined,
    Icons.storefront_outlined,
  ];
  late final UserWorkspace workspace;
  late final StoreRepository repository;
  int selected = 0;
  bool loading = true;
  Listing? mapFocus;
  String? chatFocus;
  final visited = <int>{0};
  Timer? syncTimer;
  bool loggingOut = false;
  int directoryVersion = 0;
  bool providerOrders = false;

  void openOrders({bool provider = false}) {
    setState(() => providerOrders = provider);
    navigate(6);
  }

  @override
  void initState() {
    super.initState();
    selected = widget.initialPage;
    visited.add(selected);
    workspace = widget.workspace ?? UserWorkspace(account: UserData.email);
    repository = widget.repository ?? StoreRepository();
    workspace.addListener(refresh);
    load();
    loadCategories();
    if (widget.workspace == null) {
      syncTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => workspace.load(),
      );
    }
  }

  Future<void> load() async {
    if (widget.workspace == null) await workspace.load();
    if (mounted) setState(() => loading = false);
  }

  /// Admin-managed categories; the built-in list stays if this fails.
  Future<void> loadCategories() async {
    try {
      final categories = await repository.fetchCategories();
      for (final item in categories) {
        categoryIconKeys[item.name] = item.icon;
      }
      if (mounted) {
        workspace.setCategories([for (final c in categories) c.name]);
      }
    } catch (_) {}
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    syncTimer?.cancel();
    workspace.removeListener(refresh);
    if (widget.workspace == null) workspace.dispose();
    if (widget.repository == null) repository.dispose();
    super.dispose();
  }

  void navigate(int index) => setState(() {
    selected = index;
    visited.add(index);
  });
  Future<void> logout() async {
    if (loggingOut) return;
    loggingOut = true;
    try {
      await ApiClient.instance.logout();
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      loggingOut = false;
    }
  }

  void openListing(Listing ad) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ListingDetailPage(
        listing: ad,
        repository: repository,
        workspace: workspace,
        onMap: () {
          final homeRoute = ModalRoute.of(context);
          if (homeRoute != null)
            Navigator.of(context).popUntil((route) => route == homeRoute);
          setState(() => mapFocus = ad);
          navigate(1);
        },
        onMessage: (id) {
          final homeRoute = ModalRoute.of(context);
          if (homeRoute != null)
            Navigator.of(context).popUntil((route) => route == homeRoute);
          setState(() => chatFocus = id);
          navigate(4);
        },
      ),
    ),
  );

  Widget page(int index) => switch (index) {
    0 => DirectoryPage(
      key: ValueKey('directory-$directoryVersion'),
      workspace: workspace,
      onOpen: openListing,
      onMap: () => navigate(1),
      repository: repository,
      onOrders: () => openOrders(),
      onBusiness: () => navigate(7),
    ),
    1 => UserMapPage(
      workspace: workspace,
      focus: mapFocus,
      onOpen: openListing,
      repository: repository,
    ),
    2 => SavedPage(workspace: workspace, onOpen: openListing),
    3 => CreateListingPage(
      workspace: workspace,
      onBusiness: () => navigate(7),
      onCreated: () {
        setState(() => directoryVersion++);
        navigate(0);
      },
    ),
    4 => MessagesPage(workspace: workspace, conversationId: chatFocus),
    5 => ProfilePage(
      workspace: workspace,
      onLogout: logout,
      onOpen: openListing,
      onOrders: () => openOrders(),
      onBusiness: () => navigate(7),
      onStore: workspace.api.userId == null
          ? null
          : () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SellerStorePage(
                  sellerId: workspace.api.userId!,
                  workspace: workspace,
                  repository: repository,
                  onOpen: openListing,
                ),
              ),
            ),
    ),
    6 => OrdersPage(
      key: ValueKey(providerOrders),
      initialProvider: providerOrders,
      api: MarketplaceApi(client: workspace.api),
    ),
    _ => BusinessPage(
      repository: repository,
      api: MarketplaceApi(client: workspace.api),
      onOrders: () => openOrders(provider: true),
      onChanged: () => setState(() => directoryVersion++),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Theme(
      data: Theme.of(context).copyWith(
        scaffoldBackgroundColor: const Color(0xFFF5F7FB),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFDDE3EF)),
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFE5E9F2)),
          ),
        ),
      ),
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'ХаанаВэ?',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF243A80),
          actions: [
            IconButton(
              tooltip: 'Мэдээлэл шинэчлэх',
              onPressed: () async {
                await workspace.load();
                await loadCategories();
                if (mounted) setState(() => directoryVersion++);
              },
              icon: const Icon(Icons.refresh),
            ),
            if (wide)
              Center(child: Text('Хэрэглэгчийн хэсэг · ${workspace.name}')),
            IconButton(
              tooltip: 'Миний захиалга',
              onPressed: () => openOrders(),
              icon: const Icon(Icons.receipt_long_outlined),
            ),
            PopupMenuButton<int>(
              tooltip: 'Илүү',
              onSelected: (value) {
                if (value == -1) {
                  logout();
                } else if (value == 6) {
                  openOrders();
                } else {
                  navigate(value);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 6, child: Text('Миний захиалга')),
                PopupMenuItem(
                  value: 7,
                  child: Text(
                    workspace.api.organizationId == null
                        ? 'Байгууллага бүртгүүлэх'
                        : 'Миний байгууллага',
                  ),
                ),
                const PopupMenuItem(value: 5, child: Text('Миний профайл')),
                const PopupMenuItem(value: -1, child: Text('Гарах')),
              ],
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : SafeArea(
                child: Row(
                  children: [
                    if (wide)
                      NavigationRail(
                        extended: true,
                        minExtendedWidth: 210,
                        backgroundColor: Colors.white,
                        selectedIndex: selected,
                        onDestinationSelected: navigate,
                        destinations: [
                          for (var i = 0; i < labels.length; i++)
                            NavigationRailDestination(
                              icon: Icon(icons[i]),
                              label: Text(labels[i]),
                            ),
                        ],
                      ),
                    Expanded(
                      child: Column(
                        children: [
                          if (workspace.storageError != null)
                            MaterialBanner(
                              content: Text(workspace.storageError!),
                              actions: [
                                if (!ApiClient.instance.authenticated &&
                                    widget.workspace == null)
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pushNamedAndRemoveUntil(
                                          context,
                                          '/',
                                          (_) => false,
                                        ),
                                    child: const Text('Дахин нэвтрэх'),
                                  ),
                                TextButton(
                                  onPressed: () => setState(
                                    () => workspace.storageError = null,
                                  ),
                                  child: const Text('Хаах'),
                                ),
                              ],
                            ),
                          Expanded(
                            child: IndexedStack(
                              index: selected,
                              children: [
                                for (var i = 0; i < labels.length; i++)
                                  visited.contains(i)
                                      ? KeyedSubtree(
                                          key: ValueKey(i),
                                          child: page(i),
                                        )
                                      : const SizedBox.shrink(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: selected < 6 ? selected : 5,
                onDestinationSelected: navigate,
                labelBehavior:
                    NavigationDestinationLabelBehavior.onlyShowSelected,
                destinations: [
                  for (var i = 0; i < 6; i++)
                    NavigationDestination(
                      icon: Icon(icons[i]),
                      label: labels[i],
                      tooltip: labels[i],
                    ),
                ],
              ),
      ),
    );
  }
}
