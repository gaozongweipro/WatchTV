import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/channel_provider.dart';
import '../models/channel.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'subscribe_dialog.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<ChannelProvider>(context, listen: false).loadChannels();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Watch TV', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          // 订阅按钮：通过 M3U 链接批量导入频道
          IconButton(
            icon: const Icon(Icons.subscriptions_rounded),
            tooltip: '订阅 M3U 播放源',
            onPressed: () {
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) => const SubscribeDialog(),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: '同步已订阅的源',
            onPressed: () {
              context.read<ChannelProvider>().syncFromSources();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('正在手动同步播放源...'))
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '手动添加单个频道',
            onPressed: () {
              Navigator.pushNamed(context, '/add-channel');
            },
          ),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor,
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.tv_rounded, color: Colors.white, size: 64),
                  SizedBox(height: 8),
                  Text('Watch TV', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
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
              leading: const Icon(Icons.source_rounded),
              title: const Text('播放源管理'),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/sources');
              },
            ),
            const Divider(),
            const ListTile(
              title: Text('版本 1.0.0 (一期功能)', style: TextStyle(color: Colors.grey, fontSize: 12)),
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
                  Text('暂无频道', style: TextStyle(fontSize: 16, color: Colors.grey[500])),
                  const SizedBox(height: 8),
                  Text(
                    '点击右上角 订阅 批量导入\n或点击 + 手动添加单个频道',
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
                  valueColor: AlwaysStoppedAnimation<Color>(Theme.of(context).primaryColor),
                ),
              Expanded(
                child: ListView.separated(
                  itemCount: provider.channels.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final channel = provider.channels[index];
                    return ChannelListTile(channel: channel);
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
                  placeholder: (context, url) => const Icon(Icons.tv, color: Colors.grey),
                  errorWidget: (context, url, error) => const Icon(Icons.tv, color: Colors.grey),
                )
              : const Icon(Icons.tv, color: Colors.grey),
        ),
      ),
      title: Text(channel.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: channel.isAvailable ? Colors.green[50] : Colors.red[50],
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: channel.isAvailable ? Colors.green : Colors.red, width: 0.5),
            ),
            child: Text(
              channel.isAvailable ? '可用' : '失效',
              style: TextStyle(
                fontSize: 10,
                color: channel.isAvailable ? Colors.green[700] : Colors.red[700],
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
        onPressed: () {
          context.read<ChannelProvider>().toggleFavorite(channel);
        },
      ),
      onTap: () {
        // 点击列表项的处理，一期主要渲染
        // 可以展示更多信息或者播放 (二期功能)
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
                Navigator.pushNamed(context, '/edit-channel', arguments: channel);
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
