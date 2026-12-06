import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../services/analytics_service.dart';
import '../services/chat_service.dart';
import '../utils/constants.dart';
import '../utils/helpers.dart';
import '../config/routes.dart';
import 'home/home_screen.dart';
import 'listings/listings_screen.dart';
import 'profile/profile_screen.dart';
import 'chat/chat_list_screen.dart';
import 'map/map_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key, this.initialTab});

  final int? initialTab;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  late int _currentIndex;
  int? _selectedCategoryId;
  int _unreadCount = 0;
  final _chatService = ChatService();
  final _analytics = AnalyticsService();
  bool _isGuest = true;
  Timer? _unreadTimer;

  static const _tabPages = ['home', 'listings', 'map', 'profile'];
  static const _titles = ['Asosiy', "E'lonlar", 'Xarita', 'Profil'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentIndex = (widget.initialTab ?? 0).clamp(0, _tabPages.length - 1);
    _checkAuthStatus().then((_) => _refreshUnread());
    _unreadTimer = Timer.periodic(const Duration(seconds: 30), (_) => _refreshUnread());
    _analytics.trackPageView(_tabPages[_currentIndex]);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unreadTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshUnread();
  }

  void _onCategoryTap(int categoryId) {
    setState(() {
      _selectedCategoryId = categoryId;
      _currentIndex = 1;
    });
  }

  Future<void> _refreshUnread() async {
    if (_isGuest) return;
    final total = await _chatService.getUnreadTotal();
    if (mounted && total != _unreadCount) setState(() => _unreadCount = total);
  }

  Future<void> _checkAuthStatus() async {
    final loggedIn = await isLoggedIn();
    if (mounted) setState(() => _isGuest = !loggedIn);
  }

  Future<void> _onTabTap(int index) async {
    if (index == 3 && _isGuest) {
      await requireAuth(context, message: 'Profil uchun avval ro\'yxatdan o\'ting.');
      await _checkAuthStatus();
      if (_isGuest) return;
    }

    setState(() {
      _currentIndex = index;
      if (index != 1) _selectedCategoryId = null;
    });
    _analytics.trackPageView(_tabPages[index]);
  }

  Future<void> _openChats() async {
    if (_isGuest) {
      await requireAuth(context, message: 'Yozishmalar uchun avval ro\'yxatdan o\'ting.');
      await _checkAuthStatus();
      if (_isGuest) return;
    }
    if (!mounted) return;
    _analytics.trackPageView('chat');
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChatListScreen(onRefresh: _refreshUnread)),
    );
    _refreshUnread();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_currentIndex]),
        automaticallyImplyLeading: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: 'Yozishmalar',
              onPressed: _openChats,
              icon: _buildChatIcon(),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          HomeScreen(
            onCategoryTap: _onCategoryTap,
            onOpenListings: () => _onTabTap(1),
            onOpenMap: () => _onTabTap(2),
          ),
          ListingsScreen(categoryId: _selectedCategoryId),
          // Xarita faqat birinchi ochilganda yaratiladi (MapKit yengil ishga tushsin)
          _currentIndex == 2 || _mapOpened ? _buildMap() : const SizedBox.shrink(),
          _isGuest
              ? _buildGuestPlaceholder(
                  icon: PhosphorIconsRegular.userCircle,
                  title: 'Profil',
                  description: "Profildan foydalanish uchun ro'yxatdan o'ting",
                )
              : const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onTabTap,
        items: [
          const BottomNavigationBarItem(
            icon: PhosphorIcon(PhosphorIconsRegular.house, size: 24),
            activeIcon: PhosphorIcon(PhosphorIconsFill.house, size: 24),
            label: 'Asosiy',
          ),
          const BottomNavigationBarItem(
            icon: PhosphorIcon(PhosphorIconsRegular.car, size: 24),
            activeIcon: PhosphorIcon(PhosphorIconsFill.car, size: 24),
            label: "E'lonlar",
          ),
          const BottomNavigationBarItem(
            icon: PhosphorIcon(PhosphorIconsRegular.mapTrifold, size: 24),
            activeIcon: PhosphorIcon(PhosphorIconsFill.mapTrifold, size: 24),
            label: 'Xarita',
          ),
          BottomNavigationBarItem(
            icon: _isGuest
                ? PhosphorIcon(PhosphorIconsRegular.userPlus, size: 24)
                : const PhosphorIcon(PhosphorIconsRegular.user, size: 24),
            activeIcon: _isGuest
                ? PhosphorIcon(PhosphorIconsFill.userPlus, size: 24)
                : const PhosphorIcon(PhosphorIconsFill.user, size: 24),
            label: _isGuest ? 'Kirish' : 'Profil',
          ),
        ],
      ),
    );
  }

  bool _mapOpened = false;
  Widget? _mapWidget;

  Widget _buildMap() {
    _mapOpened = true;
    return _mapWidget ??= const MapScreen();
  }

  Widget _buildGuestPlaceholder({
    required IconData icon,
    required String title,
    required String description,
  }) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: PhosphorIcon(icon, size: 40, color: AppColors.primary),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pushNamed(context, AppRoutes.login),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Kirish',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatIcon() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const PhosphorIcon(PhosphorIconsRegular.chatCircleDots, size: 26),
        if (_unreadCount > 0)
          Positioned(
            top: -5,
            right: -7,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.error,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Theme.of(context).appBarTheme.backgroundColor ?? Colors.white, width: 1.5),
              ),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              child: Text(
                _unreadCount > 99 ? '99+' : '$_unreadCount',
                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}
