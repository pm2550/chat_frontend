import 'dart:async';

import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import 'pm_card.dart';
import 'tokens.dart';

/// App 内的新消息横幅：从屏幕顶部滑入的一张卡片（头像 + 会话名 + 消息预览），
/// 几秒后自己收起；点一下进入会话，上滑或点关闭按钮提前收起。
///
/// 同一时间只显示一条：新的一条直接替换内容并重新计时，不排队。
class PMMessageBanner {
  const PMMessageBanner._();

  static const Duration defaultDuration = Duration(seconds: 4);

  static OverlayEntry? _entry;
  static final ValueNotifier<_BannerContent?> _content = ValueNotifier(null);

  static void show(
    BuildContext context, {
    required String title,
    required String body,
    Widget? leading,
    VoidCallback? onTap,
    Duration duration = defaultDuration,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final content = _BannerContent(
      title: title,
      body: body,
      leading: leading,
      onTap: onTap,
      duration: duration,
    );
    final current = _entry;
    if (current != null && current.mounted) {
      // 已经有一条在屏幕上：换内容、重新计时。
      _content.value = content;
      return;
    }
    // 上一条所在的页面已经销毁（它的横幅没来得及自己收起），先清掉再新建。
    if (current != null) _remove(current);
    _content.value = content;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _BannerHost(
        content: _content,
        onClosed: () => _remove(entry),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }

  /// 立刻撤掉正在显示的横幅（不播收起动画）。
  static void dismiss() {
    final entry = _entry;
    if (entry != null) _remove(entry);
  }

  static void _remove(OverlayEntry entry) {
    // 只处理当前这一条；已经移除过的（比如收起动画和上滑同时触发）直接忽略。
    if (!identical(_entry, entry)) return;
    _entry = null;
    _content.value = null;
    entry.remove();
    entry.dispose();
  }
}

class _BannerContent {
  const _BannerContent({
    required this.title,
    required this.body,
    required this.leading,
    required this.onTap,
    required this.duration,
  });

  final String title;
  final String body;
  final Widget? leading;
  final VoidCallback? onTap;
  final Duration duration;
}

class _BannerHost extends StatefulWidget {
  const _BannerHost({required this.content, required this.onClosed});

  final ValueNotifier<_BannerContent?> content;
  final VoidCallback onClosed;

  @override
  State<_BannerHost> createState() => _BannerHostState();
}

class _BannerHostState extends State<_BannerHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PMMotion.medium,
  );
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: _controller,
    curve: PMMotion.curveStandard,
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, -0.6),
    end: Offset.zero,
  ).animate(_curved);
  Timer? _timer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.content.addListener(_onContentChanged);
    _controller.forward();
    _restartTimer();
  }

  @override
  void dispose() {
    widget.content.removeListener(_onContentChanged);
    _timer?.cancel();
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onContentChanged() {
    if (!mounted || widget.content.value == null) return;
    // 收起到一半又来了新消息：重新展开，接着显示新的这条。
    _closing = false;
    _controller.forward();
    _restartTimer();
    setState(() {});
  }

  void _restartTimer() {
    _timer?.cancel();
    final content = widget.content.value;
    if (content == null) return;
    _timer = Timer(content.duration, _close);
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    await _controller.reverse();
    // 动画期间可能又被新消息重新展开了。
    if (mounted && _closing) widget.onClosed();
  }

  void _open(VoidCallback onTap) {
    _timer?.cancel();
    widget.onClosed();
    onTap();
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.content.value;
    if (content == null) return const SizedBox.shrink();
    _controller.duration = PMMotion.duration(context, PMMotion.medium);
    final onTap = content.onTap;
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              PMSpacing.m, PMSpacing.m, PMSpacing.m, 0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: FadeTransition(
              opacity: _curved,
              child: SlideTransition(
                position: _slide,
                child: Dismissible(
                  key: const ValueKey('pm-message-banner'),
                  direction: DismissDirection.up,
                  onDismissed: (_) => widget.onClosed(),
                  child: MouseRegion(
                    // 鼠标停在上面时不自动收起，移开后重新计时。
                    onEnter: (_) => _timer?.cancel(),
                    onExit: (_) => _restartTimer(),
                    child: PMMessageBannerCard(
                      title: content.title,
                      body: content.body,
                      leading: content.leading,
                      onTap: onTap == null ? null : () => _open(onTap),
                      onClose: _close,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 横幅本身的样子，不含出现/收起的逻辑。
class PMMessageBannerCard extends StatelessWidget {
  const PMMessageBannerCard({
    super.key,
    required this.title,
    required this.body,
    this.leading,
    this.onTap,
    this.onClose,
  });

  final String title;
  final String body;
  final Widget? leading;
  final VoidCallback? onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final leading = this.leading;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(PMRadius.l),
          boxShadow: const [PMElevation.float],
        ),
        child: PMCard(
          elevated: false,
          radius: PMRadius.l,
          padding: const EdgeInsets.fromLTRB(
              PMSpacing.m, PMSpacing.m, PMSpacing.xs, PMSpacing.m),
          onTap: onTap,
          child: Row(
            children: [
              if (leading != null) ...[
                leading,
                const SizedBox(width: PMSpacing.m),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClose != null)
                IconButton(
                  tooltip: '关闭',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded,
                      size: 18, color: AppColors.textTertiary),
                  onPressed: onClose,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
