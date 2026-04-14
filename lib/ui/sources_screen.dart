import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/channel.dart';
import '../providers/channel_provider.dart';
import 'subscribe_dialog.dart';

class M3uSourcesScreen extends StatefulWidget {
  const M3uSourcesScreen({super.key});

  @override
  State<M3uSourcesScreen> createState() => _M3uSourcesScreenState();
}

class _M3uSourcesScreenState extends State<M3uSourcesScreen> {
  List<M3uSource> _sources = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSources();
  }

  Future<void> _loadSources() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final provider = context.read<ChannelProvider>();
      final sources = await provider.getSources();
      if (mounted) {
        setState(() => _sources = sources);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('加载源失败: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// 添加源对话框
  void _addSource() {
    final nameController = TextEditingController();
    final urlController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '添加 M3U 播放源',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '例如: 我的视频列表',
              ),
            ),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(
                labelText: 'M3U 链接 URL',
                hintText: 'http://.../playlist.m3u',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty &&
                  urlController.text.isNotEmpty) {
                final provider = context.read<ChannelProvider>();
                await provider.addSource(
                  M3uSource(name: nameController.text, url: urlController.text),
                );
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadSources();
                }
              }
            },
            child: const Text('添加'),
          ),
        ],
      ),
    );
  }

  /// 编辑源对话框
  void _editSource(M3uSource source) {
    final nameController = TextEditingController(text: source.name);
    final urlController = TextEditingController(text: source.url);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '编辑 M3U 播放源',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '例如: 我的视频列表',
              ),
            ),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(
                labelText: 'M3U 链接 URL',
                hintText: 'http://.../playlist.m3u',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              if (nameController.text.isNotEmpty &&
                  urlController.text.isNotEmpty) {
                final provider = context.read<ChannelProvider>();
                await provider.updateSource(
                  M3uSource(
                    id: source.id,
                    name: nameController.text,
                    url: urlController.text,
                  ),
                );
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadSources();
                }
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  /// 单个源刷新
  Future<void> _refreshSingleSource(M3uSource source) async {
    final provider = context.read<ChannelProvider>();
    await provider.syncSingleSource(source);
    if (mounted) _loadSources();
  }

  /// 批量刷新所有源
  Future<void> _refreshAllSources() async {
    final provider = context.read<ChannelProvider>();
    await provider.syncFromSources();
    if (mounted) _loadSources();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
      appBar: AppBar(
        title: const Text('源管理'),
        actions: [
          // 全部刷新按钮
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
                tooltip: '全部刷新',
                onPressed: provider.isSyncing ? null : _refreshAllSources,
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            builder: (context) => Wrap(
              children: [
                ListTile(
                  leading: const Icon(Icons.subscriptions_rounded),
                  title: const Text('通过 M3U 链接批量导入'),
                  onTap: () {
                    Navigator.pop(context);
                    showDialog(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => const SubscribeDialog(),
                    ).then((_) => _loadSources());
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: const Text('手动添加单个频道'),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(context, '/add-channel');
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.source_rounded),
                  title: const Text('添加 M3U 源'),
                  onTap: () {
                    Navigator.pop(context);
                    _addSource();
                  },
                ),
              ],
            ),
          );
        },
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          // 同步/验证进度条
          _buildProgressBar(),
          // 源列表
          Expanded(child: _buildSourceList()),
        ],
      ),
    ),
    );
  }

  /// 构建同步和验证进度条
  Widget _buildProgressBar() {
    return Consumer<ChannelProvider>(
      builder: (context, provider, child) {
        // 同步进度
        if (provider.isSyncing) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: Colors.blue.shade50,
            child: Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    provider.syncInfo,
                    style: TextStyle(fontSize: 13, color: Colors.blue.shade700),
                  ),
                ),
              ],
            ),
          );
        }

        // 验证进度
        if (provider.isValidating) {
          final progress = provider.validateTotal > 0
              ? provider.validatedCount / provider.validateTotal
              : 0.0;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: Colors.orange.shade50,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 16,
                      color: Colors.orange.shade700,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        provider.validateInfo,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.orange.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // 验证进度条
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.orange.shade100,
                    valueColor: AlwaysStoppedAnimation(Colors.orange.shade400),
                    minHeight: 4,
                  ),
                ),
              ],
            ),
          );
        }

        // 显示上次同步结果
        if (provider.syncInfo.isNotEmpty) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.green.shade50,
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 16,
                  color: Colors.green.shade700,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    provider.syncInfo,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.green.shade700,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  /// 构建源列表
  Widget _buildSourceList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_sources.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.source_rounded, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              '暂无播放源',
              style: TextStyle(fontSize: 16, color: Colors.grey[500]),
            ),
            const SizedBox(height: 8),
            Text(
              '点击右下角 + 添加播放源\n然后同步获取频道',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey[400]),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: _sources.length,
      itemBuilder: (context, index) {
        final source = _sources[index];
        return _buildSourceItem(source);
      },
    );
  }

  /// 构建单个源列表项
  Widget _buildSourceItem(M3uSource source) {
    return Consumer<ChannelProvider>(
      builder: (context, provider, child) {
        final isBusy = provider.isSyncing;

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: ListTile(
            leading: const Icon(Icons.source_rounded),
            title: Text(
              source.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  source.url,
                  style: const TextStyle(fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
                if (source.lastUpdate != null)
                  Text(
                    '上次更新: ${_formatDate(source.lastUpdate!)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                    ),
                  ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 单个源刷新按钮
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.green),
                  tooltip: '刷新此源',
                  onPressed: isBusy
                      ? null
                      : () => _refreshSingleSource(source),
                ),
                // 编辑按钮
                IconButton(
                  icon: const Icon(Icons.edit, color: Colors.blue),
                  onPressed: () => _editSource(source),
                ),
                // 删除按钮
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _confirmDeleteSource(source),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 确认删除源
  Future<void> _confirmDeleteSource(M3uSource source) async {
    final provider = Provider.of<ChannelProvider>(context, listen: false);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认删除'),
        content: Text('确定要删除播放源 "${source.name}" 吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirm == true) {
      await provider.deleteSource(source.id!);
      if (mounted) _loadSources();
    }
  }

  /// 格式化日期
  String _formatDate(DateTime date) {
    return '${date.month}/${date.day} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }
}
