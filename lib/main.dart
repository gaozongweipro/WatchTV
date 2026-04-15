import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'providers/channel_provider.dart';
import 'ui/main_screen.dart';
import 'ui/add_edit_channel_screen.dart';
import 'ui/sources_screen.dart';
import 'ui/my_channels_screen.dart';
import 'models/channel.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 全局错误处理
  FlutterError.onError = (FlutterErrorDetails details) {
    debugPrint('Flutter Error: ${details.exception}');
    debugPrint('Stack trace: ${details.stack}');
    // 在 release 模式下，可以将错误发送到崩溃报告服务
    if (kReleaseMode) {
      // FlutterError.dumpErrorToConsole(details);
    } else {
      FlutterError.dumpErrorToConsole(details);
    }
  };

  // 添加平台错误处理
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Platform Error: $error');
    debugPrint('Stack trace: $stack');
    return true;
  };

  try {
    // 锁定横屏
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]).timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        debugPrint('设置屏幕方向超时');
        return;
      },
    );

    // 隐藏状态栏和导航栏
    await SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.immersiveSticky,
    ).timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        debugPrint('设置系统 UI 模式超时');
        return;
      },
    );
  } catch (e) {
    debugPrint('初始化系统设置时出错: $e');
    // 继续运行应用，即使设置失败
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => ChannelProvider())],
      child: MaterialApp(
        title: 'Watch TV',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.blueAccent,
            brightness: Brightness.light,
          ),
          appBarTheme: const AppBarTheme(
            centerTitle: true,
            elevation: 0,
            scrolledUnderElevation: 0,
            backgroundColor: Colors.white,
            foregroundColor: Colors.black,
          ),
        ),
        // 路由配置
        initialRoute: '/',
        onGenerateRoute: (settings) {
          if (settings.name == '/') {
            return MaterialPageRoute(builder: (_) => const MainScreen());
          }
          if (settings.name == '/add-channel') {
            return MaterialPageRoute(
              builder: (_) => const AddEditChannelScreen(),
            );
          }
          if (settings.name == '/edit-channel') {
            final channel = settings.arguments as Channel;
            return MaterialPageRoute(
              builder: (_) => AddEditChannelScreen(channel: channel),
            );
          }
          if (settings.name == '/sources') {
            return MaterialPageRoute(builder: (_) => const M3uSourcesScreen());
          }
          if (settings.name == '/my-channels') {
            return MaterialPageRoute(builder: (_) => const MyChannelsScreen());
          }
          return null;
        },
      ),
    );
  }
}
