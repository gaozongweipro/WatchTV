import 'package:dio/dio.dart';
import '../models/channel.dart';

class M3uParserService {
  final Dio _dio = Dio();

  // 解析 M3U 文件
  Future<List<Channel>> parseFromUrl(String url) async {
    try {
      final response = await _dio.get(
        url,
        options: Options(
          responseType: ResponseType.plain,
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

      if (response.statusCode == 200) {
        return _parseContent(response.data as String);
      }
    } catch (e) {
      // 解析失败时返回空列表
    }
    return [];
  }

  // 内部解析逻辑
  List<Channel> _parseContent(String content) {
    List<Channel> channels = [];
    final lines = content.split('\n');

    String currentName = '';
    String currentLogo = '';
    String currentGroup = '';
    String currentTvgId = '';

    for (var i = 0; i < lines.length; i++) {
      String line = lines[i].trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTINF:')) {
        // 获取频道名称和 logo
        // 示例: #EXTINF:-1 tvg-id="cctv1" tvg-name="CCTV-1" tvg-logo="http://..." group-title="央视频道",CCTV-1

        // 提取 tvg-id
        RegExp tvgIdExp = RegExp(r'tvg-id="([^"]*)"');
        Match? tvgIdMatch = tvgIdExp.firstMatch(line);
        if (tvgIdMatch != null) {
          currentTvgId = tvgIdMatch.group(1) ?? '';
        } else {
          // 尝试单引号格式
          tvgIdExp = RegExp(r"tvg-id='([^']*)'");
          tvgIdMatch = tvgIdExp.firstMatch(line);
          if (tvgIdMatch != null) {
            currentTvgId = tvgIdMatch.group(1) ?? '';
          }
        }

        // 提取 logo: tvg-logo="..." 或 logo="..."
        RegExp logoExp = RegExp(r'(?:tvg-logo|logo)="([^"]*)"');
        Match? logoMatch = logoExp.firstMatch(line);
        if (logoMatch != null) {
          currentLogo = logoMatch.group(1) ?? '';
        } else {
          // 尝试单引号格式
          logoExp = RegExp(r"(?:tvg-logo|logo)='([^']*)'");
          logoMatch = logoExp.firstMatch(line);
          if (logoMatch != null) {
            currentLogo = logoMatch.group(1) ?? '';
          }
        }

        // 提取 分组: group-title="..."
        RegExp groupExp = RegExp(r'group-title="([^"]*)"');
        Match? groupMatch = groupExp.firstMatch(line);
        if (groupMatch != null) {
          currentGroup = groupMatch.group(1) ?? 'Default';
        }

        // 提取 频道名 (通常是逗号之后的文字)
        int lastComma = line.lastIndexOf(',');
        if (lastComma != -1) {
          currentName = line.substring(lastComma + 1).trim();
        } else {
          // 如果没有逗号，尝试提取 tvg-name
          RegExp nameExp = RegExp(r'tvg-name="([^"]*)"');
          Match? nameMatch = nameExp.firstMatch(line);
          if (nameMatch != null) {
            currentName = nameMatch.group(1) ?? 'Unknown';
          }
        }
      } else if (!line.startsWith('#')) {
        // 这是一行 URL
        if (currentName.isNotEmpty) {
          channels.add(
            Channel(
              tvgId: currentTvgId,
              name: currentName,
              logo: currentLogo,
              url: line,
              group: currentGroup,
            ),
          );
        }
        // 重置
        currentName = '';
        currentLogo = '';
        currentGroup = '';
        currentTvgId = '';
      }
    }
    return channels;
  }
}
