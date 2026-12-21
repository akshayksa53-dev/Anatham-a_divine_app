import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../screens/admin/admin_dashboard_screen.dart';
import '../../screens/auth/login_screen.dart';
import '../../screens/pandit/pandit_dashboard_screen.dart';
import '../../screens/user/home_screen.dart';

enum AppRoleDestination {
  login,
  clientHome,
  panditDashboard,
  adminDashboard,
}

class RoleRouter {
  static AppRoleDestination destinationFor({
    AppUser? user,
    PanditModel? unlockedPandit,
  }) {
    if (unlockedPandit != null) {
      return AppRoleDestination.panditDashboard;
    }
    if (user == null) {
      return AppRoleDestination.login;
    }
    switch (user.role) {
      case 'admin':
        return AppRoleDestination.adminDashboard;
      case 'pandit':
        return AppRoleDestination.panditDashboard;
      case 'user':
      default:
        return AppRoleDestination.clientHome;
    }
  }

  static Widget screenFor({
    AppUser? user,
    PanditModel? unlockedPandit,
  }) {
    switch (destinationFor(user: user, unlockedPandit: unlockedPandit)) {
      case AppRoleDestination.adminDashboard:
        return const AdminDashboardScreen();
      case AppRoleDestination.panditDashboard:
        return const PanditDashboardScreen();
      case AppRoleDestination.clientHome:
        return const HomeScreen();
      case AppRoleDestination.login:
        return const LoginScreen();
    }
  }
}
