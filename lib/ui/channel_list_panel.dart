import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/channel_provider.dart';
import '../models/channel.dart';
import '../services/epg_service.dart';
import 'channel_button_widget.dart';

/// 频道列表侧滑面板组件
class ChannelListPanel extends StatefulWidget {
  final double panelWidth;
  final Channel? currentChannel;
  final void Function(Channel channel) onChannelTap;
  final VoidCallback onClose;

  const ChannelListPanel({
    super.key,
    required this.panelWidth,
    required this.currentChannel,
    required this.onChannelTap,
    required this.onClose,
  });

  @override
  State<ChannelListPanel> createState() => _ChannelListPanelState();
}

class _ChannelListPanelState extends State<ChannelListPanel> {
  final TextEditingController _searchController = TextEditingController();
  final EpgService _epgService = EpgService();
  String _searchQuery = '';
  String _selectedGroup = 'All';

  // EPG 缓存（频道名 -> 节目名）
  final Map<String, String> _epgCache = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 异步加载 EPG 节目信息
  Future<String?> _getEpgTitle(String channelName) async {
    if (_epgCache.containsKey(channelName)) {
      return _epgCache[channelName];
    }
    final program = await _epgService.getCurrentProgram(channelName);
    if (program != null && mounted) {
      setState(() {
        _epgCache[channelName] = program.title;
      });
      return program.title;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onClose,
      child: Container(
        color: Colors.black.withValues(alpha: 0.3),
        child: Row(
          children: [
            Expanded(child: Container()),
            // 频道列表面板
            GestureDetector(
              onTap: () {}, // 防止点击穿透
              child: Container(
                width: widget.panelWidth,
                height: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF2d2d2d).withValues(alpha: 0.92),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                  ),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    // 搜索框
                    _buildSearchBar(),
                    // 分组筛选
                    _buildGroupFilter(),
                    // 频道列表
                    Expanded(child: _buildChannelList()),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: SizedBox(
        height: 38,
        child: TextField(
          controller: _searchController,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: InputDecoration(
            hintText: '搜索频道...',
            hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
            prefixIcon: const Icon(
              Icons.search,
              color: Colors.white38,
              size: 18,
            ),
            filled: true,
            fillColor: const Color(0xFF1a1a1a),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide.none,
            ),
            contentPadding: EdgeInsets.zero,
          ),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
      ),
    );
  }

  Widget _buildGroupFilter() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Consumer<ChannelProvider>(
        builder: (context, provider, child) {
          final groups = ['All', ...provider.getChannelGroups()];
          return SizedBox(
            height: 34,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF1a1a1a),
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedGroup,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF2d2d2d),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: groups.map((g) {
                    return DropdownMenuItem(
                      value: g,
                      child: Text(g == 'All' ? '全部分组' : g),
                    );
                  }).toList(),
                  onChanged: (v) => setState(() => _selectedGroup = v!),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildChannelList() {
    return Consumer<ChannelProvider>(
      builder: (context, provider, child) {
        final channels = provider.getFilteredChannels(
          searchQuery: _searchQuery,
          selectedGroup: _selectedGroup,
        );

        if (channels.isEmpty) {
          return const Center(
            child: Text(
              '没有找到频道',
              style: TextStyle(color: Colors.white54, fontSize: 14),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          itemCount: channels.length,
          itemBuilder: (context, index) {
            final channel = channels[index];
            final isCurrent = widget.currentChannel?.id == channel.id;
            final number = index + 1;

            // 异步加载 EPG
            if (!_epgCache.containsKey(channel.name)) {
              _getEpgTitle(channel.name);
            }
            final epgTitle = _epgCache[channel.name];

            return _buildChannelItem(
              channel,
              number,
              isCurrent,
              epgTitle,
              provider,
            );
          },
        );
      },
    );
  }

  Widget _buildChannelItem(
    Channel channel,
    int number,
    bool isCurrent,
    String? epgTitle,
    ChannelProvider provider,
  ) {
    return ChannelButtonWidget(
      channel: channel,
      number: number,
      isCurrent: isCurrent,
      epgTitle: epgTitle,
      isFavorite: provider.isChannelFavorite(channel),
      onTap: () => widget.onChannelTap(channel),
      onFavoriteToggle: () {
        // 切换收藏状态
        provider.toggleFavorite(channel);
      },
    );
  }
}
