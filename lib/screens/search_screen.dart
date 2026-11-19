import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../data/catalog.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import '../widgets/room_card.dart';

/// Search across hosts and live rooms via ApiService.search.
/// Before typing: popular category chips (real catalogue). While
/// typing: debounced loading. No results: honest empty state.
class SearchScreen extends StatefulWidget {
  final void Function(LiveRoom) onOpenRoom;
  final void Function(Host) onOpenHost;
  const SearchScreen({super.key, required this.onOpenRoom, required this.onOpenHost});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  bool _failed = false;
  bool _searched = false;
  List<Host> _hosts = [];
  List<LiveRoom> _rooms = [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (v.trim().isEmpty) {
      setState(() {
        _searched = false;
        _hosts = [];
        _rooms = [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(v.trim()));
  }

  Future<void> _run(String q) async {
    setState(() {
      _searching = true;
      _failed = false;
    });
    final r = await ApiService.search(q);
    if (!mounted) return;
    setState(() {
      _searching = false;
      _searched = true;
      if (r.isSuccess && r.data != null) {
        _hosts = r.data!.hosts;
        _rooms = r.data!.rooms;
        _failed = false;
      } else {
        _failed = true;
        _hosts = [];
        _rooms = [];
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).pop()),
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          onChanged: _onChanged,
          decoration: InputDecoration(
            hintText: 'Search hosts, shows…',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 19),
                    onPressed: () {
                      _controller.clear();
                      _onChanged('');
                    },
                  ),
          ),
        ),
        actions: const [SizedBox(width: 10)],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (!_searched && !_searching) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(title: 'Popular categories'),
            const SizedBox(height: 14),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: AppData.browseCategories.map((c) {
                return Pressable(
                  onTap: () {
                    _controller.text = c.name;
                    _run(c.name);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border), boxShadow: AppShadows.card),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(c.icon, size: 16, color: AppColors.primary),
                        const SizedBox(width: 7),
                        Text(c.name, style: ts(13, FontWeight.w700, AppColors.textPrimary)),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 30),
            const EmptyStateView(
              icon: Icons.search_rounded,
              title: 'Search Mizo Live',
              subtitle: 'Find hosts by name and live shows by title. Results appear as soon as content is live.',
              iconSize: 54,
            ),
          ],
        ),
      );
    }
    if (_searching) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    if (_failed) {
      return EmptyStateView(icon: Icons.wifi_off_rounded, title: 'Search failed', subtitle: 'Something went wrong. Please try again.', actionLabel: 'Retry', onAction: () => _run(_controller.text.trim()));
    }
    if (_hosts.isEmpty && _rooms.isEmpty) {
      return EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        subtitle: 'Nothing matches "${_controller.text.trim()}" yet. Try a different name or category.',
      );
    }
    return CustomScrollView(
      slivers: [
        if (_hosts.isNotEmpty) ...[
          const SliverToBoxAdapter(
            child: Padding(padding: EdgeInsets.fromLTRB(18, 16, 18, 6), child: SectionHeader(title: 'Hosts')),
          ),
          SliverList.builder(
            itemCount: _hosts.length,
            itemBuilder: (context, i) {
              final h = _hosts[i];
              return FadeSlideIn(
                index: i,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                  leading: AvatarCircle(host: h, size: 46, ring: true),
                  title: Row(
                    children: [
                      Flexible(child: Text(h.name, style: ts(14.5, FontWeight.w800, AppColors.textPrimary), overflow: TextOverflow.ellipsis)),
                      if (h.verified) ...[const SizedBox(width: 5), const VerifiedTick(size: 15)],
                    ],
                  ),
                  subtitle: Text('${h.username} • ${AppData.formatCount(h.followers)} followers', style: ts(12, FontWeight.w500, AppColors.textMuted)),
                  trailing: LevelChip(level: h.level),
                  onTap: () => widget.onOpenHost(h),
                ),
              );
            },
          ),
        ],
        if (_rooms.isNotEmpty) ...[
          const SliverToBoxAdapter(
            child: Padding(padding: EdgeInsets.fromLTRB(18, 16, 18, 8), child: SectionHeader(title: 'Live now')),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.78),
              delegate: SliverChildBuilderDelegate(
                (context, i) => CardEntrance(index: i, child: LiveRoomCard(room: _rooms[i], onTap: () => widget.onOpenRoom(_rooms[i]))),
                childCount: _rooms.length,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
