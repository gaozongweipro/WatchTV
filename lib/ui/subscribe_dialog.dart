import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/channel_provider.dart';

/// M3U 批量订阅弹窗
class SubscribeDialog extends StatefulWidget {
  const SubscribeDialog({super.key});

  @override
  State<SubscribeDialog> createState() => _SubscribeDialogState();
}

class _SubscribeDialogState extends State<SubscribeDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();

  bool _isLoading = false;
  String _statusMsg = '';
  bool _isDone = false;
  int _addedCount = 0;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _subscribe() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _statusMsg = '正在解析订阅源，请稍候...';
      _isDone = false;
    });

    final provider = context.read<ChannelProvider>();
    final result = await provider.subscribeFromM3u(
      name: _nameCtrl.text.trim(),
      url: _urlCtrl.text.trim(),
      onProgress: (msg) {
        if (mounted) setState(() => _statusMsg = msg);
      },
    );

    if (mounted) {
      setState(() {
        _isLoading = false;
        _isDone = true;
        _addedCount = result;
        _statusMsg = result > 0 ? '订阅成功！共导入 $result 个频道' : '未解析到频道，请检查链接格式';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 标题栏
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: theme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.subscriptions_rounded,
                      color: theme.primaryColor,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    '批量订阅频道',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '输入 M3U/M3U8 播放列表链接，自动获取频道名称和 Logo',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
              const SizedBox(height: 20),

              // 表单
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _nameCtrl,
                      enabled: !_isLoading,
                      decoration: InputDecoration(
                        labelText: '订阅源名称',
                        hintText: '例如：CCTV 直播源',
                        prefixIcon: const Icon(Icons.label_outline),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? '请输入订阅源名称' : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _urlCtrl,
                      enabled: !_isLoading,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        labelText: 'M3U/M3U8 链接',
                        hintText: 'https://example.com/playlist.m3u',
                        prefixIcon: const Icon(Icons.link_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return '请输入链接';
                        final uri = Uri.tryParse(v.trim());
                        if (uri == null || !uri.hasScheme) return '请输入有效的 URL';
                        return null;
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 状态提示区域
              if (_statusMsg.isNotEmpty)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: _isDone
                        ? (_addedCount > 0
                              ? Colors.green[50]
                              : Colors.orange[50])
                        : Colors.blue[50],
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _isDone
                          ? (_addedCount > 0 ? Colors.green : Colors.orange)
                          : Colors.blue[200]!,
                    ),
                  ),
                  child: Row(
                    children: [
                      if (_isLoading)
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.primaryColor,
                          ),
                        )
                      else
                        Icon(
                          _addedCount > 0
                              ? Icons.check_circle_outline
                              : Icons.info_outline,
                          size: 16,
                          color: _addedCount > 0
                              ? Colors.green[700]
                              : Colors.orange[700],
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _statusMsg,
                          style: TextStyle(
                            fontSize: 13,
                            color: _isDone
                                ? (_addedCount > 0
                                      ? Colors.green[800]
                                      : Colors.orange[800])
                                : Colors.blue[800],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 20),

              // 操作按钮
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isLoading
                          ? null
                          : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(_isDone ? '关闭' : '取消'),
                    ),
                  ),
                  if (!_isDone) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isLoading ? null : _subscribe,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 18),
                        label: Text(_isLoading ? '订阅中...' : '立即订阅'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
