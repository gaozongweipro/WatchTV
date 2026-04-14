import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/channel_provider.dart';
import '../models/channel.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'video_player_screen.dart';

class MyChannelsScreen extends StatefulWidget {
  const MyChannelsScreen({super.key});

  @override
  State<MyChannelsScreen> createState() => _MyChannelsScreenState();
}

class _MyChannelsScreenState extends State<MyChannelsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkSourcesAndLoad();
    });
  }

  Future<void> _checkSourcesAndLoad() async {
    final provider = context.read<ChannelProvider>();
    final hasSources = await provider.hasSources();

    if (!hasSources && mounted) {
      _showNoSourcesDialog();
    }

    await provider.loadFavorites();
  }

  void _showNoSourcesDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('提示'),
        content: const Text('暂未配置播放源，请先在源管理中添加播放源'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushNamed(context, '/sources');
            },
            child: const Text('去添加'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '我的频道',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          Consumer<ChannelProvider>(
            builder: (context, provider, child) {
              return IconButton(
                icon: provider.isSyncing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync),
                tooltip: provider.isSyncing ? '同步中...' : '同步频道',
                onPressed: provider.isSyncing
                    ? null
                    : () {
                        provider.syncFromSources();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('正在同步频道...')),
                        );
                      },
              );
            },
          ),
        ],
      ),
      body: Consumer<ChannelProvider>(
        builder: (context, provider, child) {
          if (provider.favorites.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.favorite_border,
                    size: 64,
                    color: Colors.grey[300],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '暂无收藏频道',
                    style: TextStyle(fontSize: 16, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '在频道列表中点击 ❤️ 收藏频道\n收藏的频道会在这里显示',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                  ),
                ],
              ),
            );
          }

          return Column(
            children: [
              if (provider.isSyncing)
                LinearProgressIndicator(
                  backgroundColor: Colors.grey[200],
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Theme.of(context).primaryColor,
                  ),
                ),
              Expanded(
                child: ListView.separated(
                  itemCount: provider.favorites.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final favorite = provider.favorites[index];
                    return FavoriteListTile(favorite: favorite);
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class FavoriteListTile extends StatelessWidget {
  final FavoriteChannel favorite;

  const FavoriteListTile({super.key, required this.favorite});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Channel?>(
      future: context.read<ChannelProvider>().getFavoriteChannel(favorite),
      builder: (context, snapshot) {
        final channel = snapshot.data;
        final isAvailable = channel != null && channel.isAvailable;

        return ListTile(
          leading: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _buildLogo(channel?.logo ?? favorite.logo),
            ),
          ),
          title: Text(
            favorite.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isAvailable ? Colors.green[50] : Colors.red[50],
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: isAvailable ? Colors.green : Colors.red,
                    width: 0.5,
                  ),
                ),
                child: Text(
                  isAvailable ? '可用' : '不可用',
                  style: TextStyle(
                    fontSize: 10,
                    color: isAvailable ? Colors.green[700] : Colors.red[700],
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  favorite.group,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ),
            ],
          ),
          trailing: IconButton(
            icon: const Icon(Icons.favorite, color: Colors.red),
            onPressed: () {
              context.read<ChannelProvider>().removeFavorite(favorite.id!);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('已取消收藏: ${favorite.name}')),
              );
            },
          ),
          onTap: () {
            if (channel != null) {
              // 播放频道
              final provider = context.read<ChannelProvider>();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => VideoPlayerScreen(
                    channel: channel,
                    playlist: provider.channels,
                  ),
                ),
              );
            } else {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('该频道暂无可用源')));
            }
          },
        );
      },
    );
  }

  Widget _buildLogo(String logoUrl) {
    if (logoUrl.isEmpty) {
      return const Icon(Icons.tv, color: Colors.grey);
    }

    return CachedNetworkImage(
      imageUrl: logoUrl,
      fit: BoxFit.contain,
      httpHeaders: const {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      },
      placeholder: (context, url) => const Icon(Icons.tv, color: Colors.grey),
      errorWidget: (context, url, error) =>
          const Icon(Icons.tv, color: Colors.grey),
    );
  }
}
