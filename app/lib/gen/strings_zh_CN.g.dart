///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:slang/generated.dart';
import 'strings.g.dart';

// Path: <root>
class TranslationsZhCn extends Translations with BaseTranslations<AppLocale, Translations> {
  /// You can call this constructor and build your own translation instance of this locale.
  /// Constructing via the enum [AppLocale.build] is preferred.
  TranslationsZhCn({
    Map<String, Node>? overrides,
    PluralResolver? cardinalResolver,
    PluralResolver? ordinalResolver,
    TranslationMetadata<AppLocale, Translations>? meta,
  }) : assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
       $meta =
           meta ??
           TranslationMetadata(
             locale: AppLocale.zhCn,
             overrides: overrides ?? {},
             cardinalResolver: cardinalResolver,
             ordinalResolver: ordinalResolver,
           ),
       super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver);

  /// Metadata for the translations of <zh-CN>.
  @override
  final TranslationMetadata<AppLocale, Translations> $meta;

  late final TranslationsZhCn _root = this; // ignore: unused_field

  @override
  TranslationsZhCn $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) => TranslationsZhCn(meta: meta ?? this.$meta);

  // Translations
  @override
  String get appName => 'Shuttle';
  @override
  late final Translations$shareme$zh_CN shareme = Translations$shareme$zh_CN.internal(_root);
  @override
  late final Translations$general$zh_CN general = Translations$general$zh_CN.internal(_root);
  @override
  late final Translations$receiveTab$zh_CN receiveTab = Translations$receiveTab$zh_CN.internal(_root);
  @override
  late final Translations$sendTab$zh_CN sendTab = Translations$sendTab$zh_CN.internal(_root);
  @override
  late final Translations$settingsTab$zh_CN settingsTab = Translations$settingsTab$zh_CN.internal(_root);
  @override
  late final Translations$troubleshootPage$zh_CN troubleshootPage = Translations$troubleshootPage$zh_CN.internal(_root);
  @override
  late final Translations$networkInterfacesPage$zh_CN networkInterfacesPage = Translations$networkInterfacesPage$zh_CN.internal(_root);
  @override
  late final Translations$receiveHistoryPage$zh_CN receiveHistoryPage = Translations$receiveHistoryPage$zh_CN.internal(_root);
  @override
  late final Translations$apkPickerPage$zh_CN apkPickerPage = Translations$apkPickerPage$zh_CN.internal(_root);
  @override
  late final Translations$selectedFilesPage$zh_CN selectedFilesPage = Translations$selectedFilesPage$zh_CN.internal(_root);
  @override
  late final Translations$deviceDetailsPage$zh_CN deviceDetailsPage = Translations$deviceDetailsPage$zh_CN.internal(_root);
  @override
  late final Translations$verifyPage$zh_CN verifyPage = Translations$verifyPage$zh_CN.internal(_root);
  @override
  late final Translations$receivePage$zh_CN receivePage = Translations$receivePage$zh_CN.internal(_root);
  @override
  late final Translations$receiveOptionsPage$zh_CN receiveOptionsPage = Translations$receiveOptionsPage$zh_CN.internal(_root);
  @override
  late final Translations$sendPage$zh_CN sendPage = Translations$sendPage$zh_CN.internal(_root);
  @override
  late final Translations$progressPage$zh_CN progressPage = Translations$progressPage$zh_CN.internal(_root);
  @override
  late final Translations$webSharePage$zh_CN webSharePage = Translations$webSharePage$zh_CN.internal(_root);
  @override
  late final Translations$webReceivePage$zh_CN webReceivePage = Translations$webReceivePage$zh_CN.internal(_root);
  @override
  late final Translations$aboutPage$zh_CN aboutPage = Translations$aboutPage$zh_CN.internal(_root);
  @override
  late final Translations$donationPage$zh_CN donationPage = Translations$donationPage$zh_CN.internal(_root);
  @override
  late final Translations$changelogPage$zh_CN changelogPage = Translations$changelogPage$zh_CN.internal(_root);
  @override
  late final Translations$whatsNewPage$zh_CN whatsNewPage = Translations$whatsNewPage$zh_CN.internal(_root);
  @override
  late final Translations$aliasGenerator$zh_CN aliasGenerator = Translations$aliasGenerator$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$zh_CN dialogs = Translations$dialogs$zh_CN.internal(_root);
  @override
  late final Translations$sanitization$zh_CN sanitization = Translations$sanitization$zh_CN.internal(_root);
  @override
  late final Translations$tray$zh_CN tray = Translations$tray$zh_CN.internal(_root);
  @override
  late final Translations$web$zh_CN web = Translations$web$zh_CN.internal(_root);
  @override
  late final Translations$assetPicker$zh_CN assetPicker = Translations$assetPicker$zh_CN.internal(_root);
}

// Path: shareme
class Translations$shareme$zh_CN extends Translations$shareme$en {
  Translations$shareme$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  late final Translations$shareme$nav$zh_CN nav = Translations$shareme$nav$zh_CN.internal(_root);
  @override
  late final Translations$shareme$time$zh_CN time = Translations$shareme$time$zh_CN.internal(_root);
  @override
  late final Translations$shareme$home$zh_CN home = Translations$shareme$home$zh_CN.internal(_root);
  @override
  late final Translations$shareme$safety$zh_CN safety = Translations$shareme$safety$zh_CN.internal(_root);
  @override
  late final Translations$shareme$send$zh_CN send = Translations$shareme$send$zh_CN.internal(_root);
  @override
  late final Translations$shareme$queue$zh_CN queue = Translations$shareme$queue$zh_CN.internal(_root);
  @override
  late final Translations$shareme$text$zh_CN text = Translations$shareme$text$zh_CN.internal(_root);
  @override
  late final Translations$shareme$receive$zh_CN receive = Translations$shareme$receive$zh_CN.internal(_root);
  @override
  late final Translations$shareme$history$zh_CN history = Translations$shareme$history$zh_CN.internal(_root);
  @override
  late final Translations$shareme$pair$zh_CN pair = Translations$shareme$pair$zh_CN.internal(_root);
  @override
  late final Translations$shareme$settings$zh_CN settings = Translations$shareme$settings$zh_CN.internal(_root);
  @override
  late final Translations$shareme$update$zh_CN update = Translations$shareme$update$zh_CN.internal(_root);
  @override
  late final Translations$shareme$resume$zh_CN resume = Translations$shareme$resume$zh_CN.internal(_root);
  @override
  late final Translations$shareme$photos$zh_CN photos = Translations$shareme$photos$zh_CN.internal(_root);
  @override
  late final Translations$shareme$arrive$zh_CN arrive = Translations$shareme$arrive$zh_CN.internal(_root);
  @override
  late final Translations$shareme$wall$zh_CN wall = Translations$shareme$wall$zh_CN.internal(_root);
}

// Path: general
class Translations$general$zh_CN extends Translations$general$en {
  Translations$general$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get accept => '接受';
  @override
  String get accepted => '已接受';
  @override
  String get add => '添加';
  @override
  String get advanced => '高级';
  @override
  String get cancel => '取消';
  @override
  String get close => '关闭';
  @override
  String get confirm => '确认';
  @override
  String get continueStr => '继续';
  @override
  String get copy => '复制';
  @override
  String get copiedToClipboard => '已复制到剪贴板';
  @override
  String get decline => '拒绝';
  @override
  String get done => '完成';
  @override
  String get delete => '删除';
  @override
  String get edit => '编辑';
  @override
  String get error => '错误';
  @override
  String get example => '示例';
  @override
  String get files => '文件';
  @override
  String get finished => '已完成';
  @override
  String get hide => '隐藏';
  @override
  String get off => '关';
  @override
  String get offline => '离线';
  @override
  String get on => '开';
  @override
  String get online => '在线';
  @override
  String get open => '打开';
  @override
  String get queue => '队列';
  @override
  String get quickSave => '自动保存';
  @override
  String get quickSaveFromFavorites => '自动保存来自“收藏夹(白名单)”设备的文件';
  @override
  String get renamed => '重命名成功';
  @override
  String get reset => '重置';
  @override
  String get restart => '重启';
  @override
  String get settings => '设置';
  @override
  String get skipped => '已跳过';
  @override
  String get start => '开始';
  @override
  String get stop => '停止';
  @override
  String get save => '保存';
  @override
  String get unchanged => '未更改';
  @override
  String get unknown => '未知';
  @override
  String get noItemInClipboard => '剪贴板为空';
}

// Path: receiveTab
class Translations$receiveTab$zh_CN extends Translations$receiveTab$en {
  Translations$receiveTab$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '接收';
  @override
  late final Translations$receiveTab$infoBox$zh_CN infoBox = Translations$receiveTab$infoBox$zh_CN.internal(_root);
  @override
  late final Translations$receiveTab$quickSave$zh_CN quickSave = Translations$receiveTab$quickSave$zh_CN.internal(_root);
  @override
  String get link => '通过链接接收';
}

// Path: sendTab
class Translations$sendTab$zh_CN extends Translations$sendTab$en {
  Translations$sendTab$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '发送';
  @override
  late final Translations$sendTab$selection$zh_CN selection = Translations$sendTab$selection$zh_CN.internal(_root);
  @override
  late final Translations$sendTab$picker$zh_CN picker = Translations$sendTab$picker$zh_CN.internal(_root);
  @override
  String get shareIntentInfo => '你也可以通过移动设备中的“分享”功能更简单地发送文件。';
  @override
  String get nearbyDevices => '附近的设备';
  @override
  String get thisDevice => '这台设备';
  @override
  String get scan => '扫描设备';
  @override
  String get manualSending => '手动发送';
  @override
  String get sendMode => '发送模式';
  @override
  late final Translations$sendTab$sendModes$zh_CN sendModes = Translations$sendTab$sendModes$zh_CN.internal(_root);
  @override
  String get sendModeHelp => '提示';
  @override
  String get help => '请确保目标连接到同一个 Wi‑Fi 网络。';
  @override
  String get placeItems => '列出要分享的项目。';
}

// Path: settingsTab
class Translations$settingsTab$zh_CN extends Translations$settingsTab$en {
  Translations$settingsTab$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '设置';
  @override
  late final Translations$settingsTab$general$zh_CN general = Translations$settingsTab$general$zh_CN.internal(_root);
  @override
  late final Translations$settingsTab$receive$zh_CN receive = Translations$settingsTab$receive$zh_CN.internal(_root);
  @override
  late final Translations$settingsTab$send$zh_CN send = Translations$settingsTab$send$zh_CN.internal(_root);
  @override
  late final Translations$settingsTab$network$zh_CN network = Translations$settingsTab$network$zh_CN.internal(_root);
  @override
  late final Translations$settingsTab$other$zh_CN other = Translations$settingsTab$other$zh_CN.internal(_root);
  @override
  String get advancedSettings => '高级设置';
}

// Path: troubleshootPage
class Translations$troubleshootPage$zh_CN extends Translations$troubleshootPage$en {
  Translations$troubleshootPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '故障排除';
  @override
  String get subTitle => '应用没有按预期工作？您可以在这里找到常用解决方案。';
  @override
  String get solution => '解决方案：';
  @override
  String get fixButton => '自动修复';
  @override
  late final Translations$troubleshootPage$firewall$zh_CN firewall = Translations$troubleshootPage$firewall$zh_CN.internal(_root);
  @override
  late final Translations$troubleshootPage$noDiscovery$zh_CN noDiscovery = Translations$troubleshootPage$noDiscovery$zh_CN.internal(_root);
  @override
  late final Translations$troubleshootPage$noConnection$zh_CN noConnection = Translations$troubleshootPage$noConnection$zh_CN.internal(_root);
}

// Path: networkInterfacesPage
class Translations$networkInterfacesPage$zh_CN extends Translations$networkInterfacesPage$en {
  Translations$networkInterfacesPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '网络接口';
  @override
  String get info => '默认情况下，Shuttle 使用所有可用的网络接口。您可以在此处排除不需要的网络接口。您需要重新启动服务器以应用更改。';
  @override
  String get preview => '预览';
  @override
  String get whitelist => '白名单';
  @override
  String get blacklist => '黑名单';
}

// Path: receiveHistoryPage
class Translations$receiveHistoryPage$zh_CN extends Translations$receiveHistoryPage$en {
  Translations$receiveHistoryPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '历史';
  @override
  String get openFolder => '打开目录';
  @override
  String get deleteHistory => '删除历史记录';
  @override
  String get empty => '无历史记录。';
  @override
  late final Translations$receiveHistoryPage$entryActions$zh_CN entryActions = Translations$receiveHistoryPage$entryActions$zh_CN.internal(_root);
}

// Path: apkPickerPage
class Translations$apkPickerPage$zh_CN extends Translations$apkPickerPage$en {
  Translations$apkPickerPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '应用（APK）';
  @override
  String get excludeSystemApps => '排除系统应用';
  @override
  String get excludeAppsWithoutLaunchIntent => '排除无法启动的应用';
  @override
  String apps({required Object n}) => '${n} 个应用';
}

// Path: selectedFilesPage
class Translations$selectedFilesPage$zh_CN extends Translations$selectedFilesPage$en {
  Translations$selectedFilesPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get deleteAll => '全部删除';
}

// Path: deviceDetailsPage
class Translations$deviceDetailsPage$zh_CN extends Translations$deviceDetailsPage$en {
  Translations$deviceDetailsPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '设备详情';
  @override
  String get favorite => '收藏';
  @override
  String get verify => '验证';
  @override
  late final Translations$deviceDetailsPage$info$zh_CN info = Translations$deviceDetailsPage$info$zh_CN.internal(_root);
  @override
  late final Translations$deviceDetailsPage$logs$zh_CN logs = Translations$deviceDetailsPage$logs$zh_CN.internal(_root);
}

// Path: verifyPage
class Translations$verifyPage$zh_CN extends Translations$verifyPage$en {
  Translations$verifyPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '验证';
  @override
  String get icons => '图标';
  @override
  String get text => '文本';
  @override
  String get question => '在另一台设备上显示的内容相同吗？';
}

// Path: receivePage
class Translations$receivePage$zh_CN extends Translations$receivePage$en {
  Translations$receivePage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String subTitle({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    one: '想要发送给你一个文件',
    other: '想要发送给你 ${n} 个文件',
  );
  @override
  String get subTitleMessage => '发送给你了一条消息：';
  @override
  String get subTitleLink => '发送给你了一个链接：';
  @override
  String get canceled => '发送者取消了请求。';
}

// Path: receiveOptionsPage
class Translations$receiveOptionsPage$zh_CN extends Translations$receiveOptionsPage$en {
  Translations$receiveOptionsPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '设置';
  @override
  String get destination => _root.settingsTab.receive.destination;
  @override
  String get appDirectory => '(Shuttle 文件夹)';
  @override
  String get saveToGallery => _root.settingsTab.receive.saveToGallery;
  @override
  String get saveToGalleryOff => '由于分享内容中存在文件夹，已自动关闭。';
}

// Path: sendPage
class Translations$sendPage$zh_CN extends Translations$sendPage$en {
  Translations$sendPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String calculatingChecksum({required Object curr, required Object n}) => '正在计算校验和（${curr} / ${n}）';
  @override
  String get waiting => '等待响应中……';
  @override
  String get rejected => '对方拒绝了请求。';
  @override
  String get tooManyAttempts => _root.web.tooManyAttempts;
  @override
  String get busy => '对方正在处理另一个请求。';
}

// Path: progressPage
class Translations$progressPage$zh_CN extends Translations$progressPage$en {
  Translations$progressPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get titleSending => '正在发送文件';
  @override
  String get titleReceiving => '正在接收文件';
  @override
  String get savedToGallery => '已保存到相册';
  @override
  late final Translations$progressPage$total$zh_CN total = Translations$progressPage$total$zh_CN.internal(_root);
  @override
  late final Translations$progressPage$remainingTime$zh_CN remainingTime = Translations$progressPage$remainingTime$zh_CN.internal(_root);
}

// Path: webSharePage
class Translations$webSharePage$zh_CN extends Translations$webSharePage$en {
  Translations$webSharePage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '分享为链接';
  @override
  String get loading => '正在启动服务器……';
  @override
  String get stopping => '正在停止服务器……';
  @override
  String get error => '在启动服务器过程中发生了错误。';
  @override
  String openLink({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    one: '在浏览器中打开链接：',
    other: '在浏览器中打开其中一个链接：',
  );
  @override
  String get requests => '请求';
  @override
  String get noRequests => '尚无请求。';
  @override
  String get encryption => _root.settingsTab.network.encryption;
  @override
  String get autoAccept => '自动接受请求';
  @override
  String get requirePin => '启用 PIN 密码';
  @override
  String pinHint({required Object pin}) => 'PIN 为 “${pin}”';
  @override
  String get encryptionHint => 'Shuttle 使用自签名证书。您需要在浏览器中允许它。';
  @override
  String pendingRequests({required Object n}) => '待处理请求：${n}';
}

// Path: webReceivePage
class Translations$webReceivePage$zh_CN extends Translations$webReceivePage$en {
  Translations$webReceivePage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '通过链接接收';
}

// Path: aboutPage
class Translations$aboutPage$zh_CN extends Translations$aboutPage$en {
  Translations$aboutPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '关于 Shuttle';
  @override
  List<String> get description => [
    'Shuttle 让你在自己的设备之间，通过局域网安全地互传原图、原视频、文件、链接和文字，不需要连互联网。',
    'Shuttle 基于免费开源项目 LocalSend（Apache-2.0 许可）开发。感谢下方列出的 LocalSend 作者和贡献者。',
  ];
  @override
  String get author => '作者';
  @override
  String get contributors => '贡献者';
  @override
  String get packagers => '打包者';
  @override
  String get translators => '翻译者';
}

// Path: donationPage
class Translations$donationPage$zh_CN extends Translations$donationPage$en {
  Translations$donationPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '捐赠';
  @override
  String get info => 'LocalSend 免费、开源、无广告。如果您喜欢这款应用程序，可以捐款支持开发。';
  @override
  String donate({required Object amount}) => '捐款 ${amount}';
  @override
  String get thanks => '非常感谢您的支持！';
  @override
  String get restore => '恢复购买';
}

// Path: changelogPage
class Translations$changelogPage$zh_CN extends Translations$changelogPage$en {
  Translations$changelogPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '更新日志';
}

// Path: whatsNewPage
class Translations$whatsNewPage$zh_CN extends Translations$whatsNewPage$en {
  Translations$whatsNewPage$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object version}) => '${version} 中的新增功能';
  @override
  late final Translations$whatsNewPage$changes$zh_CN changes = Translations$whatsNewPage$changes$zh_CN.internal(_root);
}

// Path: aliasGenerator
class Translations$aliasGenerator$zh_CN extends Translations$aliasGenerator$en {
  Translations$aliasGenerator$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  List<String> get adjectives => [
    '迷人',
    '美丽',
    '巨大',
    '明亮',
    '干净',
    '聪明',
    '帅气',
    '可爱',
    '狡猾',
    '坚定',
    '有活力',
    '高效',
    '极好',
    '快速',
    '不错',
    '新鲜',
    '好',
    '华丽',
    '伟大',
    '英俊',
    '炽热',
    '善良',
    '诚实',
    '神秘',
    '整洁',
    '开心',
    '耐心',
    '漂亮',
    '强大',
    '富有',
    '秘密',
    '聪明',
    '稳固',
    '特别',
    '战略性',
    '强大',
    '整洁',
    '智慧',
  ];
  @override
  List<String> get fruits => [
    '苹果',
    '鳄梨',
    '香蕉',
    '黑莓',
    '蓝莓',
    '西兰花',
    '胡萝卜',
    '樱桃',
    '椰子',
    '葡萄',
    '柠檬',
    '莴苣',
    '芒果',
    '甜瓜',
    '蘑菇',
    '洋葱',
    '橙子',
    '木瓜',
    '桃子',
    '梨',
    '菠萝',
    '土豆',
    '南瓜',
    '覆盆子',
    '草莓',
    '番茄',
  ];
  @override
  String combination({required Object adjective, required Object fruit}) => '${adjective}的${fruit}';
}

// Path: dialogs
class Translations$dialogs$zh_CN extends Translations$dialogs$en {
  Translations$dialogs$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  late final Translations$dialogs$addFile$zh_CN addFile = Translations$dialogs$addFile$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$openFile$zh_CN openFile = Translations$dialogs$openFile$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$addressInput$zh_CN addressInput = Translations$dialogs$addressInput$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$cancelSession$zh_CN cancelSession = Translations$dialogs$cancelSession$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$cannotOpenFile$zh_CN cannotOpenFile = Translations$dialogs$cannotOpenFile$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$encryptionDisabledNotice$zh_CN encryptionDisabledNotice =
      Translations$dialogs$encryptionDisabledNotice$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$errorDialog$zh_CN errorDialog = Translations$dialogs$errorDialog$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$favoriteDialog$zh_CN favoriteDialog = Translations$dialogs$favoriteDialog$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$favoriteDeleteDialog$zh_CN favoriteDeleteDialog = Translations$dialogs$favoriteDeleteDialog$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$favoriteEditDialog$zh_CN favoriteEditDialog = Translations$dialogs$favoriteEditDialog$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$fileInfo$zh_CN fileInfo = Translations$dialogs$fileInfo$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$fileNameInput$zh_CN fileNameInput = Translations$dialogs$fileNameInput$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$historyClearDialog$zh_CN historyClearDialog = Translations$dialogs$historyClearDialog$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$localNetworkUnauthorized$zh_CN localNetworkUnauthorized =
      Translations$dialogs$localNetworkUnauthorized$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$messageInput$zh_CN messageInput = Translations$dialogs$messageInput$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$noFiles$zh_CN noFiles = Translations$dialogs$noFiles$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$noPermission$zh_CN noPermission = Translations$dialogs$noPermission$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$notAvailableOnPlatform$zh_CN notAvailableOnPlatform = Translations$dialogs$notAvailableOnPlatform$zh_CN.internal(
    _root,
  );
  @override
  late final Translations$dialogs$qr$zh_CN qr = Translations$dialogs$qr$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$quickActions$zh_CN quickActions = Translations$dialogs$quickActions$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$quickSaveNotice$zh_CN quickSaveNotice = Translations$dialogs$quickSaveNotice$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$quickSaveFromFavoritesNotice$zh_CN quickSaveFromFavoritesNotice =
      Translations$dialogs$quickSaveFromFavoritesNotice$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$pin$zh_CN pin = Translations$dialogs$pin$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$sendModeHelp$zh_CN sendModeHelp = Translations$dialogs$sendModeHelp$zh_CN.internal(_root);
  @override
  late final Translations$dialogs$zoom$zh_CN zoom = Translations$dialogs$zoom$zh_CN.internal(_root);
}

// Path: sanitization
class Translations$sanitization$zh_CN extends Translations$sanitization$en {
  Translations$sanitization$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get empty => '文件名不能为空';
  @override
  String get invalid => '文件名包含无效字符';
}

// Path: tray
class Translations$tray$zh_CN extends Translations$tray$en {
  Translations$tray$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get open => _root.general.open;
  @override
  String get close => '退出 Shuttle';
  @override
  String get closeWindows => '退出';
}

// Path: web
class Translations$web$zh_CN extends Translations$web$en {
  Translations$web$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get waiting => _root.sendPage.waiting;
  @override
  String get enterPin => '输入 PIN';
  @override
  String get invalidPin => 'PIN 无效';
  @override
  String get tooManyAttempts => '尝试次数过多';
  @override
  String get rejected => '已拒绝';
  @override
  String get files => '文件';
  @override
  String get fileName => '文件名';
  @override
  String get size => '大小';
}

// Path: assetPicker
class Translations$assetPicker$zh_CN extends Translations$assetPicker$en {
  Translations$assetPicker$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get confirm => '确认';
  @override
  String get cancel => '取消';
  @override
  String get edit => '编辑';
  @override
  String get gifIndicator => 'GIF';
  @override
  String get loadFailed => '加载失败';
  @override
  String get original => '原文件';
  @override
  String get preview => '预览';
  @override
  String get select => '选择';
  @override
  String get emptyList => '列表为空';
  @override
  String get unSupportedAssetType => '不支持该文件格式';
  @override
  String get unableToAccessAll => '无法访问设备上的所有文件';
  @override
  String get viewingLimitedAssetsTip => '应用程序仅能查看您允许的文件和相册。';
  @override
  String get changeAccessibleLimitedAssets => '点击以更改可访问文件范围';
  @override
  String get accessAllTip => '应用程序只能访问设备上的部分文件，请转到系统设置并允许该应用访问设备上的所有媒体文件。';
  @override
  String get goToSystemSettings => '转到系统设置';
  @override
  String get accessLimitedAssets => '继续受限访问';
  @override
  String get accessiblePathName => '可访问的文件';
  @override
  String get sTypeAudioLabel => '音频';
  @override
  String get sTypeImageLabel => '图片';
  @override
  String get sTypeVideoLabel => '视频';
  @override
  String get sTypeOtherLabel => '其他媒体文件';
  @override
  String get sActionPlayHint => '播放';
  @override
  String get sActionPreviewHint => '预览';
  @override
  String get sActionSelectHint => '选择';
  @override
  String get sActionSwitchPathLabel => '更改路径';
  @override
  String get sActionUseCameraHint => '使用摄像头';
  @override
  String get sNameDurationLabel => '时长';
  @override
  String get sUnitAssetCountLabel => '计数';
}

// Path: shareme.nav
class Translations$shareme$nav$zh_CN extends Translations$shareme$nav$en {
  Translations$shareme$nav$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get transfer => '传输';
  @override
  String get history => '记录';
  @override
  String get settings => '设置';
}

// Path: shareme.time
class Translations$shareme$time$zh_CN extends Translations$shareme$time$en {
  Translations$shareme$time$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get justNow => '刚刚';
  @override
  String minutesAgo({required Object n}) => '${n} 分钟前';
  @override
  String hoursAgo({required Object n}) => '${n} 小时前';
  @override
  String daysAgo({required Object n}) => '${n} 天前';
  @override
  String seconds({required Object n}) => '${n} 秒';
  @override
  String minSec({required Object m, required Object s}) => '${m} 分 ${s} 秒';
}

// Path: shareme.home
class Translations$shareme$home$zh_CN extends Translations$shareme$home$en {
  Translations$shareme$home$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get scanToPair => '扫码配对';
  @override
  String get meVisible => '附近的设备能找到你';
  @override
  String get meHidden => '接收已关闭，附近的设备找不到你';
  @override
  String get turnOn => '打开';
  @override
  String get justReceived => '刚收到';
  @override
  String get allHistory => '全部记录';
  @override
  String edgeFrom({required Object from}) => '${from}→本机';
  @override
  String get edgeOriginal => '原图未压缩';
  @override
  String get edgeVerified => '校验通过';
  @override
  String get myDevices => '我的设备';
  @override
  String get nearby => '附近';
  @override
  String get nearbyNote => '未配对，要对方确认';
  @override
  String get noNearby => '附近还没找到设备。请确认两台设备连着同一个 WiFi，再点「附近」右边的「刷新」。';
  @override
  String get refresh => '刷新';
  @override
  String get dropActive => '松手，再选发给谁';
  @override
  String get pickFolder => '文件夹';
  @override
  String get recent => '最近';
  @override
  String get emptyTitle => '还没有「我的设备」';
  @override
  String get emptyBody => '配对一次，以后直接传';
  @override
  String get sameWifi => '在线';
  @override
  String get viaTailscale => '在线 · 远程';
  @override
  String get crossNetwork => '在线 · 远程';
  @override
  String get offline => '不在线';
  @override
  String offlineTap({required Object name}) => '${name} 现在不在线';
  @override
  String offlineMore({required Object n}) => '另外 ${n} 台不在线';
  @override
  String get add => '添加';
  @override
  String get addDevice => '添加设备';
  @override
  String get original => '原档';
  @override
  String fromName({required Object name}) => '来自 ${name}';
  @override
  String get addToMine => '加为我的设备';
  @override
  String get removeFromMine => '从我的设备移除';
  @override
  String get unverified => '没核对';
  @override
  String get verifyDevice => '核对这台设备';
  @override
  String get enterAddress => '输入它的地址';
  @override
  String addressTitle({required Object name}) => '${name} 的地址';
  @override
  String get addressHint => '例如 192.168.0.11';
  @override
  String get addressHelp => '找不到它时用：可以填它的 Tailscale 地址（在它的 Shuttle 设置里能看到，100 开头），或它在局域网里的地址。';
  @override
  String get addressConnect => '连接';
  @override
  String addressFound({required Object name}) => '已连上 ${name}';
  @override
  String addressNotFound({required Object name}) => '这个地址上找不到 ${name}：确认它开着 Shuttle，地址没填错。';
  @override
  String get addressInvalid => '请填一个 IP 地址，例如 192.168.0.11';
  @override
  String get renameHint => '只改在这台设备上显示的名字';
  @override
  String remaining({required Object time}) => '还剩 ${time}';
  @override
  String selected({required Object n, required Object size}) => '已选 ${n} 项 · ${size}';
  @override
  String get selectedHint => '点一台设备发送';
  @override
  String get clear => '清空';
  @override
  String get sendMedia => '照片和视频';
  @override
  String get sendTo => '发给';
  @override
  String sendToName({required Object name}) => '发给 ${name}';
  @override
  String dropActiveTo({required Object name}) => '松手就发给 ${name}';
  @override
  String get file => '文件';
  @override
  String get text => '文字';
  @override
  String queued({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项待发',
  );
  @override
  String edgeCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项',
  );
  @override
  String sending({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '正在发送 ${n} 项',
  );
  @override
  String waiting({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '等待对方接受 ${n} 项',
  );
}

// Path: shareme.safety
class Translations$shareme$safety$zh_CN extends Translations$shareme$safety$en {
  Translations$shareme$safety$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get runnableTitle => '这个文件可能会运行程序';
  @override
  String get runnableBody => '为了安全，Shuttle 不直接打开它。确定是你自己的文件，再到文件夹里打开。';
  @override
  String get showInFolder => '在文件夹中显示';
}

// Path: shareme.send
class Translations$shareme$send$zh_CN extends Translations$shareme$send$en {
  Translations$shareme$send$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get sheetTitle => '发给谁';
  @override
  String get stopTitle => '停止发送？';
  @override
  String get stop => '停止';
  @override
  String get keepGoing => '继续传';
  @override
  String get shareLink => '对方没装 Shuttle？用链接发';
  @override
  String get offlineCannot => '不在线 · 上线后才能发';
  @override
  String get offlineQueue => '不在线 · 上线后自动发';
  @override
  String queueTo({required Object name}) => '上线后发给 ${name}';
  @override
  String get nearbyNeedsApproval => '要对方确认';
  @override
  String get noDevices => '附近还没找到设备。请确认两台设备连着同一个 WiFi。';
  @override
  String sendTo({required Object name}) => '发送到 ${name}';
  @override
  String get chooseDevice => '先选一台设备';
  @override
  String waitingTitle({required Object name}) => '等待 ${name} 接受';
  @override
  String waitingBody({required Object name}) => '请在${name}上点「接受」。对方开了「直接收」时会自动开始。';
  @override
  String get cancel => '取消';
  @override
  String get sendingTo => '正在发往';
  @override
  String fileIndex({required Object i, required Object n}) => '第 ${i} / ${n} 项';
  @override
  String get files => '文件';
  @override
  String get encrypted => '已加密';
  @override
  String get notEncrypted => '未加密';
  @override
  String get leaveHint => '离开这个页面也会继续传，进度在通知栏里。';
  @override
  String get cancelSend => '取消发送';
  @override
  String get queued => '等待';
  @override
  String get failed => '失败';
  @override
  String get done => '完成';
  @override
  String get sendMore => '再发一些';
  @override
  String get deliveredTo => '已送达';
  @override
  String get delivered => '已送达';
  @override
  String get statSize => '大小';
  @override
  String get statTime => '用时';
  @override
  String get statSpeed => '平均速度';
  @override
  String get originalTitle => '原档';
  @override
  String get originalWithHash => '发出的是原文件，没有压缩，并附上了每个文件的 SHA-256，对方可以逐个核对。';
  @override
  String get originalNoHash => '发出的是原文件，没有压缩。';
  @override
  String get originalBadge => '原档';
  @override
  String get retry => '重发';
  @override
  String declined({required Object name}) => '${name} 拒绝了这次传输';
  @override
  String busy({required Object name}) => '${name} 正在接收别的文件，请稍后再试';
  @override
  String get tooMany => 'PIN 输错次数太多，请稍后再试';
  @override
  String canceledByReceiver({required Object name}) => '${name} 取消了传输';
  @override
  String get canceledBySender => '已取消发送';
  @override
  String notSent({required Object name}) => '没能发给 ${name}';
  @override
  String get insecure => '为了安全没有发：它没有用加密连接，可能是同一 WiFi 下有人在冒充它。';
  @override
  String notSentHint({required Object name}) => '连不上${name}。看看对方的 Shuttle 是否开着；不在同一个 WiFi 时，两边都要开着 Tailscale。';
  @override
  String get notSentReason => '它可能睡着了，或者没开 Shuttle。';
  @override
  String get notSentReasonRemote => '不在同一个 WiFi 时，两边都要开着 Tailscale。';
  @override
  String get details => '详细信息';
  @override
  String get autoBack => '2 秒后自动回首页';
  @override
  String autoRetrying({required Object n}) => '马上自动重试（第 ${n} 次）';
  @override
  String get connecting => '正在连接…';
  @override
  String preparing({required Object curr, required Object n}) => '准备中 ${curr}/${n}';
  @override
  String get retryAll => '重试';
  @override
  String get back => '返回';
  @override
  String sheetSummary({required num n, required Object size}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项 · ${size}',
  );
  @override
  String deliveredBody({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项，对方收到的是原图。',
  );
  @override
  String failedTitle({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 个没发出去',
  );
}

// Path: shareme.queue
class Translations$shareme$queue$zh_CN extends Translations$shareme$queue$en {
  Translations$shareme$queue$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String title({required Object name}) => '待发给 ${name}';
  @override
  String offline({required Object name}) => '${name} 现在不在线，上线后自动发。';
  @override
  String empty({required Object name}) => '${name} 现在不在线。选好要发的，它上线后自动发过去。';
  @override
  String get holdLan => '现在是远程连着。超过 50 MB 的等回到同一个 WiFi 再发。';
  @override
  String get retrying => '暂时连不上，过一会儿自动再试。';
  @override
  String online({required Object name}) => '${name} 在线，马上就发。';
  @override
  String get sending => '正在发';
  @override
  String get waiting => '等待';
  @override
  String queuedAgo({required Object time}) => '${time}放进来';
  @override
  String get textItem => '文字';
  @override
  String get linkItem => '链接';
  @override
  String more({required Object name, required Object n}) => '${name} 等 ${n} 项';
  @override
  String get cancel => '取消';
  @override
  String get cancelAll => '全部取消';
  @override
  String get tryNow => '现在试一次';
  @override
  String get sendNow => '现在发';
  @override
  String get addMore => '再加一些';
  @override
  String get pick => '选要发的';
  @override
  String get added => '已放进待发';
  @override
  String whenBack({required Object name}) => '${name} 上线后自动发';
  @override
  String whenFree({required Object name}) => '${name} 空下来就自动发';
  @override
  String get next => '前面的发完，接着就发';
  @override
  String get undo => '撤销';
  @override
  String full({required Object name}) => '给 ${name} 的待发已经有 50 批了，先取消一些';
  @override
  String get tooLarge => '待发里存的副本会超过 2 GB，先取消一些';
  @override
  String sentTextSnack({required Object name}) => '待发的文字已发给 ${name}';
  @override
  String get needsPin => '对方要输入 PIN，待发的不能自动发。请手动发一次。';
  @override
  String cantReach({required Object name}) => '连不上 ${name}';
  @override
  String busyTitle({required Object name}) => '${name} 正在接收别的文件';
  @override
  String pageQueued({required Object name}) => '已放进待发，${name} 上线后自动发。';
  @override
  String pageBusyQueued({required Object name}) => '已放进待发，${name} 空下来就自动发。';
  @override
  String stillQueued({required Object name}) => '还在待发里，${name} 上线后自动再试。';
  @override
  String get queuing => '正在放进待发…';
  @override
  String get cancelQueued => '取消待发';
  @override
  String get ok => '好';
  @override
  String sentSnack({required num n, required Object name}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '待发的 ${n} 项已发给 ${name}',
  );
  @override
  String missingSnack({required num n, required Object name}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '有 ${n} 项找不到了，没发给 ${name}',
  );
  @override
  String missingShort({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项找不到了',
  );
}

// Path: shareme.text
class Translations$shareme$text$zh_CN extends Translations$shareme$text$en {
  Translations$shareme$text$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get sheetTitle => '发文字或链接';
  @override
  String get clipTray => '把剪贴板发给我的设备';
  @override
  String get clipEmpty => '剪贴板是空的';
  @override
  String snackCopied({required Object name}) => '已复制，来自 ${name}';
  @override
  String snackLink({required Object name}) => '${name} 发来一个链接';
  @override
  String snackLateText({required Object name}) => '${name} 发来一段文字（之前排队的）';
  @override
  String snackLateLink({required Object name}) => '${name} 发来一个链接（之前排队的）';
  @override
  String get snackView => '查看';
  @override
  String get snackOpen => '打开';
  @override
  String get autoCopied => '来自我的设备，已自动复制';
  @override
  String get clipboardLink => '剪贴板里有一个链接';
  @override
  String get clipboardText => '剪贴板里有一段文字';
  @override
  String get paste => '粘贴';
  @override
  String longText({required Object size}) => '长文字 · ${size}';
  @override
  String get remove => '移除';
  @override
  String get hint => '输入要发送的文字或链接';
  @override
  String get sendTo => '发给';
  @override
  String get send => '发送';
  @override
  String get receivedLink => '发来一个链接';
  @override
  String get receivedText => '发来一段文字';
  @override
  String get linkNote => '不会在后台打开这个网址，也不会去抓它的标题和图片（那样会把你的 IP 暴露给对方网站）。';
  @override
  String get copy => '复制';
  @override
  String get copied => '已复制';
  @override
  String get openLink => '打开链接';
  @override
  String get close => '关闭';
  @override
  String get savedToHistory => '已存进记录';
  @override
  String get excerpt => '只显示开头，复制的是全文';
  @override
  String sentTo({required Object name}) => '已发给 ${name}';
  @override
  String count({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 字',
  );
}

// Path: shareme.receive
class Translations$shareme$receive$zh_CN extends Translations$shareme$receive$en {
  Translations$shareme$receive$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get mineVerified => '我的设备 · 证书指纹与加入时一致';
  @override
  String get mineUnencrypted => '我的设备 · 没加密，无法确认身份';
  @override
  String get mineUnchecked => '我的设备 · 没核对，每次都会问';
  @override
  String get autoAcceptVerified => '核对过的设备发来的直接收';
  @override
  String get fingerprint => '设备指纹';
  @override
  String get stranger => '陌生设备';
  @override
  String get stopTitle => '停止接收？';
  @override
  String get notEncrypted => '没加密';
  @override
  String get later => '稍后决定（Esc）';
  @override
  String get strangerTitle => '这台设备不在「我的设备」里。';
  @override
  String get strangerBody => '确认是你认识的设备再接收。';
  @override
  String get unencrypted => '这次连接没有加密，同一个 WiFi 里的人可能看得到内容。';
  @override
  String get contents => '内容';
  @override
  String get original => '原图，未压缩';
  @override
  String get autoAccept => '「我的设备」发来的直接接收';
  @override
  String get decline => '拒绝';
  @override
  String get accept => '接收';
  @override
  String get canceledBySender => '对方取消了发送';
  @override
  String get close => '关闭';
  @override
  String get preparing => '正在准备接收……';
  @override
  String get receivingFrom => '正在接收，来自';
  @override
  String receivedShort({required Object n}) => '已收到 ${n} 项';
  @override
  String receivedFrom({required Object name, required Object time, required Object speed}) => '来自 ${name} · 用时 ${time} · 平均 ${speed}';
  @override
  String get whereSaved => '存在哪里';
  @override
  String get savedToGallery => '已存到相册';
  @override
  String get open => '打开';
  @override
  String get viewInGallery => '在相册里看';
  @override
  String get openFolder => '打开文件夹';
  @override
  String get cancelReceive => '取消接收';
  @override
  String get popupRemember => '以后这台设备发来的直接接收';
  @override
  String get popupStranger => '没加进「我的设备」。确认是你认识的设备再接收。';
  @override
  String get popupEsc => '按 Esc 稍后决定';
  @override
  String popupFileOf({required Object i, required Object n}) => '第 ${i} / ${n} 项';
  @override
  String get popupReceiving => '正在接收';
  @override
  String popupLeft({required Object time}) => '还剩 ${time}';
  @override
  String popupSavedTo({required Object path}) => '存到 ${path}';
  @override
  String wantsToSend({required num n, required Object size}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '想发给你 ${n} 项，共 ${size}',
  );
  @override
  String photos({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '照片 ${n}',
  );
  @override
  String videos({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '视频 ${n}',
  );
  @override
  String files({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '文件 ${n}',
  );
  @override
  String receivedTitle({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '已收到 ${n} 项',
  );
  @override
  String mediaItems({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '照片和视频 · ${n} 项',
  );
  @override
  String failedTitle({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 个没收到',
  );
}

// Path: shareme.history
class Translations$shareme$history$zh_CN extends Translations$shareme$history$en {
  Translations$shareme$history$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '记录';
  @override
  String get all => '全部';
  @override
  String get media => '照片和视频';
  @override
  String get files => '文件';
  @override
  String get texts => '文字和链接';
  @override
  String get today => '今天';
  @override
  String get yesterday => '昨天';
  @override
  String get from => '来自';
  @override
  String get to => '发给';
  @override
  String get unpaired => ' · 未配对';
  @override
  String sendFailed({required Object reason}) => '发送失败：${reason}';
  @override
  String get reasonDeclined => '对方拒绝了';
  @override
  String get reasonCanceledByReceiver => '对方取消了';
  @override
  String get reasonCanceledBySender => '你取消了';
  @override
  String get reasonBusy => '对方正忙';
  @override
  String get reasonPin => 'PIN 输错太多次';
  @override
  String get reasonError => '出错了';
  @override
  String get reasonExpired => '等了 7 天没送到';
  @override
  String get reasonMissing => '文件找不到了';
  @override
  String get emptyTitle => '还没有传过东西';
  @override
  String get emptyBody => '收到的和发出的都会记在这里。';
  @override
  String get emptyAction => '发照片和视频';
  @override
  String get emptyActionFiles => '发文件';
  @override
  String get emptyFilter => '这一类还没有记录。';
  @override
  String get search => '搜索';
  @override
  String get searchHint => '搜文件名、文字或设备';
  @override
  String get searchEmpty => '没有找到';
  @override
  String get off => '记录已关闭，新的收发不会记下来。可以在设置里打开「保存到历史记录」。';
  @override
  String get clearAll => '清空记录';
  @override
  String get clearAllTitle => '清空全部记录？';
  @override
  String get clearAllBody => '只删记录，收到的文件还在。';
  @override
  String get deleteTitle => '删除这条记录？';
  @override
  String get deleteBody => '只删记录，文件还在。';
  @override
  String get delete => '删除';
  @override
  String get deleteRecord => '删除这条记录';
  @override
  String get select => '选择';
  @override
  String selectedCount({required Object n}) => '已选 ${n} 项';
  @override
  String get selectAll => '全选';
  @override
  String get selectNone => '全不选';
  @override
  String deleteManyTitle({required Object n}) => '删除 ${n} 条记录？';
  @override
  String deleteFiles({required Object n}) => '同时删除收到的文件（${n} 个）';
  @override
  String get deleteFilesBody => '记录和收到的文件都会删掉，删了不能恢复。';
  @override
  String filesDeleted({required Object n}) => '已删除 ${n} 个文件';
  @override
  String filesNotDeleted({required Object n}) => '${n} 个文件没删掉，可能已经被移动或删除了';
  @override
  String get cancel => '取消';
  @override
  String fromAt({required Object name, required Object time}) => '来自 ${name} · ${time}';
  @override
  String toAt({required Object name, required Object time}) => '发给 ${name} · ${time}';
  @override
  String sentLink({required Object name}) => '发给 ${name} 的链接';
  @override
  String sentText({required Object name}) => '发给 ${name} 的文字';
  @override
  String receivedLink({required Object name}) => '${name} 发来的链接';
  @override
  String receivedText({required Object name}) => '${name} 发来的文字';
  @override
  String get notDelivered => '没发出去';
  @override
  String edgeTo({required Object name}) => '发给 ${name}';
  @override
  String mediaCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项照片和视频',
  );
  @override
  String photoCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 张照片',
  );
  @override
  String videoCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 个视频',
  );
  @override
  String fileCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 个文件',
  );
  @override
  String itemCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项',
  );
  @override
  String partFailed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项没发出去',
  );
  @override
  String sentTitle({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '发出 ${n} 项',
  );
}

// Path: shareme.pair
class Translations$shareme$pair$zh_CN extends Translations$shareme$pair$en {
  Translations$shareme$pair$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get hostTitle => '配对新设备';
  @override
  String get scanMe => '用手机上的 Shuttle 扫一下';
  @override
  String get otherPc => '另一台电脑？';
  @override
  String get pairHostHint => '在手机上打开 Shuttle，点首页右上角的扫码按钮，对准这个二维码。';
  @override
  String get hostOneUse => '二维码 5 分钟内有效，只能用一次，不含设备名。';
  @override
  String expiresIn({required Object time}) => '${time} 后失效';
  @override
  String get expired => '二维码过期了';
  @override
  String get newCode => '换一个二维码';
  @override
  String get noNetwork => '这台电脑没有连上局域网，手机连不过来。请先连上 WiFi 或网线。';
  @override
  String startFailed({required Object error}) => '配对没能开始：${error}';
  @override
  String get waitPhone => '等手机上确认…';
  @override
  String get waitComputer => '等电脑上确认…';
  @override
  String get nameIt => '给它起个名字';
  @override
  String get intruder => '又有一台设备扫了这个二维码。如果正在核对的不是你的手机，请点「取消」。';
  @override
  String get doneTitle => '已配对';
  @override
  String doneAuto({required Object name}) => '${name} 发来的，以后直接收';
  @override
  String doneAsk({required Object name}) => '${name} 发来的，会先问你';
  @override
  String get done => '完成';
  @override
  String get tryAgain => '重新扫码';
  @override
  String get failRejectedHere => '已取消，没有配对。';
  @override
  String get failRejectedPeer => '对方取消了，没有配对。';
  @override
  String get failUsed => '这个二维码已经被另一台设备用过了。如果不是你用的，请在电脑上移除不认识的设备，再换一个二维码扫。';
  @override
  String get failExpired => '二维码过期了，请在电脑上换一个再扫。';
  @override
  String get failUnreachable => '连不上电脑。请确认两台设备连着同一个 WiFi，并且电脑上的配对页还开着。';
  @override
  String get failIdentity => '电脑的身份核对没通过，已停止配对。可能有人在冒充这台电脑。';
  @override
  String get failTimeout => '太久没有确认，没有配对。';
  @override
  String get failProtocol => '配对没有完成（消息对不上），请再试一次。';
  @override
  String get scanTitle => '扫码配对';
  @override
  String get scanFrame => '扫电脑上的二维码';
  @override
  String get scanHowTitle => '在电脑上这样打开二维码';
  @override
  String get scanHowBody => '电脑上打开 Shuttle，点「添加设备」';
  @override
  String get notOurCode => '这不是 Shuttle 的配对二维码';
  @override
  String get connecting => '正在连接电脑…';
  @override
  String cameraError({required Object error}) => '打不开相机：${error}';
  @override
  String get verified => '已核对';
  @override
  String get nearbyHostHint => '在另一台电脑上点左上角的名字，再点这台电脑旁边的「配⁠对」。';
  @override
  String get nearbyButton => '配对';
  @override
  String nearbyTitle({required Object name}) => '和 ${name} 配对';
  @override
  String nearbyConnecting({required Object name}) => '正在连接 ${name}…';
  @override
  String nearbyOpenOther({required Object name}) => '在 ${name} 上打开 Shuttle。如果它没弹出配对请求，就在它上面打开「添加设备」。';
  @override
  String get nearbyAddPlain => '对方不是 Shuttle？直接添加，不核对';
  @override
  String get tryAgainShort => '再试一次';
  @override
  String failNearbyBusy({required Object name}) => '${name} 正在和别的设备配对，请稍后再试。';
  @override
  String failNearbyUnreachable({required Object name}) => '连不上 ${name}。请确认它开着 Shuttle，并且两台电脑在同一个网络，或者都开着 Tailscale。';
  @override
  String failNearbyExpired({required Object name}) => '${name} 上的配对页超时了。请在 ${name} 上重新打开「添加设备」，再点「再试一次」。';
  @override
  String requestTitle({required Object name}) => '${name} 想和这台电脑配对';
  @override
  String requestHint({required Object name}) => '只有你刚在 ${name} 上点了「配对」才接受。不认识它就点「忽略」，手机照样可以扫下面的二维码。';
  @override
  String requestHintPopup({required Object name}) => '只有你刚在 ${name} 上点了「配对」才接受。';
  @override
  String get requestAccept => '接受';
  @override
  String get requestIgnore => '忽略';
  @override
  String nearbyWaitAccept({required Object name}) => '配对请求已经发过去了。请在 ${name} 上点「接受」。';
  @override
  String failNearbyDeclined({required Object name}) => '${name} 上点了「忽略」，没有配对。';
  @override
  String get failDeclined => '对方没有接受，没有配对。';
  @override
  String intruderNearby({required Object name}) => '有手机扫了这个二维码，但这台电脑正在和 ${name} 核对。如果你要配的是那台手机，请点「取消」，再换一个二维码给它扫。';
  @override
  String get finishing => '正在完成配对…';
  @override
  String get legacyHost => '电脑上的 Shuttle 是旧版，需要在电脑上核对这 12 位数字：一样就在电脑上点「一样，配对」。';
  @override
  String get legacyGuest => '手机上的 Shuttle 是旧版，需要在手机上核对这 12 位数字：一样就在手机上点「一样，配对」。';
  @override
  String get notMine => '不是我的设备？移除';
  @override
  String intruderAfter({required Object name}) => '另一台设备也想用这个二维码配对，被拒绝了。如果「${name}」不是你的设备，请点下面的「不是我的设备？移除」。';
  @override
  String typedShow({required Object name}) => '在 ${name} 上输入';
  @override
  String typedEnter({required Object name}) => '输入 ${name} 上显示的数字';
  @override
  String get typedHint => '两边都输入，才能确认不是冒充的设备';
  @override
  String typedWrong({required Object name, required Object n}) => '不对，再看看 ${name} 的屏幕（还能试 ${n} 次）';
  @override
  String typedChecked({required Object name}) => '这边对上了。在 ${name} 上也输入后就完成了。';
  @override
  String get failOutdated => '对方的 Shuttle 是旧版，请先更新再配对。';
  @override
  String failNearbyOutdated({required Object name}) => '${name} 上的 Shuttle 是旧版，请先在它上面更新，再配对。';
  @override
  String failCodeMismatch({required Object n}) => '连续 ${n} 次没对上，配对已取消。没输错的话，可能有设备在冒充，先别在这个网络上配对。';
}

// Path: shareme.settings
class Translations$shareme$settings$zh_CN extends Translations$shareme$settings$en {
  Translations$shareme$settings$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '设置';
  @override
  String fingerprint({required Object fp}) => '指纹 ${fp}';
  @override
  String get rename => '改名';
  @override
  String get renameHint => '附近的设备看到的名字';
  @override
  String get save => '保存';
  @override
  String get cancel => '取消';
  @override
  String get receive => '接收';
  @override
  String get whenReceiving => '收到文件时';
  @override
  String get modeFavorites => '「我的设备」直接收，其他设备每次问我';
  @override
  String get modeAsk => '每次都问我';
  @override
  String get modeFavoritesShort => '我的设备直接收';
  @override
  String get modeVerified => '核对过的设备直接收，其他每次问我';
  @override
  String get modeVerifiedShort => '核对过的直接收';
  @override
  String get verify => '核对';
  @override
  String get modeAskShort => '每次都问';
  @override
  String get modeAllShort => '全部直接收';
  @override
  String get saveTo => '保存到';
  @override
  String get defaultDownloads => '下载';
  @override
  String get galleryShort => '照片视频存到相册';
  @override
  String get keepLocationShort => '保留拍摄地点';
  @override
  String get turnedOn => '已开';
  @override
  String get turnOn => '去开启';
  @override
  String missing({required Object n}) => '还差 ${n} 项';
  @override
  String get view => '查看';
  @override
  String get general => '通用';
  @override
  String get autoStart => '开机自动启动';
  @override
  String get autoStartNote => '开机后在托盘里待命，随时能收';
  @override
  String get moreShort => '更多';
  @override
  String get localsendSettings => '高级设置';
  @override
  String get localsendSettingsNote => '端口、加密等';
  @override
  String get saveToHistoryShort => '记下收发记录';
  @override
  String get autoCopy => '收到后自动复制';
  @override
  String get autoCopyNote => '照片、文字和文件，收到就能粘贴';
  @override
  String get tailscaleRow => 'Tailscale';
  @override
  String get tailscaleConnected => '已连上';
  @override
  String get tailscaleNotConnected => '没连上';
  @override
  String get crossNetworkNote => '两台设备都装 Tailscale、登录同一个账号，不在同一个 WiFi 时会自动经它连上，全程加密。';
  @override
  String get thisDevice => '本机';
  @override
  String get fingerprintLabel => '指纹';
  @override
  String get backgroundPageNote => '小米系统要多设两项，App 读不到它们的状态，点一下去看看。';
  @override
  String get modeAll => '所有设备都直接收';
  @override
  String get modeAllWarn => '不建议：同一 WiFi 的人都能存文件进来';
  @override
  String get saveLocation => '保存位置';
  @override
  String get resetLocation => '恢复默认';
  @override
  String get defaultLocation => 'Download（默认）';
  @override
  String get saveToGallery => '照片和视频自动存到相册';
  @override
  String get saveToGalleryNote => '关掉的话，照片和视频也存到上面的保存位置';
  @override
  String get keepLocation => '保留照片的拍摄位置';
  @override
  String get keepLocationOn => '已允许读取照片里的位置信息';
  @override
  String get keepLocationOff => '需要「访问照片位置信息」权限，否则系统会去掉照片里的位置';
  @override
  String get saveToHistory => '保存到历史记录';
  @override
  String get receiveLink => '用浏览器传给我';
  @override
  String get receiveLinkNote => '给没装 Shuttle 的设备一个链接';
  @override
  String get receivePin => '接收要输入密码';
  @override
  String get receivePinNote => '所有设备都要先输密码';
  @override
  String get saveToHistoryNote => '收到的和发出的都记在「记录」里';
  @override
  String get background => '后台接收';
  @override
  String get backgroundNote => '小米系统需要单独设置';
  @override
  String get notifications => '通知';
  @override
  String get notificationsOn => '已允许，用来显示接收请求和进度';
  @override
  String get notificationsOff => '没允许：在后台时看不到接收请求';
  @override
  String get battery => '不做电池优化';
  @override
  String get batteryOn => '已设置好';
  @override
  String get batteryOff => '还没设：系统可能在后台停掉 Shuttle';
  @override
  String get autostart => '允许自启动';
  @override
  String get autostartNote => '小米不让 App 读这个开关，点一下去看看';
  @override
  String get powerSaver => '省电策略设为「无限制」';
  @override
  String get powerSaverNote => '小米不让 App 读这个设置，点一下去看看';
  @override
  String get backgroundLimit => '注意：App 被划掉或被系统清理后就收不到文件了。一直在后台等着接收的功能还在开发。';
  @override
  String get openedAppDetails => '打不开小米的设置页，已打开系统的「应用信息」';
  @override
  String get devices => '我的设备';
  @override
  String get devicesEmpty => '还没有。扫码配对，或在首页「附近」点「添加」或「配对」。';
  @override
  String get online => '在线';
  @override
  String get offline => '不在线';
  @override
  String get pairNew => '配对新设备';
  @override
  String get pairNewNote => '扫电脑上的二维码';
  @override
  String get pairNewDesktopNote => '用手机扫这台电脑显示的二维码';
  @override
  String get linkHint => '扫码，或在浏览器里打开';
  @override
  String get copyLink => '复制链接';
  @override
  String get otherAddresses => '换个地址';
  @override
  String get noNetwork => '没有连上网络';
  @override
  String get alwaysOnTop => '窗口总在最前';
  @override
  String get animations => '动画';
  @override
  String get minimizeToTray => '关窗口时缩到托盘';
  @override
  String get launchMinimized => '自启动时不弹窗口';
  @override
  String get contextMenu => '文件右键「发送到」里显示';
  @override
  String get saveWindow => '记住窗口位置';
  @override
  String get verifyChecksums => '收完核对文件';
  @override
  String get createChecksums => '发送时附上校验码';
  @override
  String get linkAutoAccept => '用链接发时自动同意';
  @override
  String get server => '接收服务';
  @override
  String get serverOn => '开着';
  @override
  String get serverOff => '关着';
  @override
  String get needRestart => '改动要重启接收服务才生效';
  @override
  String get restart => '重启';
  @override
  String get start => '启动';
  @override
  String get stop => '停止';
  @override
  String get deviceType => '设备类型';
  @override
  String get deviceModel => '设备型号';
  @override
  String get port => '端口';
  @override
  String get networks => '用哪些网络';
  @override
  String get networksAll => '全部';
  @override
  String get networksSome => '部分';
  @override
  String get scanTimeout => '搜索超时（毫秒）';
  @override
  String get encryption => '加密';
  @override
  String get encryptionOffTitle => '关掉加密？';
  @override
  String get encryptionOffBody => '同一个 WiFi 里的人可能看到你传的内容。';
  @override
  String get encryptionOffConfirm => '关掉';
  @override
  String get encryptionKeep => '保持加密';
  @override
  String get network => '网络';
  @override
  String get portRange => '请填 1024 到 65535 之间的数字';
  @override
  String get multicastRange => '请填 224.0.0.0 到 239.255.255.255 之间的地址';
  @override
  String get timeoutRange => '请填 100 到 60000 之间的数字';
  @override
  String get multicast => '多播地址';
  @override
  String customNetwork({required Object port, required Object address}) => '端口或多播地址和默认不同，别的设备可能找不到你（默认 ${port}、${address}）';
  @override
  String get typeMobile => '手机';
  @override
  String get typeDesktop => '电脑';
  @override
  String get typeOther => '其他';
  @override
  String removeTitle({required Object name}) => '移出 ${name}？';
  @override
  String get removeBody => '以后它发来的要你确认。';
  @override
  String get remove => '移出';
  @override
  String get appearance => '外观';
  @override
  String get theme => '主题';
  @override
  String get themeSystem => '跟随系统';
  @override
  String get themeLight => '浅色';
  @override
  String get themeDark => '深色';
  @override
  String get language => '语言';
  @override
  String get languageSystem => '跟随系统';
  @override
  String get crossNetwork => '跨网络传输';
  @override
  String get mobileData => '用流量时也能传';
  @override
  String get mobileDataNote => '两台设备都装 Tailscale、登录同一个账号，再扫码配对一次。以后不在同一个 WiFi 时会自动经它连上，全程加密。';
  @override
  String tailscaleOn({required Object ip}) => '本机已连上 Tailscale：${ip}';
  @override
  String get tailscaleOff => '本机还没连上 Tailscale';
  @override
  String get about => '关于';
  @override
  String get version => '版本';
  @override
  String basedOn({required Object base}) => '基于 LocalSend ${base}';
  @override
  String get license => '开源许可';
  @override
  String get licenseNote => '基于 LocalSend（Apache-2.0）改造';
  @override
  String get more => '更多设置';
  @override
  String get moreNote => '端口、加密、接收 PIN 等';
  @override
  String get footer => 'Shuttle · 只在你自己的设备之间传';
}

// Path: shareme.update
class Translations$shareme$update$zh_CN extends Translations$shareme$update$en {
  Translations$shareme$update$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String available({required Object version}) => '新版本 ${version}';
  @override
  String get install => '更新';
  @override
  String downloading({required Object percent}) => '正在下载 ${percent}%';
  @override
  String get installing => '正在更新…';
  @override
  String get verifyFailed => '新版本没通过校验，没有安装';
  @override
  String get check => '检查更新';
  @override
  String get checking => '检查中…';
  @override
  String get upToDate => '已是最新';
  @override
  String get checkFailed => '检查失败';
  @override
  String get found => '有新版本';
  @override
  String get auto => '自动更新';
  @override
  String get busy => '正在传文件，传完再更新';
  @override
  String get openFailed => '没能打开安装程序';
  @override
  String get failed => '更新没成功，稍后再试';
  @override
  String get updatingShuttle => '正在更新 Shuttle';
  @override
  String get downloadFailed => '下载失败，稍后再试';
  @override
  String versionBuild({required Object version, required Object build}) => '${version} (${build})';
}

// Path: shareme.resume
class Translations$shareme$resume$zh_CN extends Translations$shareme$resume$en {
  Translations$shareme$resume$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String sendReconnecting({required Object percent}) => '连接断了，正在重新连接…（已发 ${percent}%）';
  @override
  String sendContinuingFrom({required Object percent}) => '从 ${percent}% 接着发';
  @override
  String sendNotFinished({required Object percent, required Object size}) => '没发完：已发 ${percent}%（${size}），对方存着这部分';
  @override
  String get sendContinue => '继续发送';
  @override
  String get receiveSeemsLost => '连接好像断了，等对方接着发…';
  @override
  String receiveKept({required Object percent}) => '没收完（已收 ${percent}%）· 对方重新发送时会接着收，3 天内有效';
  @override
  String receiveBefore({required Object percent}) => '上次收到 ${percent}%，这次接着收';
}

// Path: shareme.photos
class Translations$shareme$photos$zh_CN extends Translations$shareme$photos$en {
  Translations$shareme$photos$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get all => '全部';
  @override
  String get allPhotos => '全部照片';
  @override
  String get albums => '相册';
  @override
  String sendPhotos({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '发送 ${n} 张',
  );
  @override
  String sendItems({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '发送 ${n} 个',
  );
  @override
  String get whenBack => '上线后发';
  @override
  String get allow => '允许访问照片';
  @override
  String get allowTitle => '最新的照片会放在这里';
  @override
  String get allowBody => '允许后，打开就能直接发';
  @override
  String get none => '还没有照片';
  @override
  String get some => '只能看到你选过的照片';
  @override
  String get change => '更改';
  @override
  String get preparing => '准备中…';
  @override
  String sendingLine({required Object percent}) => '正在发送 ${percent}%';
  @override
  String get gone => '找不到这张照片了';
  @override
  String get long => '长图';
}

// Path: shareme.arrive
class Translations$shareme$arrive$zh_CN extends Translations$shareme$arrive$en {
  Translations$shareme$arrive$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get copied => '已复制';
  @override
  String get received => '已收到';
  @override
  String photosCopied({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 张已复制',
  );
  @override
  String itemsCopied({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '${n} 项已复制',
  );
  @override
  String photosReceived({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '已收到 ${n} 张',
  );
  @override
  String itemsReceived({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    n,
    other: '已收到 ${n} 项',
  );
  @override
  String get lost => '连接断了，等对方接着发';
  @override
  String get kept => '没收完，对方再发会接着收';
}

// Path: shareme.wall
class Translations$shareme$wall$zh_CN extends Translations$shareme$wall$en {
  Translations$shareme$wall$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get toPhone => '发到手机';
  @override
  String get toPc => '发到电脑';
  @override
  String get empty => '收到的照片、文字和文件会铺在这里';
  @override
  String get justNow => '刚刚';
}

// Path: receiveTab.infoBox
class Translations$receiveTab$infoBox$zh_CN extends Translations$receiveTab$infoBox$en {
  Translations$receiveTab$infoBox$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get ip => 'IP：';
  @override
  String get port => '端口：';
  @override
  String get alias => '设备名称：';
}

// Path: receiveTab.quickSave
class Translations$receiveTab$quickSave$zh_CN extends Translations$receiveTab$quickSave$en {
  Translations$receiveTab$quickSave$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get off => _root.general.off;
  @override
  String get favorites => '收藏夹';
  @override
  String get on => _root.general.on;
}

// Path: sendTab.selection
class Translations$sendTab$selection$zh_CN extends Translations$sendTab$selection$en {
  Translations$sendTab$selection$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '选择';
  @override
  String files({required Object files}) => '文件：${files}';
  @override
  String size({required Object size}) => '大小：${size}';
}

// Path: sendTab.picker
class Translations$sendTab$picker$zh_CN extends Translations$sendTab$picker$en {
  Translations$sendTab$picker$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get file => '文件';
  @override
  String get folder => '文件夹';
  @override
  String get media => '媒体';
  @override
  String get text => '文本';
  @override
  String get app => '应用';
  @override
  String get clipboard => '剪贴板';
}

// Path: sendTab.sendModes
class Translations$sendTab$sendModes$zh_CN extends Translations$sendTab$sendModes$en {
  Translations$sendTab$sendModes$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get single => '一个接收者';
  @override
  String get multiple => '多个接收者';
  @override
  String get link => '通过链接分享';
}

// Path: settingsTab.general
class Translations$settingsTab$general$zh_CN extends Translations$settingsTab$general$en {
  Translations$settingsTab$general$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '通用';
  @override
  String get brightness => '主题';
  @override
  late final Translations$settingsTab$general$brightnessOptions$zh_CN brightnessOptions =
      Translations$settingsTab$general$brightnessOptions$zh_CN.internal(_root);
  @override
  String get color => '颜色';
  @override
  late final Translations$settingsTab$general$colorOptions$zh_CN colorOptions = Translations$settingsTab$general$colorOptions$zh_CN.internal(_root);
  @override
  String get language => '语言';
  @override
  late final Translations$settingsTab$general$languageOptions$zh_CN languageOptions = Translations$settingsTab$general$languageOptions$zh_CN.internal(
    _root,
  );
  @override
  String get saveWindowPlacement => '退出时保存窗口位置';
  @override
  String get saveWindowPlacementWindows => '退出时保存窗口位置';
  @override
  String get minimizeToTray => '关闭时最小化到系统托盘';
  @override
  String get launchAtStartup => '登录系统后自动启动程序';
  @override
  String get launchMinimized => '自动启动时隐藏窗口';
  @override
  String get showInContextMenu => '在“发送到...”文件菜单中显示 Shuttle';
  @override
  String get animations => '动画效果';
}

// Path: settingsTab.receive
class Translations$settingsTab$receive$zh_CN extends Translations$settingsTab$receive$en {
  Translations$settingsTab$receive$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '接收';
  @override
  String get quickSave => _root.general.quickSave;
  @override
  String get quickSaveFromFavorites => _root.general.quickSaveFromFavorites;
  @override
  String get requirePin => _root.webSharePage.requirePin;
  @override
  String get autoFinish => '自动完成传输任务';
  @override
  String get destination => '保存目录';
  @override
  String get downloads => '(下载)';
  @override
  String get saveToGallery => '保存到相册';
  @override
  String get saveToHistory => '保存到历史记录';
  @override
  String get verifyChecksums => '接收文件时验证校验和';
}

// Path: settingsTab.send
class Translations$settingsTab$send$zh_CN extends Translations$settingsTab$send$en {
  Translations$settingsTab$send$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '发送';
  @override
  String get shareViaLinkAutoAccept => '通过链接分享：自动同意接收请求';
  @override
  String get createChecksums => '发送文件时创建校验和';
}

// Path: settingsTab.network
class Translations$settingsTab$network$zh_CN extends Translations$settingsTab$network$en {
  Translations$settingsTab$network$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '网络';
  @override
  String get needRestart => '重启服务器后生效！';
  @override
  String get server => '服务器';
  @override
  String get alias => '设备名称';
  @override
  String get deviceType => '设备类型';
  @override
  String get deviceModel => '设备型号';
  @override
  String get port => '端口';
  @override
  String get network => '网络';
  @override
  late final Translations$settingsTab$network$networkOptions$zh_CN networkOptions = Translations$settingsTab$network$networkOptions$zh_CN.internal(
    _root,
  );
  @override
  String get discoveryTimeout => '搜索设备超时';
  @override
  String get useSystemName => '使用系统名称';
  @override
  String get generateRandomAlias => '生成随机昵称';
  @override
  String portWarning({required Object defaultPort}) => '由于正在使用自定义端口，你可能不会被其他设备检测到。（默认端口：${defaultPort}）';
  @override
  String get encryption => '加密';
  @override
  String get multicastGroup => '多播';
  @override
  String multicastGroupWarning({required Object defaultMulticast}) => '由于正在使用自定义多播地址，你可能不会被其他设备检测到。（默认地址：${defaultMulticast}）';
}

// Path: settingsTab.other
class Translations$settingsTab$other$zh_CN extends Translations$settingsTab$other$en {
  Translations$settingsTab$other$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '其他';
  @override
  String get support => '支持 LocalSend（Shuttle 的上游项目）';
  @override
  String get donate => '捐赠';
  @override
  String get privacyPolicy => '隐私政策';
  @override
  String get termsOfUse => '使用条款';
}

// Path: troubleshootPage.firewall
class Translations$troubleshootPage$firewall$zh_CN extends Translations$troubleshootPage$firewall$en {
  Translations$troubleshootPage$firewall$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get symptom => '此设备可以发送文件至其他设备，但其它设备无法发送文件到此设备。';
  @override
  String solution({required Object port}) => '这最可能是由防火墙规则设定引起的。你可以通过在端口 ${port} 上允许（UDP 和 TCP 的）传入请求来解决这个问题。';
  @override
  String get openFirewall => '打开防火墙';
}

// Path: troubleshootPage.noDiscovery
class Translations$troubleshootPage$noDiscovery$zh_CN extends Translations$troubleshootPage$noDiscovery$en {
  Translations$troubleshootPage$noDiscovery$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get symptom => '此设备未能发现其他设备。';
  @override
  String get solution => '确保所有设备都处于同一个 Wi‑Fi 网络上，且共享相同的网络配置（端口、多播地址、加密选项）。您可以尝试手动输入目标设备的 IP 地址。如果起到了效果，请考虑将此设备添加到收藏夹中，以便将来可以自动发现。';
}

// Path: troubleshootPage.noConnection
class Translations$troubleshootPage$noConnection$zh_CN extends Translations$troubleshootPage$noConnection$en {
  Translations$troubleshootPage$noConnection$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get symptom => '双方设备均无法发现对方或者分享文件。';
  @override
  String get solution => '当问题发生在双方设备上时，请先确认双方设备处于同一个 Wi‑Fi 网络上，且共享相同的网络配置（端口、多播地址、加密选项）。若因 Wi‑Fi 不允许参与者间通信，那么请在路由器中关闭“接入点(AP)隔离”选项。';
}

// Path: receiveHistoryPage.entryActions
class Translations$receiveHistoryPage$entryActions$zh_CN extends Translations$receiveHistoryPage$entryActions$en {
  Translations$receiveHistoryPage$entryActions$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get open => '打开文件';
  @override
  String get showInFolder => '在文件管理器中显示';
  @override
  String get info => '信息';
  @override
  String get deleteFromHistory => '从历史记录中删除';
}

// Path: deviceDetailsPage.info
class Translations$deviceDetailsPage$info$zh_CN extends Translations$deviceDetailsPage$info$en {
  Translations$deviceDetailsPage$info$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get name => '名称';
  @override
  String get address => '地址';
  @override
  String get version => '版本';
  @override
  String protocol({required Object version}) => '协议 v${version}';
}

// Path: deviceDetailsPage.logs
class Translations$deviceDetailsPage$logs$zh_CN extends Translations$deviceDetailsPage$logs$en {
  Translations$deviceDetailsPage$logs$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '日志';
  @override
  String get empty => '没有可用的日志。';
  @override
  String discovered({required Object protocol, required Object host}) => '通过 ${protocol} 发现 (${host})';
  @override
  String updated({required Object protocol, required Object host}) => '通过 ${protocol} 更新 (${host})';
}

// Path: progressPage.total
class Translations$progressPage$total$zh_CN extends Translations$progressPage$total$en {
  Translations$progressPage$total$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  late final Translations$progressPage$total$title$zh_CN title = Translations$progressPage$total$title$zh_CN.internal(_root);
  @override
  String count({required Object curr, required Object n}) => '文件：${curr} / ${n}';
  @override
  String size({required Object curr, required Object n}) => '大小：${curr} / ${n}';
  @override
  String speed({required Object speed}) => '速度：${speed}/s';
}

// Path: progressPage.remainingTime
class Translations$progressPage$remainingTime$zh_CN extends Translations$progressPage$remainingTime$en {
  Translations$progressPage$remainingTime$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String minutesUnit({required num m}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    m,
    other: '${m}分钟',
  );
  @override
  String hoursUnit({required num h}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('zh'))(
    h,
    other: '${h}小时',
  );
  @override
  String minutes({required Object m, required Object ss}) => '${m}:${ss}';
  @override
  String hours({required num h, required num m}) =>
      '${_root.progressPage.remainingTime.hoursUnit(h: h)} ${_root.progressPage.remainingTime.minutesUnit(m: m)}';
}

// Path: whatsNewPage.changes
class Translations$whatsNewPage$changes$zh_CN extends Translations$whatsNewPage$changes$en {
  Translations$whatsNewPage$changes$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  late final Translations$whatsNewPage$changes$v1_18_0$zh_CN v1_18_0 = Translations$whatsNewPage$changes$v1_18_0$zh_CN.internal(_root);
}

// Path: dialogs.addFile
class Translations$dialogs$addFile$zh_CN extends Translations$dialogs$addFile$en {
  Translations$dialogs$addFile$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '添加文件';
  @override
  String get content => '你想添加什么文件？';
}

// Path: dialogs.openFile
class Translations$dialogs$openFile$zh_CN extends Translations$dialogs$openFile$en {
  Translations$dialogs$openFile$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '打开文件';
  @override
  String get content => '您是否要打开接收的文件？';
}

// Path: dialogs.addressInput
class Translations$dialogs$addressInput$zh_CN extends Translations$dialogs$addressInput$en {
  Translations$dialogs$addressInput$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '输入地址';
  @override
  String get hashtag => '标签';
  @override
  String get ip => 'IP 地址';
  @override
  String get recentlyUsed => '最近使用： ';
}

// Path: dialogs.cancelSession
class Translations$dialogs$cancelSession$zh_CN extends Translations$dialogs$cancelSession$en {
  Translations$dialogs$cancelSession$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '取消文件传输';
  @override
  String get content => '要取消文件传输吗？';
}

// Path: dialogs.cannotOpenFile
class Translations$dialogs$cannotOpenFile$zh_CN extends Translations$dialogs$cannotOpenFile$en {
  Translations$dialogs$cannotOpenFile$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '无法打开文件';
  @override
  String content({required Object file}) => '无法打开 “${file}”。这个文件是否已被移动、重命名或删除？';
}

// Path: dialogs.encryptionDisabledNotice
class Translations$dialogs$encryptionDisabledNotice$zh_CN extends Translations$dialogs$encryptionDisabledNotice$en {
  Translations$dialogs$encryptionDisabledNotice$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '加密已关闭';
  @override
  String get content => '正在通过未加密的 HTTP 协议连接。要使用 HTTPS 协议，请开启加密选项。';
}

// Path: dialogs.errorDialog
class Translations$dialogs$errorDialog$zh_CN extends Translations$dialogs$errorDialog$en {
  Translations$dialogs$errorDialog$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => _root.general.error;
}

// Path: dialogs.favoriteDialog
class Translations$dialogs$favoriteDialog$zh_CN extends Translations$dialogs$favoriteDialog$en {
  Translations$dialogs$favoriteDialog$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '收藏夹';
  @override
  String get noFavorites => '还没有收藏的设备。';
  @override
  String get addFavorite => '新建';
}

// Path: dialogs.favoriteDeleteDialog
class Translations$dialogs$favoriteDeleteDialog$zh_CN extends Translations$dialogs$favoriteDeleteDialog$en {
  Translations$dialogs$favoriteDeleteDialog$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '删除收藏';
  @override
  String content({required Object name}) => '确定要取消收藏 “${name}” 吗?';
}

// Path: dialogs.favoriteEditDialog
class Translations$dialogs$favoriteEditDialog$zh_CN extends Translations$dialogs$favoriteEditDialog$en {
  Translations$dialogs$favoriteEditDialog$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get titleAdd => '添加到收藏夹';
  @override
  String get titleEdit => '设置';
  @override
  String get name => '名称';
  @override
  String get auto => '(自动)';
  @override
  String get ip => 'IP 地址';
  @override
  String get port => '端口';
}

// Path: dialogs.fileInfo
class Translations$dialogs$fileInfo$zh_CN extends Translations$dialogs$fileInfo$en {
  Translations$dialogs$fileInfo$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '文件信息';
  @override
  String get fileName => '文件名：';
  @override
  String get path => '路径：';
  @override
  String get size => '大小：';
  @override
  String get sender => '发送者：';
  @override
  String get time => '时间：';
}

// Path: dialogs.fileNameInput
class Translations$dialogs$fileNameInput$zh_CN extends Translations$dialogs$fileNameInput$en {
  Translations$dialogs$fileNameInput$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '输入文件名';
  @override
  String original({required Object original}) => '原名：${original}';
}

// Path: dialogs.historyClearDialog
class Translations$dialogs$historyClearDialog$zh_CN extends Translations$dialogs$historyClearDialog$en {
  Translations$dialogs$historyClearDialog$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '清空历史记录';
  @override
  String get content => '确定要清空全部历史记录吗？';
}

// Path: dialogs.localNetworkUnauthorized
class Translations$dialogs$localNetworkUnauthorized$zh_CN extends Translations$dialogs$localNetworkUnauthorized$en {
  Translations$dialogs$localNetworkUnauthorized$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => _root.dialogs.noPermission.title;
  @override
  String get description => 'Shuttle 在没有扫描本地网络的权限的情况下无法找到其他设备。请在设置中授予此权限。';
  @override
  String get gotoSettings => '设置';
}

// Path: dialogs.messageInput
class Translations$dialogs$messageInput$zh_CN extends Translations$dialogs$messageInput$en {
  Translations$dialogs$messageInput$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '输入消息';
  @override
  String get multiline => '多行';
}

// Path: dialogs.noFiles
class Translations$dialogs$noFiles$zh_CN extends Translations$dialogs$noFiles$en {
  Translations$dialogs$noFiles$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '未选择文件';
  @override
  String get content => '请至少选择一个文件。';
}

// Path: dialogs.noPermission
class Translations$dialogs$noPermission$zh_CN extends Translations$dialogs$noPermission$en {
  Translations$dialogs$noPermission$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '没有权限';
  @override
  String get content => '您尚未授予必要的权限。请在设置中授予权限。';
}

// Path: dialogs.notAvailableOnPlatform
class Translations$dialogs$notAvailableOnPlatform$zh_CN extends Translations$dialogs$notAvailableOnPlatform$en {
  Translations$dialogs$notAvailableOnPlatform$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '不可用';
  @override
  String get content => '此功能只在以下平台可用：';
}

// Path: dialogs.qr
class Translations$dialogs$qr$zh_CN extends Translations$dialogs$qr$en {
  Translations$dialogs$qr$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '二维码';
}

// Path: dialogs.quickActions
class Translations$dialogs$quickActions$zh_CN extends Translations$dialogs$quickActions$en {
  Translations$dialogs$quickActions$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '快速操作';
  @override
  String get counter => '计数器';
  @override
  String get prefix => '前缀';
  @override
  String get padZero => '以零填充';
  @override
  String get sortBeforeCount => '事先以字母顺序排序';
  @override
  String get random => '随机';
}

// Path: dialogs.quickSaveNotice
class Translations$dialogs$quickSaveNotice$zh_CN extends Translations$dialogs$quickSaveNotice$en {
  Translations$dialogs$quickSaveNotice$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => _root.general.quickSave;
  @override
  String get content => '自动接受所有文件传输请求。请注意，这会让此网络中的所有人都可以向你发送文件。';
}

// Path: dialogs.quickSaveFromFavoritesNotice
class Translations$dialogs$quickSaveFromFavoritesNotice$zh_CN extends Translations$dialogs$quickSaveFromFavoritesNotice$en {
  Translations$dialogs$quickSaveFromFavoritesNotice$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => _root.general.quickSaveFromFavorites;
  @override
  List<String> get content => [
    '当前会自动接受收藏夹中设备的文件请求。',
  ];
}

// Path: dialogs.pin
class Translations$dialogs$pin$zh_CN extends Translations$dialogs$pin$en {
  Translations$dialogs$pin$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '输入 PIN';
}

// Path: dialogs.sendModeHelp
class Translations$dialogs$sendModeHelp$zh_CN extends Translations$dialogs$sendModeHelp$en {
  Translations$dialogs$sendModeHelp$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => '发送模式';
  @override
  String get single => '发送文件给一个接收者。已选择的文件在发送后会取消选择。';
  @override
  String get multiple => '发送文件给多个接收者。已选择的文件在发送后不会取消选择。';
  @override
  String get link => '未安装 Shuttle 的接收者可以在浏览器中打开链接以下载选中的文件。';
}

// Path: dialogs.zoom
class Translations$dialogs$zoom$zh_CN extends Translations$dialogs$zoom$en {
  Translations$dialogs$zoom$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get title => 'URL';
}

// Path: settingsTab.general.brightnessOptions
class Translations$settingsTab$general$brightnessOptions$zh_CN extends Translations$settingsTab$general$brightnessOptions$en {
  Translations$settingsTab$general$brightnessOptions$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get system => '跟随系统';
  @override
  String get dark => '深色';
  @override
  String get light => '浅色';
}

// Path: settingsTab.general.colorOptions
class Translations$settingsTab$general$colorOptions$zh_CN extends Translations$settingsTab$general$colorOptions$en {
  Translations$settingsTab$general$colorOptions$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get system => '跟随系统';
  @override
  String get oled => 'OLED';
  @override
  String get custom => '自定义';
}

// Path: settingsTab.general.languageOptions
class Translations$settingsTab$general$languageOptions$zh_CN extends Translations$settingsTab$general$languageOptions$en {
  Translations$settingsTab$general$languageOptions$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get system => '跟随系统';
}

// Path: settingsTab.network.networkOptions
class Translations$settingsTab$network$networkOptions$zh_CN extends Translations$settingsTab$network$networkOptions$en {
  Translations$settingsTab$network$networkOptions$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String get all => '所有';
  @override
  String get filtered => '已过滤';
}

// Path: progressPage.total.title
class Translations$progressPage$total$title$zh_CN extends Translations$progressPage$total$title$en {
  Translations$progressPage$total$title$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  String sending({required Object time}) => '总进度 (${time})';
  @override
  String get finishedError => '已完成，但发生错误';
  @override
  String get canceledSender => '发送者已取消';
  @override
  String get canceledReceiver => '接收者已取消';
}

// Path: whatsNewPage.changes.v1_18_0
class Translations$whatsNewPage$changes$v1_18_0$zh_CN extends Translations$whatsNewPage$changes$v1_18_0$en with WhatsNewStrings {
  Translations$whatsNewPage$changes$v1_18_0$zh_CN.internal(TranslationsZhCn root) : this._root = root, super.internal(root);

  final TranslationsZhCn _root; // ignore: unused_field

  // Translations
  @override
  List<String> get changes => [
    '加密不再减缓传输速度。如果您之前将其关闭，则现在已在此设备上重新启用。',
    '来自收藏夹的请求现在会被自动接受。这项功能是默认打开的，可以在设置中禁用。',
    '在Android上，当应用处于后台或屏幕关闭时，传输仍会继续。在iOS上，应用仍必须保持在前台。',
  ];
}
