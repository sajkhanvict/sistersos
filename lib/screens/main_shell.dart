import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import 'circles_screen.dart';
import 'command_center_screen.dart';
import 'home_screens.dart';
import 'journeys_screen.dart';
import 'live_map_screen.dart';
import 'profile_screen.dart';

class MainShell extends StatelessWidget {
  const MainShell({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final activeCount = state.activeAlerts.length;
    final Widget commandTab = state.focusedAlert != null
        ? CommandCenterScreen(alertId: state.focusedAlert!.id, embedded: true)
        : const LiveMapScreen(embedded: true);

    return Scaffold(
      extendBody: true,
      body: AmbientBackground(
        child: IndexedStack(
          index: state.tabIndex.clamp(0, 4),
          children: [
            const HomeTab(),
            const CirclesTab(),
            commandTab,
            const JourneysTab(),
            const ProfileTab(),
          ],
        ),
      ),
      bottomNavigationBar: _AppBottomNav(
        currentIndex: state.tabIndex,
        alertCount: activeCount,
        onTap: state.setTabIndex,
      ),
    );
  }
}

class _AppBottomNav extends StatelessWidget {
  final int currentIndex;
  final int alertCount;
  final ValueChanged<int> onTap;

  const _AppBottomNav({required this.currentIndex, required this.alertCount, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const items = [
      _NavItem('Home', Icons.home_rounded, Icons.home_outlined),
      _NavItem('Circles', Icons.diversity_3_rounded, Icons.diversity_3_outlined),
      _NavItem('Command', Icons.radar_rounded, Icons.radar_outlined),
      _NavItem('Journeys', Icons.route_rounded, Icons.route_outlined),
      _NavItem('Profile', Icons.person_rounded, Icons.person_outline_rounded),
    ];
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF17121F).withOpacity(0.97),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white.withOpacity(0.09)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.55),
              blurRadius: 26,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: _NavButton(
                  item: items[i],
                  selected: currentIndex == i,
                  badgeCount: i == 2 ? alertCount : 0,
                  onTap: () => onTap(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem {
  final String label;
  final IconData activeIcon;
  final IconData icon;

  const _NavItem(this.label, this.activeIcon, this.icon);
}

class _NavButton extends StatelessWidget {
  final _NavItem item;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  const _NavButton({
    required this.item,
    required this.selected,
    required this.badgeCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: selected ? AppColors.coral.withOpacity(0.13) : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? AppColors.coral.withOpacity(0.22) : Colors.transparent),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    selected ? item.activeIcon : item.icon,
                    size: 22,
                    color: selected ? AppColors.coralBright : AppColors.muted,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -7,
                      top: -4,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.coral,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF17121F), width: 1.5),
                        ),
                        child: Text(
                          badgeCount > 9 ? '9+' : '$badgeCount',
                          style: appText(size: 8, weight: FontWeight.w800, color: Colors.white, height: 1.1),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: appText(
                  size: 9.5,
                  weight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? AppColors.text : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
