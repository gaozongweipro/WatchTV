import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/channel_provider.dart';
import '../models/channel.dart';
import '../services/epg_service.dart';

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
            prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 18),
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
            child: Text('没有找到频道',
                style: TextStyle(color: Colors.white54, fontSize: 14)),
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
              channel, number, isCurrent, epgTitle, provider,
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
    return InkWell(
      onTap: () => widget.onChannelTap(channel),
      child: Container(
        height: 52,
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: isCurrent
              ? Colors.green.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            // 频道号（小字灰色）
            SizedBox(
              width: 28,
              child: Text(
                '$number',
                style: TextStyle(
                  color: isCurrent ? Colors.green.shade300 : Colors.white30,
                  fontSize: 11,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            // Logo
            _buildLogo(channel, isCurrent),
            const SizedBox(width: 8),
            // 频道名 + EPG 节目
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    channel.name,
                    style: TextStyle(
                      color: isCurrent ? Colors.green : Colors.white,
                      fontWeight:
                          isCurrent ? FontWeight.bold : FontWeight.normal,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (epgTitle != null && epgTitle.isNotEmpty)
                    Text(
                      '正在播放: $epgTitle',
                      style: TextStyle(
                        color: isCurrent
                            ? Colors.green.shade200
                            : Colors.white38,
                        fontSize: 10,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            // 右侧：收藏图标 + 可用状态
            if (provider.isChannelFavorite(channel))
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.favorite, color: Colors.red, size: 14),
              ),
            // 可用性状态圆点
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: channel.isAvailable
                    ? Colors.green
                    : Colors.red.shade400,
                boxShadow: [
                  BoxShadow(
                    color: (channel.isAvailable ? Colors.green : Colors.red)
                        .withValues(alpha: 0.4),
                    blurRadius: 3,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建频道 Logo
  Widget _buildLogo(Channel channel, bool isCurrent) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: isCurrent
            ? Colors.green.withValues(alpha: 0.2)
            : const Color(0xFF1a1a1a),
        borderRadius: BorderRadius.circular(6),
      ),
      child: channel.logo.isNotEmpty
          ? ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: CachedNetworkImage(
                imageUrl: channel.logo,
                fit: BoxFit.cover,
                memCacheWidth: 64,
                memCacheHeight: 64,
                httpHeaders: const {
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 11) AppleWebKit/537.36',
                  'Referer': '',
                },
                placeholder: (_, __) => _buildLogoFallback(channel, isCurrent),
                errorWidget: (_, __, ___) =>
                    _buildLogoFallback(channel, isCurrent),
              ),
            )
          : _buildLogoFallback(channel, isCurrent),
    );
  }

  /// Logo 加载失败时的回退显示
  Widget _buildLogoFallback(Channel channel, bool isCurrent) {
    // 取频道名首字作为缩略
    final initial = channel.name.isNotEmpty ? channel.name[0] : '?';
    return Center(
      child: Text(
        initial,
        style: TextStyle(
          color: isCurrent ? Colors.green : Colors.white54,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
