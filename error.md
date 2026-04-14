# Watch TV 开发过程中的常见问题与解决方法

## 1. 数据库操作
- **问题**: 在从 M3U 源同步时，数据库操作变慢或出现并发冲突。
- **原因**: 每个频道的插入都是独立的异步操作。
- **解决**: 使用 SQLite 的 `transaction` 或 `Batch` 处理能极大地提升批量插入的性能。当前虽然是一条条插入（为了避免 URL 重复校验而独立处理），在频道数量特别巨大时（上千个）应当考虑优化。

## 2. 视频流解析
- **问题**: 不同的 M3U 文件格式略有差异，导致部分名称或 Logo 解析不到。
- **原因**: 原始 M3U 数据中并非都包含 `tvg-logo` 或 `group-title` 标签。
- **解决**: `M3uParserService` 中使用了正则表达式动态兼容。如果某些特殊的源由于特殊字符（如多个逗号）解析失败，建议在后续版本优化正则策略。

## 3. Flutter 项目配置
- **问题**: Windows 平台调试需开启开发者模式以支持符号链接。
- **原因**: Flutter 在 Windows 上引用某些插件（如 `sqflite` 的桌面支持或 `path_provider`）时可能需要符号链接。
- **解决**: 请在系统设置中搜索并启用“开发者模式”。

## 4. 网络图片加载
- **问题**: 部分源提供的 Logo 地址是 HTTP 而非 HTTPS，导致加载失败（Android 限制）。
- **原因**: Android 高版本默认禁止非加密流量。
- **解决**: 在 `android/app/src/main/AndroidManifest.xml` 中增加 `android:usesCleartextTraffic="true"`。

## 5. Android NDK 安装损坏
- **问题**: `[CXX1101] NDK at C:\android\ndk\27.0.12077973 did not have a source.properties file`
- **原因**: NDK 下载不完整，目录内缺少 `source.properties` 文件。
- **解决**:
  1. 删除损坏目录: `Remove-Item -Path "C:\android\ndk\27.0.12077973" -Recurse -Force`
  2. 在 Android Studio → SDK Manager → SDK Tools → NDK (Side by side) 重新安装对应版本。

## 6. flutter_local_notifications 构建失败（Core Library Desugaring）
- **问题**: `Dependency ':flutter_local_notifications' requires core library desugaring to be enabled`
- **原因**: `flutter_local_notifications` 使用了 Java 8+ 的核心 API，需要开启脱糖支持。
- **解决**: 在 `android/app/build.gradle.kts` 中添加以下配置：
  ```kotlin
  // compileOptions 块中添加：
  isCoreLibraryDesugaringEnabled = true

  // dependencies 块中添加：
  coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
  ```

## 7. Kotlin 增量编译崩溃（跨盘符路径冲突）
- **问题**: `IllegalArgumentException: this and base files have different roots: C:\...\pub.dev\wakelock_plus\... and D:\myProject\WatchTV\android`
- **原因**: Flutter pub 缓存在 C 盘，项目在 D 盘，Kotlin 增量编译器无法处理跨盘符的相对路径。
- **解决**:
  1. 清理 build 缓存: `Remove-Item -Path "项目路径\build" -Recurse -Force`
  2. 在 `android/gradle.properties` 中禁用增量编译：
     ```properties
     kotlin.incremental=false
     ```
- **备选方案**: 将 pub 缓存迁移到项目所在盘（设置环境变量 `PUB_CACHE=D:\pub_cache` 后重新 `flutter pub get`）

## 8. Gradle 无法下载 AGP 8.9.1 依赖（TLS 握手失败）
- **问题**: `Could not resolve com.android.tools:sdklib:31.9.1` / `Remote host terminated the handshake`
- **原因**:
  1. AGP 8.9.1 版本过新，国内阿里云镜像可能未同步
  2. `settings.gradle.kts` 和 `build.gradle.kts` 的 repositories 未配置国内镜像源，直连 Google Maven 被防火墙拦截
- **解决**:
  1. 降级 AGP 版本：在 `settings.gradle.kts` 中将 `8.9.1` 改为 `8.7.3`
  2. 在 `settings.gradle.kts` 的 `pluginManagement.repositories` 和 `build.gradle.kts` 的 `allprojects.repositories` 中添加阿里云镜像：
     ```kotlin
     maven { url = uri("https://maven.aliyun.com/repository/google") }
     maven { url = uri("https://maven.aliyun.com/repository/central") }
     maven { url = uri("https://maven.aliyun.com/repository/public") }
     maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
     ```
  3. 镜像源需放在 `google()` 和 `mavenCentral()` 之前，优先使用

## 9. Gradle JVM 内存不足（mmap failed）
- **问题**: `Native memory allocation (mmap) failed to map 528482304 bytes for G1 virtual space`
- **原因**: `gradle.properties` 中 `-Xmx8G -XX:MaxMetaspaceSize=4G` 设置过大，超出系统可用物理内存
- **解决**: 将 JVM 参数调整为合理值：
  ```properties
  org.gradle.jvmargs=-Xmx2G -XX:MaxMetaspaceSize=512m -XX:ReservedCodeCacheSize=256m -XX:+HeapDumpOnOutOfMemoryError
  ```

## 10. sqflite_platform_interface 编译错误（pub 缓存损坏）
- **问题**: `Undefined name 'sqliteError'. if (e.code == sqliteError Code)`
- **原因**: pub 缓存中的包文件损坏（可能是之前 OOM 崩溃导致）
- **解决**: 执行 `flutter pub cache repair` 重新下载所有缓存包

## 11. CachedNetworkImage Logo 无法显示
- **问题**: 频道列表中的 Logo 图片无法加载，显示为占位符
- **原因**:
  1. 部分 Logo URL 对 Referer 有限制，默认不发送 Referer
  2. User-Agent 使用桌面端 UA 可能被部分 CDN 拒绝
  3. 图片分辨率过高导致内存占用大
- **解决**:
  1. 使用移动端 User-Agent: `Mozilla/5.0 (Linux; Android 11) AppleWebKit/537.36`
  2. 设置空 Referer 头: `'Referer': ''`
  3. 限制内存缓存尺寸: `memCacheWidth: 64, memCacheHeight: 64`
  4. Logo 加载失败时显示频道名首字作为回退

## 12. EPG 节目单获取
- **说明**: 通过公开 DIYP 格式 EPG 接口获取当前播放节目
- **API**: `https://epg.112114.xyz/api/diyp/?ch=CCTV1&date=2024-01-01`
- **注意**: EPG 为辅助功能，接口不可用时不影响主体使用，带有 10 分钟本地缓存

## 13. M3U8 频直播源播放一段后停止（重复循环）
- **问题**: IPTV 直播源（通常为 .m3u8 格式）只会播放一小段之后就会播放失败，再次刷新后会重复播放那一段（类似只播放缓存片段）。
- **原因**: `video_player` 底层使用的 ExoPlayer 在解析未知或缺少规范 Header (如 `Content-Type: application/vnd.apple.mpegurl`) 的服务器响应时，会错误地将直播格式解读为普通静态视频文件（VOD/MP4）。这导致它只会去拉取第一个 `.ts` 切片，然后便以为视频结束而停止读取新的流。
- **解决**: 在创建 `VideoPlayerController.networkUrl` 时，强行指定格式提示 `formatHint: VideoFormat.hls`，强制让播放器使用 HLS 直播逻辑连续加载片段。
