import 'package:flutter/material.dart';
import '../screens/rewards_screen.dart';
import '../screens/wallet_screen.dart';

/// Home quick-link destinations (video issue #8).
///
/// BUG (fixed): the Home shortcut row sent Audio, PK Battle and
/// Wallet all to Discover — only Rewards opened its own screen.
/// Every link now opens its CORRECT destination. The shortcut row
/// itself was removed from Home (issue #6), but the mapping lives
/// here so any surface (empty states, deep links, future tiles)
/// resolves the same way.
enum QuickLink { audio, pkBattle, rewards, wallet }

class QuickLinks {
  QuickLinks._();

  /// Opens the correct destination for [link].
  /// Audio / PK open Discover filtered to that category; Rewards
  /// and Wallet open their own screens.
  static void open(
    BuildContext context,
    QuickLink link, {
    required void Function(String category) goDiscover,
  }) {
    switch (link) {
      case QuickLink.audio:
        goDiscover('Audio');
      case QuickLink.pkBattle:
        goDiscover('PK');
      case QuickLink.rewards:
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const RewardsScreen()),
        );
      case QuickLink.wallet:
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const WalletScreen()),
        );
    }
  }

  /// Maps a Home feed category to the Discover category that
  /// shows the same content.
  static String discoverCategoryFor(String homeCategory) {
    return switch (homeCategory) {
      'Audio' => 'Audio',
      'PK' => 'PK',
      'Music' => 'Music',
      'Chat' => 'Chat',
      _ => 'Popular',
    };
  }
}
