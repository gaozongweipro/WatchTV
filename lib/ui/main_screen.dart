import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/channel_provider.dart';
import '../models/channel.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'video_player_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  String _filterGroup = '';
  bool _filterFavorites = false;
  bool _filterAvailable = false;
  List<Channel> _filteredChannels = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<ChannelProvider>(context, listen: false).loadChannels();
    });
  }

  void _applyFilters(List<Channel> channels) {
    _filteredChannels = channels.where((channel) {
      if (_filterGroup.isNotEmpty && channel.group != _filterGroup) {
        return false;
      }
      if (_filterFavorites && !channel.isFavorite) {
        return false;
      }
      if (_filterAvailable && !channel.isAvailable) {
        return false;
      }
      return true;
    }).toList();
  }

  void _showFilterDialog(BuildContext context, List<Channel> allChannels) {
    final groups = allChannels.map((c) => c.group).toSet().toList();
    groups.sort();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('筛选频道'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '按分组筛选:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilterChip(
                    label: const Text('全部'),
                    selected: _filterGroup.isEmpty,
                    onSelected: (selected) {
                      setDialogState(() => _filterGroup = '');
                    },
                  ),
                  ...groups.map(
                    (group) => FilterChip(
                      label: Text(group),
                      selected: _filterGroup == group,
                      onSelected: (selected) {
                        setDialogState(
                          () => _filterGroup = selected ? group : '',
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                '其他筛选:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                title: const Text('仅显示收藏'),
                value: _filterFavorites,
                onChanged: (value) {
                  setDialogState(() => _filterFavorites = value ?? false);
                },
              ),
              CheckboxListTile(
                title: const Text('仅显示可用'),
                value: _filterAvailable,
                onChanged: (value) {
                  setDialogState(() => _filterAvailable = value ?? false);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                setDialogState(() {
                  _filterGroup = '';
                  _filterFavorites = false;
                  _filterAvailable = false;
                });
              },
              child: const Text('重置'),
            ),
            TextButton(
              onPressed: () {
                setState(() {});
                Navigator.pop(context);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Watch TV',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          Consumer<ChannelProvider>(
            builder: (context, provider, child) {
              return IconButton(
                icon: const Icon(Icons.filter_list),
                tooltip: '筛选频道',
                onPressed: () {
                  _showFilterDialog(context, provider.channels);
                },
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: '重新获取频道',
            onPressed: () {
              context.read<ChannelProvider>().syncFromSources();
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('正在重新获取频道...')));
            },
          ),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(color: Theme.of(context).primaryColor),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.tv_rounded, color: Colors.white, size: 64),
                  SizedBox(height: 8),
                  Text(
                    'Watch TV',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.list_rounded),
              title: const Text('频道列表'),
              onTap: () {
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.favorite_rounded),
              title: const Text('我的频道'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/my-channels');
              },
            ),
            ListTile(
              leading: const Icon(Icons.source_rounded),
              title: const Text('播放源管理'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/sources');
              },
            ),
            const Divider(),
            const ListTile(
              title: Text(
                '版本 1.0.0 (一期功能)',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
      body: Consumer<ChannelProvider>(
        builder: (context, provider, child) {
          if (provider.channels.isEmpty && !provider.isSyncing) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.tv_off_rounded, size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 16),
                  Text(
                    '暂无频道',
                    style: TextStyle(fontSize: 16, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '请先在源管理中添加播放源\n然后点击同步按钮获取频道',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                  ),
                ],
              ),
            );
          }

          _applyFilters(provider.channels);

          return Column(
            children: [
              if (provider.isSyncing)
                LinearProgressIndicator(
                  backgroundColor: Colors.grey[200],
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Theme.of(context).primaryColor,
                  ),
                ),
              if (_filterGroup.isNotEmpty ||
                  _filterFavorites ||
                  _filterAvailable)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  color: Colors.blue[50],
                  child: Row(
                    children: [
                      const Icon(
                        Icons.filter_list,
                        size: 16,
                        color: Colors.blue,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '筛选: ${_filteredChannels.length}/${provider.channels.length} 个频道',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.blue,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _filterGroup = '';
                            _filterFavorites = false;
                            _filterAvailable = false;
                          });
                        },
                        child: const Text(
                          '清除筛选',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.blue,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: ListView.separated(
                  itemCount: _filteredChannels.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final channel = _filteredChannels[index];
                    return Dismissible(
                      key: Key(channel.id.toString()),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: Colors.red,
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      confirmDismiss: (direction) async {
                        return await showDialog(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('确认删除'),
                            content: Text('确定要删除频道 "${channel.name}" 吗？'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('取消'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text(
                                  '删除',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                      onDismissed: (direction) {
                        context.read<ChannelProvider>().deleteChannel(
                          channel.id!,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('已删除频道: ${channel.name}')),
                        );
                      },
                      child: ChannelListTile(channel: channel),
                    );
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

class ChannelListTile extends StatelessWidget {
  final Channel channel;

  const ChannelListTile({super.key, required this.channel});

  @override
  Widget build(BuildContext context) {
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
          child: channel.logo.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: channel.logo,
                  fit: BoxFit.contain,
                  httpHeaders: const {
                    'User-Agent':
                        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
                  },
                  placeholder: (context, url) =>
                      const Icon(Icons.tv, color: Colors.grey),
                  errorWidget: (context, url, error) =>
                      const Icon(Icons.tv, color: Colors.grey),
                )
              : const Icon(Icons.tv, color: Colors.grey),
        ),
      ),
      title: Text(
        channel.name,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: channel.isAvailable ? Colors.green[50] : Colors.red[50],
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: channel.isAvailable ? Colors.green : Colors.red,
                width: 0.5,
              ),
            ),
            child: Text(
              channel.isAvailable ? '可用' : '失效',
              style: TextStyle(
                fontSize: 10,
                color: channel.isAvailable
                    ? Colors.green[700]
                    : Colors.red[700],
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              channel.group,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ),
        ],
      ),
      trailing: IconButton(
        icon: Icon(
          channel.isFavorite ? Icons.favorite : Icons.favorite_border,
          color: channel.isFavorite ? Colors.red : Colors.grey,
        ),
        onPressed: () async {
          await context.read<ChannelProvider>().toggleFavorite(channel);
          // 刷新频道列表以更新收藏状态
          if (context.mounted) {
            context.read<ChannelProvider>().loadChannels();
          }
        },
      ),
      onTap: () {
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
      },
      onLongPress: () {
        // 长按删除/修改
        _showActionSheet(context);
      },
    );
  }

  void _showActionSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext context) {
        return Wrap(
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('修改频道'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(
                  context,
                  '/edit-channel',
                  arguments: channel,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('删除频道', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(context);
                context.read<ChannelProvider>().deleteChannel(channel.id!);
              },
            ),
          ],
        );
      },
    );
  }
}
