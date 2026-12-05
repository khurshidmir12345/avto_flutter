import 'package:flutter/material.dart';
import '../screens/main_screen.dart';
import '../screens/auth/auth_check_screen.dart';
import '../screens/auth/phone_auth_screen.dart';
import '../screens/listings/create_elon_screen.dart';
import '../screens/listings/my_elonlar_screen.dart';
import '../screens/chat/chat_list_screen.dart';
import '../screens/profile/balance_history_screen.dart';
import '../screens/profile/change_password_screen.dart';
import '../screens/profile/telegram_link_screen.dart';
import '../screens/profile/balance_topup_screen.dart';
import '../screens/profile/about_screen.dart';
import '../screens/profile/my_advertisements_screen.dart';
import '../screens/profile/blocked_users_screen.dart';
import '../screens/profile/create_advertisement_screen.dart';
import '../screens/profile/user_telegram_channels_screen.dart';
import '../screens/profile/user_telegram_channel_setup_screen.dart';
import '../screens/profile/favorites_screen.dart';

class AppRoutes {
  static const home = '/';
  static const authCheck = '/auth-check';
  static const login = '/login';
  static const register = '/register';
  static const otp = '/otp';
  static const createElon = '/create-elon';
  static const myElonlar = '/my-elonlar';
  static const chatList = '/chat-list';
  static const changePassword = '/change-password';
  static const balanceHistory = '/balance-history';
  static const balanceTopup = '/balance-topup';
  static const telegramLink = '/telegram-link';
  static const about = '/about';
  static const myAdvertisements = '/my-advertisements';
  static const createAdvertisement = '/create-advertisement';
  static const blockedUsers = '/blocked-users';
  static const userTelegramChannels = '/user-telegram-channels';
  static const userTelegramChannelSetup = '/user-telegram-channel-setup';
  static const favorites = '/favorites';

  static Map<String, WidgetBuilder> get routes {
    return {
      authCheck: (context) => const AuthCheckScreen(),
      home: (context) {
        final args = ModalRoute.of(context)?.settings.arguments;
        final tab = args is int ? args : null;
        return MainScreen(initialTab: tab);
      },
      // Yagona kirish oqimi: register/otp eski havolalar ham shu ekranga olib keladi
      login: (context) => const PhoneAuthScreen(),
      register: (context) => const PhoneAuthScreen(),
      otp: (context) => const PhoneAuthScreen(),
      createElon: (context) => const CreateElonScreen(),
      myElonlar: (context) => const MyElonlarScreen(),
      chatList: (context) => const ChatListScreen(),
      changePassword: (context) => const ChangePasswordScreen(),
      balanceHistory: (context) => const BalanceHistoryScreen(),
      balanceTopup: (context) => const BalanceTopupScreen(),
      telegramLink: (context) => const TelegramLinkScreen(),
      about: (context) => const AboutScreen(),
      myAdvertisements: (context) => const MyAdvertisementsScreen(),
      createAdvertisement: (context) => const CreateAdvertisementScreen(),
      blockedUsers: (context) => const BlockedUsersScreen(),
      userTelegramChannels: (context) => const UserTelegramChannelsScreen(),
      userTelegramChannelSetup: (context) => const UserTelegramChannelSetupScreen(),
      favorites: (context) => const FavoritesScreen(),
    };
  }
}
